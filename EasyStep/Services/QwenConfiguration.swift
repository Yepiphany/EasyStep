import Foundation

enum QwenConfiguration {
  static var credential: String? {
    #if DEBUG
      guard let file = Bundle.main.resourceURL?.appendingPathComponent(".env"),
        let config = try? String(contentsOf: file, encoding: .utf8)
      else { return nil }
      #if targetEnvironment(simulator)
        // Developer-only simulator builds read the Mac's ignored .env at runtime.
        // Neither long-lived key is copied into the .app.
        let prefix = "QWEN_DEVELOPMENT_FILE="
        if config.hasPrefix(prefix) {
          let path = String(config.dropFirst(prefix.count)).trimmingCharacters(in: .newlines)
          guard let source = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
          for line in source.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: "=", maxSplits: 1)
            guard fields.count == 2 else { continue }
            let name = fields[0].trimmingCharacters(in: .whitespaces)
            if name == "QWEN_API_KEY" || name == "export QWEN_API_KEY" {
              let value = fields[1].trimmingCharacters(
                in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"'")))
              return value.isEmpty || value.contains(where: \.isWhitespace) ? nil : value
            }
          }
        }
      #endif
      struct Temporary: Decodable { let token: String; let expires_at: TimeInterval }
      if let key = try? JSONDecoder().decode(Temporary.self, from: Data(config.utf8)),
        key.token.hasPrefix("st-"), key.expires_at > Date().timeIntervalSince1970 + 5 {
        return key.token
      }
    #endif
    return nil
  }
}
