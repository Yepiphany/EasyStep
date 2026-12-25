#if targetEnvironment(simulator) && canImport(whisper)
  import AVFoundation
  import whisper

  /// Some runtimes advertise on-device Chinese dictation but lack its model files.
  /// Only simulator builds with the optional, verified assets use this decoder.
  actor SimulatorSpeech {
    static let shared = SimulatorSpeech()
    static let model = Bundle.main.url(forResource: "ggml-base-q5_1", withExtension: "bin")

    func preview(_ input: SpeechInput) -> String? {
      guard !Task.isCancelled, let audio = input.converted(), audio.frameLength >= 12_000 else {
        return nil
      }
      return decode(audio, preview: true)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func decode(_ audio: AVAudioPCMBuffer, preview: Bool = false) -> String? {
      guard let path = Self.model?.path, let samples = audio.floatChannelData?[0],
        !Task.isCancelled
      else { return nil }
      var config = whisper_context_default_params()
      config.use_gpu = false
      guard let ctx = whisper_init_from_file_with_params(path, config) else { return nil }
      defer { whisper_free(ctx) }
      var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
      params.n_threads = Int32(min(4, ProcessInfo.processInfo.activeProcessorCount))
      if preview {
        // Fifty encoder frames per second. Keep context short for low-latency previews.
        params.audio_ctx = min(1500, max(400, Int32(audio.frameLength / 320) + 100))
      }
      params.no_context = true
      params.no_timestamps = true
      params.print_progress = false
      params.print_realtime = false
      params.print_timestamps = false
      params.print_special = false
      params.temperature_inc = 0
      params.greedy.best_of = 1
      params.suppress_nst = true
      params.abort_callback = { _ in Task.isCancelled }
      let status = "zh".withCString { language in
        params.language = language
        return "摄像头、麦克风、双箭头、切换镜头。".withCString { terms in
          params.initial_prompt = terms
          return whisper_full(ctx, params, samples, Int32(audio.frameLength))
        }
      }
      guard status == 0, !Task.isCancelled else { return nil }
      var text = ""
      for index in 0..<whisper_full_n_segments(ctx) {
        if let segment = whisper_full_get_segment_text(ctx, index) {
          text += String(cString: segment)
        }
      }
      return text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false)
        ?? text
    }
  }
#endif
