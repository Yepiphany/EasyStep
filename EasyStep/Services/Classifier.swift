import Foundation

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

enum Classifier {
  static let model = "qwen-audio-3.1-realtime-flash"
  enum Failure: Error {
    case configuration, timeout, status(Int), transport(Int), invalidReply, transcription
  }
  struct Answer {
    let intent: Intent
    let transcript: String
    var audio: Data?
  }
  typealias Response = Result<Answer, Failure>
  private static let network: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.urlCache = nil
    c.httpCookieStorage = nil
    c.urlCredentialStorage = nil
    return URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
  }()

  #if DEBUG
    private static var simulated: Bool {
      CommandLine.arguments.contains("-isolated") && !CommandLine.arguments.contains("-liveModel")
    }
  #endif

  static var configured: Bool {
    #if DEBUG
      if simulated { return true }
    #endif
    return QwenConfiguration.credential != nil
  }

  /// One push-to-talk session per question. Never share history across lessons.
  static func classify(
    _ question: Question, recording: Data? = nil,
    spokenLine: @escaping @Sendable (Intent) -> String
  ) async -> Response {
    #if DEBUG
      if simulated {
        try? await Task.sleep(for: .seconds(5))
        return .failure(.timeout)
      }
    #endif
    guard let key = QwenConfiguration.credential,
      let url = Bundle.main.url(forResource: "IntentPrompt", withExtension: "txt"),
      let prompt = try? String(contentsOf: url, encoding: .utf8)
    else { return .failure(.configuration) }

    var request = URLRequest(
      url: URL(string: "wss://dashscope.aliyuncs.com/api-ws/v1/realtime?model=\(model)")!)
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    let socket = network.webSocketTask(with: request)
    socket.maximumMessageSize = 512 * 1024
    let client = QwenSession(socket: socket)
    socket.resume()
    defer { socket.cancel(with: .goingAway, reason: nil) }

    return await withTaskCancellationHandler {
      do {
        var answer = try await client.withDeadline(seconds: recording == nil ? 5 : 12) {
          try await client.classify(question, recording: recording, prompt: prompt)
        }
        let line = spokenLine(answer.intent)
        // A slow or mismatched readback must not discard a valid local teaching hint.
        answer.audio = try? await client.withDeadline(seconds: 5) {
          try await client.readBack(line)
        }
        return .success(answer)
      } catch let reason as Failure {
        return .failure(reason)
      } catch {
        if let status = (socket.response as? HTTPURLResponse)?.statusCode, status != 101 {
          return .failure(.status(status))
        }
        return .failure(.transport((error as NSError).code))
      }
    } onCancel: {
      socket.cancel(with: .goingAway, reason: nil)
    }
  }
}

private struct QwenSession {
  typealias Event = [String: Any]
  typealias Failure = Classifier.Failure
  let socket: URLSessionWebSocketTask

  func withDeadline<T: Sendable>(
    seconds: Int, operation: @escaping @Sendable () async throws -> T
  ) async throws -> T {
    try Task.checkCancellation()
    return try await withThrowingTaskGroup(of: T.self) { group in
      group.addTask(operation: operation)
      group.addTask {
        try await Task.sleep(for: .seconds(seconds))
        throw Failure.timeout
      }
      defer { group.cancelAll() }
      do {
        guard let value = try await group.next() else { throw Failure.timeout }
        return value
      } catch {
        socket.cancel(with: .goingAway, reason: nil)
        throw error
      }
    }
  }

  func send(_ event: Event) async throws {
    try Task.checkCancellation()
    let data = try JSONSerialization.data(withJSONObject: event)
    try await socket.send(.string(String(decoding: data, as: UTF8.self)))
  }

  func receive() async throws -> Event {
    try Task.checkCancellation()
    let data: Data
    switch try await socket.receive() {
    case .string(let value): data = Data(value.utf8)
    case .data(let value): data = value
    @unknown default: throw Failure.invalidReply
    }
    guard let event = try JSONSerialization.jsonObject(with: data) as? Event,
      let type = event["type"] as? String, type != "error"
    else { throw Failure.invalidReply }
    return event
  }

  func waitFor(_ name: String) async throws {
    while true {
      let event = try await receive()
      if event["type"] as? String == name { return }
    }
  }

  func configure(_ instructions: String) async throws {
    let session: Event = [
      "turn_detection": NSNull(), "instructions": instructions,
      "modalities": ["text", "audio"],
      "input_audio_transcription": ["language": "zh"],
      "output_audio": ["language": "zh"], "speech_rate": 0.9,
    ]
    try await send(["type": "session.update", "session": session])
    try await waitFor("session.updated")
  }

  func text(_ value: String) async throws {
    let item: Event = [
      "type": "message", "role": "user", "content": [["type": "input_text", "text": value]],
    ]
    try await send(["type": "conversation.item.create", "item": item])
  }

  func classify(
    _ question: Question, recording: Data?, prompt: String
  ) async throws -> Classifier.Answer {
    try await waitFor("session.created")
    var q = question
    if let recording {
      guard !recording.isEmpty, recording.count <= 30 * 32_000, recording.count.isMultiple(of: 2)
      else { throw Failure.transcription }
      q.question = "以本轮用户语音为准"
      let state = String(decoding: try JSONEncoder().encode(q), as: UTF8.self)
      try await configure(prompt + "\n当前状态为\(state)。按本轮语音识别意图，只返回 JSON。")
      // PCM16 little-endian, mono 16 kHz. Only send this turn's recording.
      for offset in stride(from: 0, to: recording.count, by: 6400) {
        let chunk = recording[offset..<min(offset + 6400, recording.count)]
        try await send(["type": "input_audio_buffer.append", "audio": chunk.base64EncodedString()])
      }
      try await send(["type": "input_audio_buffer.commit"])
    } else {
      guard q.valid else { throw Failure.invalidReply }
      try await configure(prompt)
      try await text(String(decoding: try JSONEncoder().encode(q), as: UTF8.self))
    }
    try await send(["type": "response.create", "response": ["modalities": ["text"]]])
    var turn = QwenTurn()
    // The input transcript can arrive after response.done.
    while !turn.completed || (recording != nil && turn.input == nil) {
      try turn.accept(await receive())
    }
    if let input = turn.input, recording != nil {
      q.question = input
      guard q.valid else { throw Failure.transcription }
    }
    let tag: Intent
    if let local = Question.localBoundary(q.question) {
      tag = local
    } else {
      guard let intent = Question.parse(Data(turn.text.utf8)), let guarded = q.guarded(intent)
      else { throw Failure.invalidReply }
      tag = guarded
    }
    return Classifier.Answer(intent: tag, transcript: q.question)
  }

  func readBack(_ line: String) async throws -> Data? {
    try await send(["type": "session.update", "session": [
      "instructions": "分类已完成。你是中文朗读员。只逐字朗读最后一条消息中要求朗读的文字，严禁添加任何内容或返回 JSON。"
    ]])
    try await waitFor("session.updated")
    try await text("请只朗读这句话：" + line)
    try await send(["type": "response.create"])
    var turn = QwenTurn()
    while !turn.completed { try turn.accept(await receive()) }
    return turn.audioForLine(line)
  }
}
