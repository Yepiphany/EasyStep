import AVFoundation
import CoreImage
import CoreMotion
import UIKit

// Only the capture queue may configure or run the session. No photo, movie or audio output.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
  let queue = DispatchQueue(label: "EasyStep.capture", qos: .userInitiated)
  private var session: AVCaptureSession?
  private var output: AVCaptureVideoDataOutput?
  private let context = CIContext(options: [.cacheIntermediates: false])
  private var last = -Double.infinity
  // Do not accumulate full video frames while the UI is busy.
  private let frameSlot = DispatchSemaphore(value: 1)
  private var deliver: ((CGImage?) -> Void)?
  private func clear() {
    output?.setSampleBufferDelegate(nil, queue: nil)
    session?.stopRunning()
    output = nil
    session = nil
    deliver = nil
  }
  func stop() { queue.async { self.clear() } }
  func start(rear: Bool, frame: @escaping (CGImage?) -> Void) {
    queue.async {
      self.clear()
      let s = AVCaptureSession()
      if s.canSetSessionPreset(.hd1280x720) { s.sessionPreset = .hd1280x720 }
      let out = AVCaptureVideoDataOutput()
      out.alwaysDiscardsLateVideoFrames = true
      guard
        let device = AVCaptureDevice.default(
          .builtInWideAngleCamera, for: .video, position: rear ? .back : .front),
        let input = try? AVCaptureDeviceInput(device: device), s.canAddInput(input)
      else {
        frame(nil)
        return
      }
      s.addInput(input)
      guard s.canAddOutput(out) else {
        frame(nil)
        return
      }
      s.addOutput(out)
      if let c = out.connection(with: .video) {
        if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle = 90 }
        if c.isVideoMirroringSupported {
          c.automaticallyAdjustsVideoMirroring = false
          c.isVideoMirrored = !rear
        }
      }
      self.session = s
      self.output = out
      self.deliver = frame
      self.last = -.infinity
      out.setSampleBufferDelegate(self, queue: self.queue)
      s.startRunning()
      if !s.isRunning {
        self.clear()
        frame(nil)
      }
    }
  }
  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    let t = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
    guard output === self.output, t - last > 0.045,
      let pixel = CMSampleBufferGetImageBuffer(sampleBuffer)
    else { return }
    guard frameSlot.wait(timeout: .now()) == .success else { return }
    defer { DispatchQueue.main.async { [frameSlot] in frameSlot.signal() } }
    last = t
    let image = CIImage(cvPixelBuffer: pixel)
    deliver?(context.createCGImage(image, from: image.extent))
  }
}

@MainActor final class Preview: ObservableObject {
  private let camera = Camera()
  private let motion = CMMotionManager()
  private let queue = OperationQueue()
  private var filter = Stability()
  private var version = 0, motionVersion = 0
  private var last = ContinuousClock.now
  private var watchdog: Task<Void, Never>?
  private var motionWatchdog: Task<Void, Never>?
  private var lastMotion = ContinuousClock.now
  #if DEBUG
    // Inspect these counters at breakpoints during the two-sensor acceptance run.
    private(set) var deliveredFrames = 0
    private(set) var deliveredMotionSamples = 0
    private var testStartCount = 0
  #endif
  @Published private(set) var frame: CGImage?
  @Published private(set) var movement = ""
  var motionAvailable: Bool { motion.isDeviceMotionAvailable }

  func stopMotion() {
    motionVersion += 1
    motionWatchdog?.cancel()
    motionWatchdog = nil
    motion.stopDeviceMotionUpdates()
    filter = Stability()
    movement = ""
  }
  func observeMotion() {
    stopMotion()
    guard frame != nil, motionAvailable else {
      movement = "暂时无法检测"
      return
    }
    let v = motionVersion
    queue.maxConcurrentOperationCount = 1
    motion.deviceMotionUpdateInterval = 0.05
    movement = "测量中"
    lastMotion = .now
    motionWatchdog = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        guard let self, self.motionVersion == v else { return }
        if self.lastMotion.duration(to: .now) > .seconds(2) {
          self.stopMotion()
          self.movement = "暂时无法检测"
          return
        }
      }
    }
    motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
      let rate = data?.rotationRate
      let time = data?.timestamp
      Task { @MainActor in
        guard let self, self.motionVersion == v else { return }
        guard let rate, let time else {
          self.stopMotion()
          self.movement = "暂时无法检测"
          return
        }
        self.lastMotion = .now
        #if DEBUG
          self.deliveredMotionSamples += 1
        #endif
        let next = self.filter.sample(x: rate.x, y: rate.y, z: rate.z, time: time)
        if next != self.movement { self.movement = next }
      }
    }
  }
  func stop() {
    version += 1
    watchdog?.cancel()
    stopMotion()
    frame = nil
    camera.stop()
  }
  func start(rear: Bool, ready: @escaping () -> Void, failed: @escaping () -> Void) {
    stop()
    let v = version
    #if DEBUG
      if DebugFixture.current == .cameraLost {
        // Front frame, failed rear switch, successful front rollback, then loss of both inputs.
        testStartCount += 1
        Task { [weak self] in
          try? await Task.sleep(for: .milliseconds(800))
          guard let self, self.version == v else { return }
          guard !rear, self.testStartCount <= 3, let image = UIImage(named: "SelfFrame")?.cgImage
          else {
            failed()
            return
          }
          self.frame = image
          ready()
        }
        return
      }
    #endif
    last = .now
    watchdog = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard let self, self.version == v else { return }
        if self.last.duration(to: .now) > .seconds(3) {
          self.stop()
          failed()
          return
        }
      }
    }
    camera.start(rear: rear) { [weak self] image in
      Task { @MainActor in
        guard let self, self.version == v else { return }
        guard let image else {
          self.stop()
          failed()
          return
        }
        let first = self.frame == nil
        #if DEBUG
          self.deliveredFrames += 1
        #endif
        self.frame = image
        self.last = .now
        if first { ready() }
      }
    }
  }
}
