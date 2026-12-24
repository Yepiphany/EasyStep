#if DEBUG
  import AVFoundation

  /// Used only by the isolated UI test process. Never load fixtures in the user's database.
  enum DebugFixture: String {
    case denied, cameraLost, voiceUnavailable
    case voiceSample, voiceFailure, voicePartial, voiceDelayed, voiceSilence

    var isVoiceSample: Bool {
      [.voiceSample, .voiceFailure, .voicePartial, .voiceDelayed, .voiceSilence].contains(self)
    }

    static func audioSample() -> (rate: Double, samples: [Float])? {
      guard let url = Bundle.main.url(forResource: "line1", withExtension: "m4a"),
        let file = try? AVAudioFile(forReading: url),
        let buffer = AVAudioPCMBuffer(
          pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
        (try? file.read(into: buffer)) != nil, let channel = buffer.floatChannelData?[0]
      else { return nil }
      let samples = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
      return (file.processingFormat.sampleRate, samples)
    }

    static let current: DebugFixture? = {
      guard CommandLine.arguments.contains("-isolated"),
        let name = ProcessInfo.processInfo.environment["EASYSTEP_FIXTURE"]
      else { return nil }
      return DebugFixture(rawValue: name)
    }()
  }
#endif
