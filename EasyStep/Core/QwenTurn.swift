import Foundation

/// Qwen can finish the input transcription after it has already sent its answer.
/// Hold voice replies until the input transcript passes the privacy checks.
struct QwenTurn {
  enum Invalid: Error { case event, question, unheard }
  enum Update: Sendable {
    case transcript(String)
    case caption(String)
    case audio(Data)
  }
  private var waitingForInput: Bool
  private let isFeedback: Bool
  private let audioLimit: Int
  private var buffered = Data()
  private var audioBytes = 0
  private var audioDone = false
  private var text = ""
  private var spoken = ""
  private(set) var completed = false
  var finished: Bool { completed && !waitingForInput }
  var caption: String { (spoken.isEmpty ? text : spoken).trimmingCharacters(in: .whitespacesAndNewlines) }

  init(input: TutorInput) {
    if case .voice = input { waitingForInput = true } else { waitingForInput = false }
    isFeedback = input.mode == .feedback
    // The opening includes the goal and how to ask for help, so allow a longer spoken turn.
    audioLimit = 48_000 * (input.mode == .introduction ? 30 : 20)
  }

  mutating func accept(_ event: [String: Any]) throws -> [Update] {
    guard let type = event["type"] as? String else { throw Invalid.event }
    let previous = caption
    var updates: [Update] = []
    var release = false
    switch type {
    case "conversation.item.input_audio_transcription.completed":
      guard waitingForInput else { return [] }
      guard let value = event["transcript"] as? String,
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { throw Invalid.unheard }
      guard TutorInput.valid(value) else { throw Invalid.question }
      waitingForInput = false
      release = true
      updates.append(.transcript(value))
    case "conversation.item.input_audio_transcription.failed":
      throw Invalid.unheard
    case "error":
      throw Invalid.event
    case "response.text.delta", "response.output_text.delta":
      text += event["delta"] as? String ?? ""
    case "response.text.done", "response.output_text.done":
      text = event["text"] as? String ?? text
    case "response.audio_transcript.delta", "response.output_audio_transcript.delta":
      spoken += event["delta"] as? String ?? ""
    case "response.audio_transcript.done", "response.output_audio_transcript.done":
      spoken = event["transcript"] as? String ?? spoken
    case "response.audio.delta", "response.output_audio.delta":
      guard !audioDone, let encoded = event["delta"] as? String,
        let bytes = Data(base64Encoded: encoded), audioBytes + bytes.count <= audioLimit
      else { throw Invalid.event }
      audioBytes += bytes.count
      buffered.append(bytes)
    case "response.audio.done", "response.output_audio.done":
      audioDone = true
    case "response.done":
      guard let response = event["response"] as? [String: Any],
        response["status"] as? String == "completed"
      else { throw Invalid.event }
      if caption.isEmpty, let items = response["output"] as? [[String: Any]] {
        for item in items {
          for part in item["content"] as? [[String: Any]] ?? [] {
            spoken += part["transcript"] as? String ?? part["text"] as? String ?? ""
          }
        }
      }
      guard !caption.isEmpty, audioBytes == 0 || (audioDone && audioBytes.isMultiple(of: 2))
      else { throw Invalid.event }
      completed = true
    default: return []
    }
    guard text.count <= 160, spoken.count <= 160, !caption.hasPrefix("{"),
      !caption.hasPrefix("```") else { throw Invalid.event }
    guard !waitingForInput else { return [] }
    // Publish a short retry prompt once, with its spoken transcript. If the turn fails,
    // the local fallback will be the only message the user sees.
    if isFeedback {
      guard completed else { return [] }
      release = true
    }
    if !caption.isEmpty && (release || previous != caption) { updates.append(.caption(caption)) }
    if !buffered.isEmpty, buffered.count.isMultiple(of: 2) {
      updates.append(.audio(buffered))
      buffered = Data()
    }
    return updates
  }
}
