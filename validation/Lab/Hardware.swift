import AVFoundation
import CoreMotion
import CoreImage
import UIKit
import Speech

// Only the capture queue may configure or run the session. No photo, movie or audio output.
final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let queue = DispatchQueue(label:"EasyStep.capture",qos:.userInitiated)
    private var session: AVCaptureSession?
    private var output: AVCaptureVideoDataOutput?
    private let context=CIContext(options:[.cacheIntermediates:false])
    private var last = -Double.infinity
    private var deliver: ((CGImage?) -> Void)?
    private func clear() {
        output?.setSampleBufferDelegate(nil,queue:nil)
        session?.stopRunning()
        output=nil
        session=nil
        deliver=nil
    }
    func stop() { queue.async { self.clear() } }
    func start(rear:Bool, frame:@escaping (CGImage?)->Void) {
        queue.async {
            self.clear()
            let s=AVCaptureSession()
            s.sessionPreset = .medium
            let out=AVCaptureVideoDataOutput()
            out.alwaysDiscardsLateVideoFrames=true
            guard let device=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:rear ? .back : .front),
                  let input=try? AVCaptureDeviceInput(device:device), s.canAddInput(input) else { frame(nil);return }
            s.addInput(input)
            guard s.canAddOutput(out) else { frame(nil);return }
            s.addOutput(out)
            if let c=out.connection(with:.video) {
                if c.isVideoRotationAngleSupported(90) { c.videoRotationAngle=90 }
                if c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring=false
                    c.isVideoMirrored = !rear
                }
            }
            self.session=s
            self.output=out
            self.deliver=frame
            self.last = -.infinity
            out.setSampleBufferDelegate(self,queue:self.queue)
            s.startRunning()
            if !s.isRunning { self.clear(); frame(nil) }
        }
    }
    func captureOutput(_ output:AVCaptureOutput,didOutput sampleBuffer:CMSampleBuffer,from connection:AVCaptureConnection) {
        let t=CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard output === self.output, t-last>0.08,
              let pixel=CMSampleBufferGetImageBuffer(sampleBuffer) else {return}
        last=t
        let image=CIImage(cvPixelBuffer:pixel)
        deliver?(context.createCGImage(image,from:image.extent))
    }
}

@MainActor final class Hardware:ObservableObject {
    private let cam=Camera(), motion=CMMotionManager()
    private let queue=OperationQueue()
    private var epoch=0, sensorEpoch=0
    private var lastFrame=0.0
    private var watchdog:Task<Void,Never>?
    @Published var frame:CGImage?
    @Published var busy=false
    @Published var rear=false
    @Published var observe=false
    @Published var status="画面关闭，尚未采集"
    @Published var movement="转动检测未开启"
    @Published var frameCount=0
    @Published var sensorCount=0
    @Published var transitions=[String]()
    private var filter=Stability()
    var available:Bool { motion.isDeviceMotionAvailable }
    func stopMotion() {
        sensorEpoch+=1
        motion.stopDeviceMotionUpdates()
        filter=Stability()
        movement="转动检测已停止"
    }
    func updateMotion() {
        stopMotion()
        guard observe, rear, frame != nil else {return}
        guard available else {movement="设备不支持转动检测";return}
        movement="测量中"
        let key=sensorEpoch
        queue.maxConcurrentOperationCount=1
        motion.deviceMotionUpdateInterval=0.05
        motion.startDeviceMotionUpdates(to:queue) { [weak self] data,_ in
            let rate=data?.rotationRate, time=data?.timestamp
            Task { @MainActor in
                guard let self, self.sensorEpoch==key else {return}
                guard let rate, let time else { self.stopMotion();self.movement="转动数据不可用";return }
                self.sensorCount+=1
                self.movement=self.filter.sample(x:rate.x,y:rate.y,z:rate.z,time:time)
            }
        }
    }
    func close(_ reason:String="画面关闭") {
        epoch+=1
        watchdog?.cancel()
        stopMotion()
        frame=nil
        busy=false
        cam.stop()
        status=reason
    }
    func open(_ next:Bool) {
        guard !busy else {return}
        close("正在准备镜头")
        busy=true
        let key=epoch
        Task {
            let permitted=await AVCaptureDevice.requestAccess(for:.video)
            guard key==epoch else {return}
            guard permitted, UIApplication.shared.applicationState == .active else {
                close(permitted ? "回到前台后请重试" : "未授权相机，可用样例");return
            }
            lastFrame=ProcessInfo.processInfo.systemUptime
            watchdog=Task {
                while !Task.isCancelled && key==epoch {
                    try? await Task.sleep(for:.milliseconds(500))
                    guard key==epoch else {return}
                    if ProcessInfo.processInfo.systemUptime-lastFrame>3 {close("未收到画面，请重试");return}
                }
            }
            cam.start(rear:next,frame:receiver(key,next))
        }
    }
    private func receiver(_ key:Int, _ next:Bool) -> (CGImage?) -> Void {
            return { [weak self] image in
                Task { @MainActor in
                    guard let self, key==self.epoch else {return}
                    guard let image else {self.close("镜头不可用，可用样例");return}
                    self.lastFrame=ProcessInfo.processInfo.systemUptime
                    self.frame=image
                    self.frameCount+=1
                    if self.busy {
                        self.busy=false
                        self.rear=next
                        self.status=next ? "后置画面" : "前置画面"
                        self.transitions.append(next ? "rear":"front")
                        self.updateMotion()
                    }
                }
            }
    }
}

