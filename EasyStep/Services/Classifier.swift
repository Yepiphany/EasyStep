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
  enum Failure: Error { case configuration, timeout, status(Int), transport(Int), invalidReply }
  typealias Response = Result<Intent, Failure>
  private static let key: String = {
    guard let path = Bundle.main.resourceURL?.appendingPathComponent(".env"),
      let s = try? String(contentsOf: path, encoding: .utf8), s.hasPrefix("TONGJI_API_KEY=")
    else { return "" }
    return String(s.dropFirst("TONGJI_API_KEY=".count)).trimmingCharacters(
      in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
  }()
  static var configured: Bool { !key.isEmpty }
  private static let network: URLSession = {
    let c = URLSessionConfiguration.ephemeral
    c.timeoutIntervalForResource = 5
    c.timeoutIntervalForRequest = 5
    c.urlCache = nil
    c.httpCookieStorage = nil
    return URLSession(configuration: c, delegate: NoRedirects(), delegateQueue: nil)
  }()
  private static func fetch(_ q: Question) async -> Response {
    #if DEBUG
      if CommandLine.arguments.contains("-isolated")
        && !CommandLine.arguments.contains("-liveModel")
      {
        // Never send test traffic without explicit opt-in. Exercise the real five-second timeout.
        try? await Task.sleep(for: .seconds(6))
        return .success(.show_item)
      }
    #endif
    guard configured, q.valid,
      let file = Bundle.main.url(forResource: "IntentPrompt", withExtension: "txt"),
      let instruction = try? String(contentsOf: file, encoding: .utf8),
      let json = try? JSONEncoder().encode(q), let input = String(data: json, encoding: .utf8)
    else { return .failure(.configuration) }
    let body: [String: Any] = [
      "model": "DeepSeek-V4.1-Flash", "stream": false, "max_tokens": 256,
      "thinking": ["type": "disabled"], "reasoning_effort": "none",
      "messages": [
        ["role": "system", "content": instruction], ["role": "user", "content": input],
      ],
    ]
    var req = URLRequest(url: URL(string: "https://agi.tongji.edu.cn/v1/chat/completions")!)
    req.httpMethod = "POST"
    req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    do {
      req.httpBody = try JSONSerialization.data(withJSONObject: body)
      let (bytes, reply) = try await network.data(for: req)
      let status = (reply as? HTTPURLResponse)?.statusCode ?? 0
      guard status == 200 else { return .failure(.status(status)) }
      guard !Task.isCancelled, bytes.count < 64000,
        let obj = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
        let first = (obj["choices"] as? [[String: Any]])?.first,
        first["finish_reason"] as? String != "length",
        let message = first["message"] as? [String: Any],
        let answer = message["content"] as? String,
        let intent = Question.parse(Data(answer.utf8)), let tag = q.guarded(intent)
      else { return .failure(.invalidReply) }
      return .success(tag)
    } catch { return .failure(.transport((error as NSError).code)) }
  }
  static func classify(_ question: Question) async -> Response {
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    return await withTaskGroup(of: Response.self) { group in
      group.addTask { await fetch(question) }
      group.addTask {
        try? await Task.sleep(until: deadline, tolerance: .zero, clock: .continuous)
        return .failure(.timeout)
      }
      let first = await group.next() ?? .failure(.timeout)
      group.cancelAll()
      return Task.isCancelled || ContinuousClock.now >= deadline ? .failure(.timeout) : first
    }
  }
}
