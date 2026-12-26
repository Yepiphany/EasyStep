import Foundation

/// Accumulate a bounded realtime response. The server can finish speech and captions separately.
struct QwenTurn {
  enum Invalid: Error { case event }
  private(set) var input: String?
  private(set) var text = ""
  private(set) var completed = false
  private var caption = ""
  private var pcm = Data()
  private var audioDone = false

  mutating func accept(_ event: [String: Any]) throws {
    guard let type = event["type"] as? String else { throw Invalid.event }
    switch type {
    case "conversation.item.input_audio_transcription.completed":
      guard let value = event["transcript"] as? String else { throw Invalid.event }
      input = value.trimmingCharacters(in: .whitespacesAndNewlines)
    case "conversation.item.input_audio_transcription.failed", "error":
      throw Invalid.event
    case "response.text.delta": text += event["delta"] as? String ?? ""
    case "response.text.done": text = event["text"] as? String ?? text
    case "response.audio_transcript.delta": caption += event["delta"] as? String ?? ""
    case "response.audio_transcript.done": caption = event["transcript"] as? String ?? caption
    case "response.audio.delta":
      guard !audioDone, let encoded = event["delta"] as? String,
        let bytes = Data(base64Encoded: encoded), pcm.count + bytes.count <= 48_000 * 12
      else { throw Invalid.event }
      pcm.append(bytes)
    case "response.audio.done": audioDone = true
    case "response.done":
      guard let response = event["response"] as? [String: Any],
        response["status"] as? String == "completed"
      else { throw Invalid.event }
      completed = true
    default: break
    }
    guard text.utf8.count <= 512, caption.count <= 200 else { throw Invalid.event }
  }

  func audioForLine(_ line: String) -> Data? {
    func normalized(_ value: String) -> String {
      value.components(separatedBy: .punctuationCharacters.union(.whitespacesAndNewlines)).joined()
    }
    guard completed, audioDone, pcm.count >= 4800, pcm.count.isMultiple(of: 2),
      !normalized(line).isEmpty, normalized(caption) == normalized(line)
    else { return nil }
    return pcm
  }
}