@MainActor final class Voice:ObservableObject {
    private let synth=AVSpeechSynthesizer(), engine=AVAudioEngine()
    private let recognizer=SFSpeechRecognizer(locale:Locale(identifier:"zh-CN"))
    private var recognition:SFSpeechRecognitionTask?
    private var input:SFSpeechAudioBufferRecognitionRequest?
    private var tap=false, epoch=0
    @Published var note="只在本机转写，不发送"
    @Published var listening=false
    var supportsLocal:Bool { recognizer?.supportsOnDeviceRecognition == true }
    func stop() {
        epoch+=1
        synth.stopSpeaking(at:.immediate)
        if tap {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            tap=false
        }
        input?.endAudio()
        recognition?.cancel()
        recognition=nil
        input=nil
        if listening { try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation) }
        listening=false
        note="已停止"
    }
    func speak() {
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let u=AVSpeechUtterance(string:"这是模拟通话。您可以自己试一试。")
        u.voice=AVSpeechSynthesisVoice(language:"zh-CN")
        synth.speak(u)
    }
    func listen() async {
        stop()
        let key=epoch
        guard let recognizer, supportsLocal, recognizer.isAvailable else {note="本机中文转写不可用，改用点选";return}
        let auth=await withCheckedContinuation { next in
            SFSpeechRecognizer.requestAuthorization { next.resume(returning:$0) }
        }
        guard key==epoch else {return}
        guard auth == .authorized else {note="语音权限不可用，改用点选";return}
        let ok=await AVAudioApplication.requestRecordPermission()
        guard key==epoch else {return}
        guard ok, UIApplication.shared.applicationState == .active else {note="收音未开启，可重试或点选";return}
        let req=SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition=true
        req.shouldReportPartialResults=true
        do {
            let session=AVAudioSession.sharedInstance()
            try session.setCategory(.record,mode:.measurement)
            try session.setActive(true)
            listening=true
            input=req
            let node=engine.inputNode, format=engine.inputNode.outputFormat(forBus:0)
            guard format.sampleRate>0, format.channelCount>0 else {stop();note="无可用输入";return}
            node.installTap(onBus:0,bufferSize:1024,format:format) { buffer,_ in req.append(buffer) }
            tap=true
            recognition=recognizer.recognitionTask(with:req) { [weak self] r,error in
                let text=r?.bestTranscription.formattedString
                let end=(r?.isFinal==true || error != nil)
                Task { @MainActor in
                    guard let self,key==self.epoch else {return}
                    if end {self.stop()}
                    self.note=text ?? "未能本地转写，可改点选"
                }
            }
            try engine.start()
            note="正在听您的问题，点停止可清空"
        } catch {stop();note="无法收音，改用点选"}
    }
}
