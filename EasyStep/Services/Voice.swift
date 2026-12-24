import AVFoundation
import Speech
import UIKit

enum OrbPhase { case idle, preparing, listening, waiting, speaking }

@MainActor @Observable
final class Voice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
  var phase = OrbPhase.idle
  var onPlay: ((Hint) -> Void)?
  var onUnavailable: (() -> Void)?
  var onQuestion: ((String) -> Void)?
  var onAudioError: (() -> Void)?
  private var clips: [String: String] = [:]
  private var epoch = 0
  private var player: AVAudioPlayer?
  private var synth = AVSpeechSynthesizer()
  private var pending: AVSpeechUtterance?
  private var prompt: Hint?
  private var engine = AVAudioEngine()
  private var task: SFSpeechRecognitionTask?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
  private var timeout: Task<Void, Never>?
  private var partial = ""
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
      Task { @MainActor in if self.phase != .waiting { self.stop() } }
    }
  }
  func stop() {
    epoch += 1
    timeout?.cancel()
    timeout = nil
    if let player { audioQueue.async { player.stop() } }
    player = nil
    pending = nil
    prompt = nil
    if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
    if installed {
      engine.stop()
      engine.inputNode.removeTap(onBus: 0)
      installed = false
    }
    task?.cancel()
    task = nil
    request?.endAudio()
    request = nil
    partial = ""
    if sessionRequested {
      sessionRequested = false
      audioQueue.async {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      }
    }
    phase = .idle
  }
  func say(_ hint: Hint) {
    stop()
    activate(recording: false) { [weak self] ok in
      guard let self else { return }
      guard ok else {
        self.stop()
        self.onAudioError?()
        return
      }
      self.play(hint)
    }
  }
  private func play(_ hint: Hint) {
    if let name = clips[hint.line],
      let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
      let audio = try? AVAudioPlayer(contentsOf: url)
    {
      player = audio
      audio.delegate = self
      audioQueue.async { [weak self] in
        let started = audio.play()
        DispatchQueue.main.async { [weak self] in
          guard let self, self.player === audio else { return }
          if started {
            self.phase = .speaking
            self.onPlay?(hint)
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
  private func synthesize(_ hint: Hint) {
    let u = AVSpeechUtterance(string: hint.line)
    u.voice = AVSpeechSynthesisVoice(language: "zh-CN")
    u.rate = 0.45
    pending = u
    prompt = hint
    synth.speak(u)
  }
  nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    Task { @MainActor in if self.player === player { self.stop() } }
  }
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance
  ) {
    Task { @MainActor in
      if self.pending === utterance, let hint = self.prompt {
        self.phase = .speaking
        self.onPlay?(hint)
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
    #if DEBUG
      if DebugFixture.current == .voiceUnavailable {
        unavailable()
        return
      }
    #endif
    phase = .preparing
    let v = epoch
    Task {
      guard epoch == v else { return }
      guard let recognizer, recognizer.supportsOnDeviceRecognition else {
        unavailable()
        return
      }
      let status = await withCheckedContinuation { c in
        SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
      }
      guard v == epoch else { return }
      guard status == .authorized else {
        unavailable()
        return
      }
      let permitted = await AVAudioApplication.requestRecordPermission()
      guard v == epoch else { return }
      guard permitted, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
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
      let req = SFSpeechAudioBufferRecognitionRequest()
      req.requiresOnDeviceRecognition = true
      req.shouldReportPartialResults = true
      req.contextualStrings = ["切换镜头", "点哪里", "下一步", "摄像头", "麦克风", "画面关了"]
      activate(recording: true) { [self] ok in
        guard ok, UIApplication.shared.applicationState == .active else {
          self.unavailable()
          return
        }
        self.startInput(recognizer, req, v)
      }
    }
  }
  private func startInput(
    _ recognizer: SFSpeechRecognizer, _ req: SFSpeechAudioBufferRecognitionRequest, _ v: Int
  ) {
    do {
      engine = AVAudioEngine()
      let node = engine.inputNode
      let format = node.outputFormat(forBus: 0)
      guard format.channelCount > 0, format.sampleRate > 0 else {
        unavailable()
        return
      }
      request = req
      node.installTap(onBus: 0, bufferSize: 1024, format: format) { b, _ in req.append(b) }
      installed = true
      task = recognizer.recognitionTask(with: req, resultHandler: handler(v))
      try engine.start()
      phase = .listening
      schedule(v, delay: 12)
    } catch { unavailable() }
  }
  private func handler(_ v: Int) -> (SFSpeechRecognitionResult?, Error?) -> Void {
    return { [weak self] result, error in
      let line = result?.bestTranscription.formattedString
      let final = result?.isFinal == true
      Task { @MainActor in
        guard let self, self.epoch == v else { return }
        if let line, !line.isEmpty { self.partial = line }
        if final || error != nil {
          self.commit()
          return
        }
        self.schedule(v, delay: 1.6)
      }
    }
  }
  private func schedule(_ v: Int, delay: Double) {
    timeout?.cancel()
    timeout = Task {
      do { try await Task.sleep(for: .seconds(delay)) } catch { return }
      guard epoch == v else { return }
      commit()
    }
  }
  func commit() {
    let line = partial
    stop()
    onQuestion?(line)
  }
}
