import AVFoundation
import Speech
import UIKit

enum OrbPhase { case idle, preparing, listening, transcribing, waiting, speaking }

@MainActor @Observable
final class Voice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  var phase = OrbPhase.idle
  var onUnavailable: (() -> Void)?
  var onIncomplete: ((String) -> Void)?
  var onQuestion: ((String) -> Void)?
  var onRecording: ((Data) -> Void)?
  private var recordOnly = false
  var onAudioError: (() -> Void)?
  private var clips: [String: String] = [:]
  private var epoch = 0
  private var player: AVAudioPlayer?
  private var synth = AVSpeechSynthesizer()
  private var pending: AVSpeechUtterance?
  private var engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  @ObservationIgnored private var input: SpeechInput?
  private var decoding: Task<Void, Never>?
  private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
  private var timeout: Task<Void, Never>?
  private(set) var caption = ""
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var preview: Task<Void, Never>?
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
        } else if self.phase != .waiting && self.phase != .transcribing {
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
    task?.cancel()
    task = nil
    request = nil
    decoding?.cancel()
    decoding = nil
    caption = ""
    phase = .idle
  }

  private func endCapture() {
    timeout?.cancel()
    timeout = nil
    preview?.cancel()
    preview = nil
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
  func say(_ hint: Hint, pcm: Data? = nil, sampleRate: Int = 24_000) {
    stop()
    activate(recording: false) { [weak self] ok in
      guard let self else { return }
      guard ok else {
        self.stop()
        self.onAudioError?()
        return
      }
      self.play(hint, pcm: pcm, sampleRate: sampleRate)
    }
  }
  private func play(_ hint: Hint, pcm: Data?, sampleRate: Int) {
    let audio = pcm.flatMap { try? AVAudioPlayer(data: Self.wav($0, sampleRate: sampleRate)) }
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
  // AVAudioPlayer needs a WAV header. Keep both preview and reply buffers in memory.
  private static func wav(_ pcm: Data, sampleRate: Int) -> Data {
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
  private var useSimulatorModel: Bool {
    #if targetEnvironment(simulator) && canImport(whisper)
      return SimulatorSpeech.model != nil
    #else
      return false
    #endif
  }

  func listen(recordOnly: Bool = false) {
    stop()
    self.recordOnly = recordOnly
    phase = .preparing
    let v = epoch
    #if DEBUG
      if let fixture = DebugFixture.current {
        if fixture == .voiceUnavailable {
          unavailable()
          return
        }
        if fixture.isVoiceSample {
          startSample(fixture, v)
          return
        }
      }
    #endif
    Task {
      guard epoch == v else { return }
      if !recordOnly && !useSimulatorModel {
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
          unavailable()
          return
        }
        let status = await withCheckedContinuation { c in
          SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard v == epoch else { return }
        guard status == .authorized, recognizer.isAvailable else {
          unavailable()
          return
        }
      }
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
      Task {
        if fixture == .voiceDelayed {
          result("我想", final: false, failed: false, v)
        }
        do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
        guard v == epoch else { return }
        let size = 1024
        for start in stride(from: 0, to: sample.samples.count, by: size) {
          guard v == epoch, phase == .listening else { return }
          receive(Array(sample.samples[start..<min(start + size, sample.samples.count)]), v)
          if fixture == .voiceSample {
            try? await Task.sleep(for: .seconds(Double(size) / sample.rate))
          }
        }
        if fixture == .voiceDelayed {
          result("我想让家人看看花，应该怎么切换镜头？", final: false, failed: false, v)
        }
        if fixture == .voiceSample {
          if !useSimulatorModel { result("给家人看看花", final: false, failed: false, v) }
          for _ in 0..<31 {
            guard v == epoch else { return }
            try? await Task.sleep(for: .milliseconds(100))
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
    #if targetEnvironment(simulator) && canImport(whisper)
      if !recordOnly && useSimulatorModel { startPreview(v) }
    #endif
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

  #if targetEnvironment(simulator) && canImport(whisper)
    private func startPreview(_ v: Int) {
      #if DEBUG
        if let fixture = DebugFixture.current, fixture != .voiceSample { return }
      #endif
      // Decode only the latest snapshot. Never queue a backlog behind a slow preview.
      preview = Task {
        var lastSound = 0
        while !Task.isCancelled {
          do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
          guard epoch == v, phase == .listening else { return }
          guard let sample = input, sample.heardSpeech, sample.lastSound > lastSound else { continue }
          lastSound = sample.lastSound
          let line = await SimulatorSpeech.shared.preview(sample)
          guard epoch == v, phase == .listening, !Task.isCancelled else { return }
          if let line, !line.isEmpty { caption = line }
        }
      }
    }
  #endif

  private func receive(_ block: [Float], _ v: Int) {
    guard v == epoch, phase == .listening else { return }
    let initial = input?.heardSpeech == false
    let paused = input?.append(block) == true
    // Keep append and endAudio on the same actor. Do not start Speech during initial silence.
    if installed, !recordOnly, !useSimulatorModel, let input, input.heardSpeech {
      if initial { _ = startRecognition(v) }
      if let request, let audio = input.liveBuffer(blockSize: block.count, initial: initial) {
        request.append(audio)
      }
    }
    if paused { finishListening() }
  }

  func finishListening() {
    guard phase == .listening, let input else { return }
    guard input.heardSpeech || !caption.isEmpty else {
      stop()
      onIncomplete?("")
      return
    }
    endCapture()
    phase = .transcribing
    let v = epoch
    if recordOnly {
      decoding = Task {
        let audio = await Task.detached(priority: .userInitiated) { input.pcm16() }.value
        guard v == epoch else { return }
        stop()
        if let audio, !audio.isEmpty { onRecording?(audio) } else { onIncomplete?("") }
      }
      return
    }
    if let request {
      finishRecognition(request, v)
      return
    }
    // If a streaming recognizer ended early, retry with the entire captured utterance.
    decoding = Task {
      let audio = await Task.detached(priority: .userInitiated) { input.converted() }.value
      guard v == epoch else { return }
      guard let audio else {
        unavailable()
        return
      }
      #if DEBUG
        // Without the optional model, isolate tests from system speech permissions.
        if DebugFixture.current == .voiceSample && !useSimulatorModel {
          result("给家人看看花", final: true, failed: false, v)
          return
        }
        if DebugFixture.current == .voiceDelayed {
          // Simulate a final response arriving after the user cancelled decoding.
          Task {
            try? await Task.sleep(for: .seconds(2))
            result("我想看花", final: true, failed: false, v)
          }
          return
        }
        if DebugFixture.current == .voicePartial {
          result("怎么切换", final: false, failed: false, v)
          result(nil, final: false, failed: true, v)
          return
        }
        if DebugFixture.current == .voiceFailure {
          result(nil, final: false, failed: true, v)
          return
        }
      #endif
      #if targetEnvironment(simulator) && canImport(whisper)
        if useSimulatorModel {
          let line = await SimulatorSpeech.shared.decode(audio)
          result(line, final: true, failed: line == nil, v)
          return
        }
      #endif
      guard let req = startRecognition(v) else {
        result(nil, final: false, failed: true, v)
        return
      }
      req.append(audio)
      finishRecognition(req, v)
    }
  }

  private func startRecognition(_ v: Int) -> SFSpeechAudioBufferRecognitionRequest? {
    guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
      return nil
    }
    let req = SFSpeechAudioBufferRecognitionRequest()
    request = req
    req.requiresOnDeviceRecognition = true
    req.shouldReportPartialResults = true
    req.contextualStrings = ["切换镜头", "点哪里", "下一步", "摄像头", "麦克风", "画面关了"]
    task = recognizer.recognitionTask(with: req) { [weak self, weak req] result, error in
      let line = result?.bestTranscription.formattedString
      let final = result?.isFinal == true
      DispatchQueue.main.async { [weak self, weak req] in
        guard let self, let req, self.request === req else { return }
        self.result(line, final: final, failed: error != nil, v)
      }
    }
    return req
  }

  private func finishRecognition(_ req: SFSpeechAudioBufferRecognitionRequest, _ v: Int) {
    req.endAudio()
    timeout = Task {
      do { try await Task.sleep(for: .seconds(12)) } catch { return }
      result(nil, final: false, failed: true, v)
    }
  }

  private func result(_ line: String?, final: Bool, failed: Bool, _ v: Int) {
    guard epoch == v, phase == .listening || phase == .transcribing else { return }
    let text = line?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if !text.isEmpty { caption = text }
    guard final || failed else { return }
    if phase == .listening {
      // Speech can declare an endpoint or fail before the user is done. Keep recording.
      request = nil
      task = nil
      return
    }
    let draft = caption
    stop()
    if failed && draft.isEmpty {
      onUnavailable?()
    } else if failed || text.isEmpty {
      onIncomplete?(draft)
    } else {
      onQuestion?(text)
    }
  }
}
