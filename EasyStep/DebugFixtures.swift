#if DEBUG
  import Foundation

  /// Used only by the isolated UI test process. Never load fixtures in the user's database.
  enum DebugFixture: String {
    case denied, cameraLost, voiceUnavailable
    case voiceSample, voiceManual, voiceSilence

    static let current: DebugFixture? = {
      guard CommandLine.arguments.contains("-isolated"),
        let name = ProcessInfo.processInfo.environment["EASYSTEP_FIXTURE"]
      else { return nil }
      return DebugFixture(rawValue: name)
    }()
  }
#endif
