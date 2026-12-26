import AVFoundation
import CoreImage
import Foundation

final class SpeechProbe: @unchecked Sendable {
    private let voice = AVSpeechSynthesizer()
    private let lock = NSLock()
    private var frames = 0
    private var peak: Float = 0
    private func measure(_ buffer: AVAudioBuffer) {
        guard let pcm = buffer as? AVAudioPCMBuffer, let samples = pcm.floatChannelData?[0] else { return }
        lock.lock()
        defer { lock.unlock() }
        frames += Int(pcm.frameLength)
        for i in 0..<Int(pcm.frameLength) { peak = max(peak,abs(samples[i])) }
    }
    private func snapshot() -> (Int, Float) {
        lock.lock()
        defer { lock.unlock() }
        return (frames, peak)
    }
    @MainActor func test() async -> [String:Any] {
        guard let chinese=AVSpeechSynthesisVoice(language:"zh-CN") else { return ["voice":false] }
        let u=AVSpeechUtterance(string:Locale.current.localizedString(forLanguageCode:"zh") ?? "zh")
        u.voice=chinese
        voice.write(u) { [weak self] b in self?.measure(b) }
        for _ in 0..<60 {
            try? await Task.sleep(for:.milliseconds(100))
            if snapshot().1 > 0 { break }
        }
        voice.stopSpeaking(at:.immediate)
        let (n,p)=snapshot()
        return ["voice":true,"language":chinese.language,"nonSilent":p>0,"sampledFrames":n,"peak":p]
    }
}

enum ImageProbe {
    static func make() -> CGImage? {
        // Synthetic sample only. Solid bands with a central card.
        let bounds = CGRect(x:0,y:0,width:320,height:200)
        let base=CIImage(color:CIColor(red:0.09,green:0.29,blue:0.31)).cropped(to:bounds)
        let card=CIImage(color:CIColor(red:1,green:0.77,blue:0.34)).cropped(to:bounds.insetBy(dx:90,dy:25))
        return CIContext(options:[.useSoftwareRenderer:true]).createCGImage(card.composited(over:base),from:bounds)
    }
}
