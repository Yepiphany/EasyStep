import Foundation
@main struct MacRunner {
    @MainActor static func main() async throws {
        let f=URL(fileURLWithPath:"../research/easystep-ai/cases.json")
        var report=try await runChecks(f)
        let probe=SpeechProbe()
        report["speech"] = await probe.test()
        if let image=ImageProbe.make() { report["coreImage"]=[image.width,image.height] }
        report["platform"]="macOS"
        let data=try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys])
        try data.write(to:URL(fileURLWithPath:CommandLine.arguments[1]),options:.atomic)
    }
}
