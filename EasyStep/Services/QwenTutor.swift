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

enum QwenTutor {
  static let model = "qwen-audio-3.1-realtime-flash"
  enum Failure: Error { case configuration, timeout, invalidReply }
  typealias Output = @MainActor @Sendable (QwenTurn.Update) -> Void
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

  /// Each new screen or question gets a fresh session and one audio response.
  static func respond(to input: TutorInput, in context: TutorContext,
                      output: @escaping Output) async throws {
    #if DEBUG
      if simulated {
        if case .feedback(let issue) = input {
          guard issue == .unheard,
            let reply = ProcessInfo.processInfo.environment["EASYSTEP_TEST_FEEDBACK"]
          else { throw Failure.timeout }
          var turn = QwenTurn(input: input)
          for update in try turn.accept(["type": "response.audio_transcript.done", "transcript": reply]) {
            await output(update)
          }
          try await Task.sleep(for: .seconds(1.5))
          for update in try turn.accept(["type": "response.done", "response": ["status": "completed"]]) {
            await output(update)
          }
          return
        }
        if case .voice = input, CommandLine.arguments.contains("-offlineQuestion") {
          throw URLError(.notConnectedToInternet)
        }
        if case .voice = input,
          let transcript = ProcessInfo.processInfo.environment["EASYSTEP_TEST_TRANSCRIPT"] {
          var turn = QwenTurn(input: input)
          for update in try turn.accept(["type": "conversation.item.input_audio_transcription.completed",
                                         "transcript": transcript]) {
            await output(update)
          }
        }
        try await Task.sleep(for: .seconds(5))
        throw Failure.timeout
      }
    #endif
    guard let key = QwenConfiguration.credential,
      let url = Bundle.main.url(forResource: "TutorPrompt", withExtension: "txt"),
      let prompt = try? String(contentsOf: url, encoding: .utf8)
    else { throw Failure.configuration }

    try Task.checkCancellation()
    var request = URLRequest(
      url: URL(string: "wss://dashscope.aliyuncs.com/api-ws/v1/realtime?model=\(model)")!)
    request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    let socket = network.webSocketTask(with: request)
    socket.maximumMessageSize = 512 * 1024
    let client = QwenSession(socket: socket)
    socket.resume()
    defer { socket.cancel(with: .goingAway, reason: nil) }

    try await withTaskCancellationHandler {
      try await client.withDeadline(seconds: input.mode.timeout) {
        try await client.respond(to: input, in: context, prompt: prompt, output: output)
      }
    } onCancel: {
      socket.cancel(with: .goingAway, reason: nil)
    }
  }
}

private struct QwenSession {
  typealias Event = [String: Any]
  typealias Failure = QwenTutor.Failure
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

  func respond(to input: TutorInput, in context: TutorContext, prompt: String,
               output: @escaping QwenTutor.Output) async throws {
    try await waitFor("session.created")
    try await configure(input.instructions(prompt: prompt, context: context))
    switch input {
    case .introduction:
      try await text("练习刚开始。请依次介绍自己、说明本关目标和向您提问的方法。若有固定目标，最后提示第一步。")
    case .guide:
      try await text("根据当前页面给出本步引导。")
    case .redirect(let control):
      try await text("刚才误点了“\(control)”，页面未变。请纠正这一步。")
    case .feedback:
      try await text("请简短说明这次语音提问遇到的问题和解决办法。")
    case .voice(let recording):
      guard !recording.isEmpty, recording.count <= 30 * 32_000, recording.count.isMultiple(of: 2)
      else { throw QwenTurn.Invalid.question }
      for offset in stride(from: 0, to: recording.count, by: 6400) {
        let chunk = recording[offset..<min(offset + 6400, recording.count)]
        try await send(["type": "input_audio_buffer.append", "audio": chunk.base64EncodedString()])
      }
      try await send(["type": "input_audio_buffer.commit"])
    }
    try await send(["type": "response.create"])
    var turn = QwenTurn(input: input)
    while !turn.finished {
      let event = try await receive()
      for update in try turn.accept(event) {
        try Task.checkCancellation()
        await output(update)
      }
    }
  }
}
