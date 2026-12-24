#if DEBUG
  import AVFoundation

  /// Used only by the isolated UI test process. Never load fixtures in the user's database.
  enum DebugFixture: String {
    case denied, cameraLost, voiceUnavailable, saveFailure, statistics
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

    // PRD §6.3. Use an extra sample attempt to check that it never affects the denominator.
    static func historyExamples() -> [Lesson] {
      let outcomes: [Outcome] = [
        .done, .done, .quit, .done, .limited, .changed, .interrupted, .done, .done,
      ]
      return outcomes.enumerated().map { index, end in
        var lesson = Lesson(.recover, challenge: true, live: index != 8)
        lesson.start = Date(timeIntervalSince1970: 1_790_000_000 + Double(index * 60))
        lesson.date = lesson.start
        if end == .done {
          lesson.apply(.camera)
          lesson.apply(.flip)
          lesson.apply(.flip)
        }
        lesson.end = end
        if index == 1 { lesson.delivered(2) }
        lesson.external = index == 7
        return lesson
      }
    }
  }
#endif
