import AVFoundation
import Accelerate

/// Own the samples until the user finishes. An endpoint from a recognizer must
/// never end microphone capture. No recording is written to disk.
struct SpeechInput {
  let sampleRate: Double
  private var samples = [Float]()
  private var voiced = 0.0
  private var quiet = 0.0
  private(set) var heardSpeech = false
  private var firstSound: Int?
  private(set) var lastSound = 0
  var startingToSpeak: Bool { voiced > 0 && quiet <= 0.2 }

  init(sampleRate: Double) {
    self.sampleRate = sampleRate
  }

  /// Return true when a sustained sound has been followed by a long pause.
  /// Ignore very short sounds, e.g. a finger lifting off the screen.
  mutating func append(_ block: [Float]) -> Bool {
    guard !block.isEmpty else { return false }
    let duration = Double(block.count) / sampleRate
    let level = vDSP.rootMeanSquare(block)
    if level > 0.004 {
      if firstSound == nil { firstSound = samples.count }
      lastSound = samples.count + block.count
      voiced += duration
      quiet = 0
      if voiced >= 0.25 { heardSpeech = true }
    } else {
      quiet += duration
      if quiet > 0.2 { voiced = 0 }
    }
    samples.append(contentsOf: block.prefix(max(0, Int(sampleRate * 30) - samples.count)))
    return heardSpeech && quiet >= 3
  }

  private func buffer(_ clip: ArraySlice<Float>) -> AVAudioPCMBuffer? {
    guard !clip.isEmpty,
      let source = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
      let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(clip.count)),
      let channel = input.floatChannelData?[0]
    else { return nil }
    input.frameLength = input.frameCapacity
    clip.withUnsafeBufferPointer { buffer in
      if let base = buffer.baseAddress { channel.update(from: base, count: buffer.count) }
    }
    return input
  }

  func liveBuffer(blockSize: Int, initial: Bool) -> AVAudioPCMBuffer? {
    // Include the first syllables recorded while waiting for sustained speech.
    buffer(samples.suffix(initial ? max(blockSize, Int(sampleRate)) : blockSize))
  }

  /// Qwen accepts little-endian mono PCM16, without a container header.
  func pcm16() -> Data? {
    guard let audio = converted(), let channel = audio.floatChannelData?[0] else { return nil }
    let frames = UnsafeBufferPointer(start: channel, count: Int(audio.frameLength))
    let samples = frames.map {
      Int16((max(-1, min(1, $0)) * Float(Int16.max)).rounded()).littleEndian
    }
    return samples.withUnsafeBytes { Data($0) }
  }

  /// Both local recognizers take the same mono 16 kHz utterance for a full decode.
  func converted() -> AVAudioPCMBuffer? {
    guard let firstSound, !samples.isEmpty else { return nil }
    // Keep half a second of context, including soft initial and final syllables.
    let padding = Int(sampleRate * 0.5)
    let clip = samples[max(0, firstSound - padding)..<min(samples.count, lastSound + padding)]
    guard let input = buffer(clip),
      let mono = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)
    else { return nil }
    if sampleRate == mono.sampleRate { return input }
    let capacity = AVAudioFrameCount(ceil(Double(clip.count) * mono.sampleRate / sampleRate))
    guard let converter = AVAudioConverter(from: input.format, to: mono),
      let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: capacity)
    else { return nil }
    var sent = false
    let status = converter.convert(to: output, error: nil) { _, state in
      if sent {
        state.pointee = .endOfStream
        return nil
      }
      sent = true
      state.pointee = .haveData
      return input
    }
    return status != .error && output.frameLength > 0 ? output : nil
  }
}
