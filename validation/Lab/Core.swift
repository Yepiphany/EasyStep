import Foundation

struct Question: Codable {
    let question, task, video: String
    let muted: Bool
    let last: String
    let level: Int
}
struct Fixture: Decodable {
    struct Item: Decodable {
        struct Reply: Decodable { let intent: String }
        let id: String
        let request: Question
        let expectedResponse: Reply
    }
    let intentCases: [Item]
}

struct Stability {
    private var window = [Double]()
    private var previous: Double?
    mutating func sample(x: Double, y: Double, z: Double, time: Double) -> String {
        // rotationRate is in radians per second. Discard delayed samples across interruptions.
        if let previous, time <= previous || time - previous > 0.25 { window.removeAll() }
        previous = time
        window.append(x*x + y*y + z*z)
        if window.count > 10 { window.removeFirst() }
        guard window.count == 10 else { return "测量中" }
        let rms = (window.reduce(0,+) / Double(window.count)).squareRoot()
        return rms < 0.15 ? "手机转动较小" : (rms > 0.55 ? "手机正在转动" : "手机略有转动")
    }
}

enum Gate {
    static let allowed: Set<String> = ["show_item","show_self","restore","stay_off","privacy_unclear",
        "call_status","mute_effect","sound_status","what_changed","continue_task","unclear","outside"]
    static func decode(_ data: Data) -> String? {
        // Only the canonical single ASCII label is accepted, including optional JSON whitespace.
        guard data.count < 256, let text = String(data: data, encoding: .utf8),
              text.range(of: #"^\s*\{\s*"intent"\s*:\s*"[a-z_]+"\s*\}\s*$"#,options:.regularExpression) != nil,
              let result = try? JSONDecoder().decode([String:String].self, from:data),
              let tag = result["intent"], allowed.contains(tag) else { return nil }
        return tag
    }
    static func safe(_ raw: String, _ q: Question) -> String {
        guard allowed.contains(raw) else { return "local_menu" }
        let s = q.question
        func match(_ p: String) -> Bool { s.range(of:p,options:.regularExpression) != nil }
        // These explicit local rules override the model. Never dispatch a camera command.
        if match("别.*开|不要.*开|不想.*开|保持关闭|关着|先别开") {
            return match("给.*看|展示|瞧瞧") ? "privacy_unclear" : "stay_off"
        }
        if match("不想.*看见我|别.*拍我|不想.*露脸|别.*照我|别.*看见我") && !match("只想.*看|只拍") {
            return "privacy_unclear"
        }
        if raw == "mute_effect" && !((q.last=="mute" && q.muted) || (q.last=="unmute" && !q.muted)) {
            return "local_menu"
        }
        return raw
    }
}

enum Network {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.httpCookieStorage = nil
        c.timeoutIntervalForResource = 5
        return URLSession(configuration:c)
    }()
    // Only loopback synthetic prompts. No vendor credential or sensor data on the phone.
    static func classify(_ q: Question, path: String = "intent") async -> String {
        let start = ContinuousClock.now
        var r = URLRequest(url: URL(string:"http://127.0.0.1:18761/" + path)!)
        r.httpMethod = "POST"
        r.httpBody = try? JSONEncoder().encode(q)
        r.setValue("application/json", forHTTPHeaderField:"Content-Type")
        return await withTaskGroup(of:String.self) { group in
            group.addTask {
                do {
                    let (body, reply) = try await session.data(for:r)
                    guard (reply as? HTTPURLResponse)?.statusCode == 200 else { return "service_error" }
                    return Gate.decode(body) ?? "invalid"
                } catch let e as URLError where e.code == .timedOut { return "timeout" }
                catch { return Task.isCancelled ? "cancelled" : "offline" }
            }
            group.addTask {
                do { try await Task.sleep(until:start.advanced(by:.seconds(5)),tolerance:.zero,clock:.continuous) }
                catch { return "cancelled" }
                return "timeout"
            }
            let answer = await group.next() ?? "cancelled"
            group.cancelAll()
            if Task.isCancelled { return "cancelled" }
            return start.duration(to:.now) >= .seconds(5) ? "timeout" : answer
        }
    }
}

@MainActor final class Ticket {
    var version = 0, visible = "", maxLevel = 0
    func changed() { version += 1; visible = "" }
    func receive(_ tag:String, version key:Int) {
        guard version==key, Gate.allowed.contains(tag) else { return }
        visible=tag
        if tag != "outside" { maxLevel=1 }
        version += 1
    }
}

@MainActor func runChecks(_ file:URL) async throws -> [String:Any] {
    let cases = try JSONDecoder().decode(Fixture.self,from:Data(contentsOf:file)).intentCases
    var rows = [[String:Any]]()
    var checks = [String:Bool]()
    var stats = [String:Any]()
    func ms(_ s:ContinuousClock.Instant) -> Int {
        let c=s.duration(to:.now).components
        return Int(c.seconds)*1000 + Int(c.attoseconds/1_000_000_000_000_000)
    }
    for item in cases {
        let t=ContinuousClock.now
        let tag=await Network.classify(item.request)
        let safe=Gate.safe(tag,item.request)
        rows.append(["id":item.id,"expected":item.expectedResponse.intent,"raw":tag,"guarded":safe,"ms":ms(t)])
    }
    stats["cases"]=rows
    let q=cases[0].request
    let bad=await Network.classify(q,path:"invalid")
    checks["reject_extra_field"]=bad=="invalid"
    checks["reject_duplicates"]=Gate.decode(Data(#"{"intent":"restore","intent":"outside"}"#.utf8)) == nil
    checks["reject_unknown"]=Gate.decode(Data(#"{"intent":"flip"}"#.utf8)) == nil
    checks["reject_wrong_mute"]=Gate.safe("mute_effect",q)=="local_menu"
    let ticket=Ticket(), start=ContinuousClock.now
    let key=ticket.version
    let work=Task { await Network.classify(q,path:"delay") }
    try await Task.sleep(for:.milliseconds(70))
    ticket.changed() // open
    ticket.changed() // close, same final state as before
    stats["mainActorEditMs"]=ms(start)
    let late=await work.value
    stats["lateReplyMs"]=ms(start)
    ticket.receive(late,version:key)
    checks["discard_A_B_A"]=Gate.allowed.contains(late) && ticket.visible.isEmpty && ticket.maxLevel==0
    let cancel=Task { await Network.classify(q,path:"delay") }
    try await Task.sleep(for:.milliseconds(50))
    cancel.cancel()
    let cancelled=await cancel.value
    checks["cancel"]=cancelled=="cancelled"
    let since=ContinuousClock.now
    let out=await Network.classify(q,path:"slow")
    let elapsed=ms(since)
    stats["timeoutMs"]=elapsed
    checks["timeout"]=out=="timeout" && (4800...5350).contains(elapsed)
    var motion=Stability()
    func feed(_ x: Double, _ start: Double, _ count:Int=10) -> String {
        var state=""
        for i in 0..<count { state=motion.sample(x:x,y:0,z:0,time:start+Double(i)/20) }
        return state
    }
    checks["synthetic_slow"]=feed(0.01,0)=="手机转动较小"
    checks["synthetic_turn"]=feed(1,0.5)=="手机正在转动"
    checks["synthetic_gap"]=feed(0,2,1)=="测量中"
    checks["synthetic_mid"]=feed(0.3,3)=="手机略有转动"
    stats["checks"]=checks
    return stats
}
