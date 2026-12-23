import SwiftUI
import Speech
import AVFoundation

@main struct LabApp:App {
    var body:some Scene { WindowGroup { LabView() } }
}

struct LabView: View {
    @StateObject private var hw=Hardware()
    @StateObject private var voice=Voice()
    @Environment(\.scenePhase) private var phase
    @State private var ran=false
    @State private var testing="未运行"
    @State private var sample:CGImage?
    @State private var answer=""
    @State private var request:Task<Void,Never>?
    @State private var ticket=0
    var body:some View {
        NavigationStack {
            List {
                Section("c · e  本机镜头与转动") {
                    ZStack {
                        Color.black
                        if let img=hw.frame ?? sample {
                            Image(decorative:img,scale:1).resizable().aspectRatio(contentMode:.fit)
                        } else {Text(hw.status).foregroundStyle(.white)}
                    }.frame(height:210).clipShape(RoundedRectangle(cornerRadius:12))
                    Text(sample == nil ? hw.status : "Core Image 样例 · 未开相机")
                    HStack {
                        Button(hw.frame == nil && !hw.busy ? "打开画面":"关闭画面") {
                            invalidate()
                            sample=nil
                            if hw.frame != nil || hw.busy { hw.close() } else { hw.open(hw.rear) }
                        }
                        Button("切换镜头") { invalidate();hw.open(!hw.rear) }.disabled(hw.frame==nil || hw.busy)
                        Button("样例") { invalidate();hw.close();sample=ImageProbe.make() }
                    }.buttonStyle(.bordered)
                    Toggle("后置时检测手机转动",isOn:$hw.observe)
                        .onChange(of:hw.observe) { _,_ in hw.updateMotion() }
                    Text(hw.movement)
                    Text("画面帧 \(hw.frameCount)  ·  转动样本 \(hw.sensorCount)").monospacedDigit()
                    Text("已确认镜头  " + hw.transitions.suffix(6).joined(separator:" → "))
                }
                Section("e · 语音只在本机处理") {
                    HStack {
                        Button("试读") {voice.speak()}
                        Button("试说") {Task {await voice.listen()}}.disabled(voice.listening)
                        Button("停止并清空") {voice.stop()}
                    }.buttonStyle(.bordered)
                    Text(voice.note)
                }
                #if targetEnvironment(simulator)
                Section("b · d  回环服务 · 仅合成问题") {
                    Text("固定状态为 T2、画面关、前置、模拟静音关、起点、一级解释。点下方问题即发送该样例。")
                    Button("花想给闺女瞧瞧，咋黑了？") { ask("花想给闺女瞧瞧，咋黑了？") }
                    Button("我不想让她看见我。") { ask("我不想让她看见我。") }
                    Button("取消") {invalidate()}
                    Text(answer)
                    Text("自动检查  " + testing)
                }
                #endif
            }.navigationTitle("EasyStep 验证台").navigationBarTitleDisplayMode(.inline)
        }
        .onChange(of:phase) { _,state in
            if state == .background {
                invalidate();hw.close("已暂停，请主动重开");voice.stop()
            }
        }
        .task {
            #if targetEnvironment(simulator)
            if !ran && ProcessInfo.processInfo.arguments.contains("--probe") {
                ran=true
                await test()
            }
            #endif
        }
    }
    func invalidate() {ticket+=1; request?.cancel();answer=""}
    func ask(_ text:String) {
        invalidate()
        let n=ticket
        answer="请求中，可以继续操作"
        let q=Question(question:text,task:"T2",video:"off_front",muted:false,last:"start",level:1)
        request=Task { @MainActor in
            let tag=await Network.classify(q)
            guard n==ticket,!Task.isCancelled else {return}
            switch Gate.safe(tag,q) {
            case "show_item":answer="模型理解 · 模拟通话还在。画面关着，现在看不到桌上的东西。"
            case "restore":answer="模型理解 · 画面已关，打开后先显示前置。"
            case "privacy_unclear":answer="模型理解 · 您想保持关闭，还是展示东西？"
            case "stay_off":answer="模型理解 · 可以保持关闭。"
            default:answer="本机固定帮助 · 请选择要了解的状态"
            }
        }
    }
    @MainActor func test() async {
        testing="进行中"
        do {
            let f=Bundle.main.url(forResource:"cases",withExtension:"json")!
            var report=try await runChecks(f)
            report["platform"]="iOS Simulator "+UIDevice.current.systemVersion
            report["motionAvailable"]=hw.available
            report["supportsLocalSpeech"]=voice.supportsLocal
            report["frontCamera"]=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.front) != nil
            report["backCamera"]=AVCaptureDevice.default(.builtInWideAngleCamera,for:.video,position:.back) != nil
            let probe=SpeechProbe()
            report["speech"]=await probe.test()
            if let image=ImageProbe.make() {report["coreImage"]=[image.width,image.height]}
            let file=URL.documentsDirectory.appending(path:"p5.json")
            try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:file,options:.atomic)
            testing="结果已保存"
        } catch {testing="检查失败"}
    }
}
