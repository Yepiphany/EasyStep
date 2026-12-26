import AVFoundation
import UIKit

enum OrbPhase { case idle, preparing, listening, encoding, waiting, speaking }

@MainActor @Observable
final class Voice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  var phase = OrbPhase.idle
  var onUnavailable: (() -> Void)?
  var onSilence: (() -> Void)?
  var onRecording: ((Data) -> Void)?
  var onAudioError: (() -> Void)?
  private var clips: [String: String] = [:]
  private var epoch = 0
  private var player: AVAudioPlayer?
  private var synth = AVSpeechSynthesizer()
  private var pending: AVSpeechUtterance?
  private var engine = AVAudioEngine()
  @ObservationIgnored private var input: SpeechInput?
  private var encodingTask: Task<Void, Never>?
  private var timeout: Task<Void, Never>?
  private(set) var caption = ""
  private var installed = false
  private let audioQueue = DispatchQueue(label: "EasyStep.audioSession", qos: .userInitiated)
  private var sessionRequested = false

  // Serialize activation and release across rapid replays. Recheck the epoch before starting media.
  private func activate(recording: Bool, ready: @escaping @MainActor (Bool) -> Void) {
    let v = epoch
    sessionRequested = true
    audioQueue.async { [weak self] in
      let session = AVAudioSession.sharedInstance()
      let success: Bool
      do {
        try session.setCategory(
          recording ? .record : .playback, mode: recording ? .measurement : .spokenAudio)
        try session.setActive(true)
        success = true
      } catch { success = false }
      DispatchQueue.main.async { [weak self] in
        guard self?.epoch == v else { return }
        ready(success)
      }
    }
  }

  override init() {
    super.init()
    synth.delegate = self
    if let u = Bundle.main.url(forResource: "lines", withExtension: "json"),
      let data = try? Data(contentsOf: u)
    {
      clips = (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }
    NotificationCenter.default.addObserver(
      self, selector: #selector(interrupt),
      name: AVAudioSession.interruptionNotification, object: nil)
  }
  @objc nonisolated private func interrupt(_ note: Notification) {
    if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      == AVAudioSession.InterruptionType.began.rawValue
    {
      Task { @MainActor in
        if self.phase == .listening || self.phase == .preparing {
          self.unavailable()
        } else if self.phase != .waiting {
          self.stop()
        }
      }
    }
  }
  func stop() {
    epoch += 1
    endCapture()
    if let player { audioQueue.async { player.stop() } }
    player = nil
    pending = nil
    if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    encodingTask?.cancel()
    encodingTask = nil
    caption = ""
    phase = .idle
  }

  private func endCapture() {
    timeout?.cancel()
    timeout = nil
    input = nil
    if installed {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      installed = false
    }
    if sessionRequested {
      sessionRequested = false
      audioQueue.async {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
    }
  }
  func say(_ hint: Hint, pcm: Data? = nil) {
    stop()
    activate(recording: false) { [weak self] ok in
      guard let self else { return }
      guard ok else {
        self.stop()
        self.onAudioError?()
        return
      }
      self.play(hint, pcm: pcm)
    }
  }
  private func play(_ hint: Hint, pcm: Data?) {
    let audio = pcm.flatMap { try? AVAudioPlayer(data: Self.wav($0)) }
      ?? clips[hint.line].flatMap { Bundle.main.url(forResource: $0, withExtension: "m4a") }
        .flatMap { try? AVAudioPlayer(contentsOf: $0) }
    if let audio {
      player = audio
      audio.delegate = self
      audioQueue.async { [weak self] in
        let started = audio.play()
        DispatchQueue.main.async { [weak self] in
          guard let self, self.player === audio else { return }
          if started {
            self.caption = hint.line
            self.phase = .speaking
          } else {
            self.player = nil
            self.synthesize(hint)
          }
        }
      }
      return
    }
    synthesize(hint)
  }
  // AVAudioPlayer needs a WAV header. Qwen replies are mono, 24 kHz, 16-bit PCM.
  private static func wav(_ pcm: Data) -> Data {
    let sampleRate = 24_000
    var data = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }
    append(UInt32(36 + pcm.count))
    data.append(contentsOf: "WAVEfmt ".utf8)
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(1))
    append(UInt32(sampleRate))
    append(UInt32(sampleRate * 2))
    append(UInt16(2))
    append(UInt16(16))
    data.append(contentsOf: "data".utf8)
    append(UInt32(pcm.count))
    data.append(pcm)
    return data
  }
  private func synthesize(_ hint: Hint) {
    let u = AVSpeechUtterance(string: hint.line)
    // Keep the fallback close to the bundled tutor when a recording can't play.
    u.voice = AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language == "zh-CN" && $0.gender == .female }
      .max { $0.quality.rawValue < $1.quality.rawValue }
      ?? AVSpeechSynthesisVoice(language: "zh-CN")
    u.rate = 0.46
    u.pitchMultiplier = 1.05
    pending = u
    synth.speak(u)
  }
  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    Task { @MainActor in if self.player === player { self.stop() } }
  }
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance
  ) {
    Task { @MainActor in
      if self.pending === utterance {
        self.caption = utterance.speechString
        self.phase = .speaking
      }
    }
  }
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    Task { @MainActor in if self.pending === utterance { self.stop() } }
  }
  private func unavailable() {
    stop()
    onUnavailable?()
  }
  func listen() {
    stop()
    phase = .preparing
    let v = epoch
    #if DEBUG
      if let fixture = DebugFixture.current {
        switch fixture {
        case .voiceSample, .voiceManual, .voiceSilence: startSample(fixture, v)
        default: unavailable()
        }
        return
      }
    #endif
    Task {
      guard epoch == v else { return }
      let permitted = await AVAudioApplication.requestRecordPermission()
      guard v == epoch else { return }
      guard permitted else {
        unavailable()
        return
      }
      for _ in 0..<15 where UIApplication.shared.applicationState == .inactive {
        try? await Task.sleep(for: .milliseconds(100))
      }
      guard v == epoch else { return }
      guard UIApplication.shared.applicationState == .active else {
        unavailable()
        return
      }
      activate(recording: true) { [self] ok in
        guard ok, UIApplication.shared.applicationState == .active else {
          unavailable()
          return
        }
        startInput(v)
      }
    }
  }

  #if DEBUG
    private func startSample(_ fixture: DebugFixture, _ v: Int) {
      if fixture == .voiceSilence {
        beginCapture(sampleRate: 16_000, v)
        return
      }
      guard let sample = DebugFixture.audioSample() else {
        unavailable()
        return
      }
      beginCapture(sampleRate: sample.rate, v)
      // The same audio path handles tap-to-finish and a natural pause.
      let size = 1024
      for start in stride(from: 0, to: sample.samples.count, by: size) {
        receive(Array(sample.samples[start..<min(start + size, sample.samples.count)]), v)
      }
      if fixture == .voiceSample {
        Task {
          for _ in 0..<31 {
            try? await Task.sleep(for: .milliseconds(100))
            guard v == epoch, phase == .listening else { return }
            receive(Array(repeating: 0, count: Int(sample.rate / 10)), v)
          }
        }
      }
    }
  #endif

  private func startInput(_ v: Int) {
    do {
      engine = AVAudioEngine()
      let node = engine.inputNode
      let format = node.outputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate > 0,
        format.commonFormat == .pcmFormatFloat32, !format.isInterleaved
      else {
        unavailable()
        return
      }
      node.installTap(onBus: 0, bufferSize: 1024, format: format) {
        @Sendable [weak self] buffer, _ in
        guard let channel = buffer.floatChannelData?[0] else { return }
        // The audio engine can reuse its buffer as soon as the tap returns.
        let block = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        DispatchQueue.main.async { [weak self] in self?.receive(block, v) }
      }
      installed = true
      try engine.start()
      beginCapture(sampleRate: format.sampleRate, v)
    } catch { unavailable() }
  }

  private func beginCapture(sampleRate: Double, _ v: Int) {
    input = SpeechInput(sampleRate: sampleRate)
    phase = .listening
    timeout = Task {
      do {
        try await Task.sleep(for: .seconds(12))
        guard epoch == v else { return }
        if input?.heardSpeech == true || input?.startingToSpeak == true {
          try await Task.sleep(for: .seconds(18))
        }
        guard epoch == v else { return }
        finishListening()
      } catch { return }
    }
  }

  private func receive(_ block: [Float], _ v: Int) {
    guard v == epoch, phase == .listening else { return }
    if input?.append(block) == true { finishListening() }
  }

  func finishListening() {
    guard phase == .listening, let input else { return }
    guard input.heardSpeech else {
      stop()
      onSilence?()
      return
    }
    // Transition before doing asynchronous work so a tap, timeout and pause can only submit once.
    phase = .encoding
    endCapture()
    let v = epoch
    encodingTask = Task {
      let audio = await Task.detached(priority: .userInitiated) { input.pcm16() }.value
      guard v == epoch, !Task.isCancelled, phase == .encoding else { return }
      stop()
      guard UIApplication.shared.applicationState == .active else { return }
      if let audio, !audio.isEmpty { onRecording?(audio) } else { onSilence?() }
    }
  }
}
