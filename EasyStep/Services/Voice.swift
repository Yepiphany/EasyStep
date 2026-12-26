import AVFoundation
import UIKit

enum OrbPhase {
  case idle, introducing, guiding, preparing, listening, recorded, encoding, waiting, speaking, feedback
  var canSendRecording: Bool { self == .listening || self == .recorded }
  var showsControls: Bool { canSendRecording || self == .encoding || self == .waiting }
}

@MainActor @Observable
final class Voice: NSObject {
  var phase = OrbPhase.idle
  var onUnavailable: (() -> Void)?
  var onSilence: (() -> Void)?
  var onRecording: ((Data) -> Void)?
  var onAudioError: (() -> Void)?
  var onInterrupted: (() -> Void)?
  private var epoch = 0
  private var output: AVAudioEngine?
  private var player: AVAudioPlayerNode?
  private var pendingAudio = Data()
  private var buffersInFlight = 0
  private var playbackFailed = false
  private var replyEnded = false
  #if DEBUG
    private(set) var playedAudio = false
  #endif
  private var textTimeout: Task<Void, Never>?
  private var engine = AVAudioEngine()
  @ObservationIgnored private var input: SpeechInput?
  private(set) var recordingLevels: [Float] = []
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
        } else if self.phase != .idle {
          self.onInterrupted?()
        }
      }
    }
  }
  func stop() {
    epoch += 1
    player?.stop()
    output?.stop()
    player = nil
    output = nil
    pendingAudio = Data()
    buffersInFlight = 0
    playbackFailed = false
    replyEnded = false
    textTimeout?.cancel()
    textTimeout = nil
    #if DEBUG
      playedAudio = false
      sampleVoice?.stopSpeaking(at: .immediate)
      sampleVoice = nil
    #endif
    endCapture()
    input = nil
    encodingTask?.cancel()
    encodingTask = nil
    caption = ""
    phase = .idle
  }

  private func endCapture() {
    timeout?.cancel()
    timeout = nil
    recordingLevels.removeAll(keepingCapacity: true)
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
  func display(_ text: String, phase: OrbPhase = .speaking) {
    caption = text
    self.phase = phase
  }

  // Buffer only while AVAudioSession activates. Each following PCM block is queued in order.
  func enqueue(_ pcm: Data) {
    guard !playbackFailed, !pcm.isEmpty else { return }
    if player != nil {
      schedule(pcm)
      return
    }
    pendingAudio.append(pcm)
    guard !sessionRequested else { return }
    activate(recording: false) { [weak self] ok in
      guard let self else { return }
      guard ok, let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)
      else { self.failPlayback(); return }
      let engine = AVAudioEngine()
      let node = AVAudioPlayerNode()
      engine.attach(node)
      engine.connect(node, to: engine.mainMixerNode, format: format)
      do {
        try engine.start()
        self.output = engine
        self.player = node
        self.schedule(self.pendingAudio)
        self.pendingAudio = Data()
        node.play()
        #if DEBUG
          self.playedAudio = true
        #endif
      } catch { self.failPlayback() }
    }
  }

  private func schedule(_ pcm: Data) {
    guard let player, let buffer = AVAudioPCMBuffer(
      pcmFormat: player.outputFormat(forBus: 0), frameCapacity: AVAudioFrameCount(pcm.count / 2)),
      let channel = buffer.floatChannelData?[0]
    else { failPlayback(); return }
    buffer.frameLength = buffer.frameCapacity
    pcm.withUnsafeBytes { raw in
      for i in 0..<Int(buffer.frameLength) {
        let sample = raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)
        channel[i] = Float(Int16(littleEndian: sample)) / 32_768
      }
    }
    let v = epoch
    buffersInFlight += 1
    phase = .speaking
    player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { @Sendable [weak self] _ in
      Task { @MainActor in
        guard let self, self.epoch == v else { return }
        self.buffersInFlight -= 1
        if self.replyEnded && self.buffersInFlight == 0 { self.stop() }
      }
    }
  }

  private func failPlayback() {
    pendingAudio = Data()
    playbackFailed = true
    onAudioError?()
    if replyEnded { finishReply() }
  }

  func finishReply() {
    replyEnded = true
    guard pendingAudio.isEmpty, buffersInFlight == 0 else { return }
    if player != nil && !playbackFailed {
      stop()
    } else {
      // If only text is available, leave the generated caption readable.
      let v = epoch
      textTimeout = Task {
        try? await Task.sleep(for: .seconds(max(5, Double(caption.count) / 4)))
        if !Task.isCancelled && epoch == v { stop() }
      }
    }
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
    private var sampleVoice: AVSpeechSynthesizer?

    private func startSample(_ fixture: DebugFixture, _ v: Int) {
      if fixture == .voiceSilence {
        beginCapture(sampleRate: 16_000, v)
        return
      }
      if CommandLine.arguments.contains("-liveModel") {
        guard let example = ProcessInfo.processInfo.environment["EASYSTEP_TEST_QUESTION"] else {
          unavailable()
          return
        }
        let synth = AVSpeechSynthesizer()
        sampleVoice = synth
        let question = AVSpeechUtterance(string: example)
        question.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        synth.write(question) { @Sendable [weak self] buffer in
          guard let audio = buffer as? AVAudioPCMBuffer else { return }
          let rate = audio.format.sampleRate
          let frames = Int(audio.frameLength)
          let samples = audio.floatChannelData.map {
            Array(UnsafeBufferPointer(start: $0[0], count: frames))
          } ?? []
          Task { @MainActor in
            guard let self, self.epoch == v else { return }
            if frames == 0 {
              self.holdRecording()
              return
            }
            if self.phase == .preparing { self.beginCapture(sampleRate: rate, v) }
            if samples.isEmpty { self.unavailable() }
            else { self.receive(samples, v) }
          }
        }
        return
      }
      beginCapture(sampleRate: 16_000, v)
      for level: Float in [0.01, 0.02, 0.05, 0.014, 0.035, 0.09, 0.022, 0.055, 0.1] {
        receive(Array(repeating: level, count: 960), v)
      }
      if fixture == .voiceSample { receive(Array(repeating: 0, count: 16_000 * 4), v) }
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
        guard epoch == v, phase == .listening else { return }
        guard input?.heardSpeech == true || input?.startingToSpeak == true else {
          stop()
          onSilence?()
          return
        }
        try await Task.sleep(for: .seconds(18))
        guard epoch == v else { return }
        holdRecording()
      } catch { return }
    }
  }

  private func receive(_ block: [Float], _ v: Int) {
    guard v == epoch, phase == .listening, !block.isEmpty else { return }
    input?.append(block)
    if recordingLevels.count == 9 { recordingLevels.removeLast() }
    recordingLevels.insert(input?.level ?? 0, at: 0)
  }

  // Reaching the recording limit releases the microphone, never the audio to the network.
  private func holdRecording() {
    guard phase == .listening else { return }
    phase = .recorded
    endCapture()
  }

  func sendRecording() {
    guard phase.canSendRecording, let input else { return }
    guard input.heardSpeech else {
      stop()
      onSilence?()
      return
    }
    // Leave the sendable state before encoding, so a second tap cannot submit twice.
    phase = .encoding
    endCapture()
    self.input = nil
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
