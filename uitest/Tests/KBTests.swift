// 模拟器里长按键盘按键，让外面的 popup.py 在按住期间截屏（simctl io screenshot）。
// 计划由环境变量 PLAN 给（xcodebuild 传 TEST_RUNNER_PLAN），步骤用「;」分隔：
//   dump:名字                 记下当前键盘所有按键（标签 + frame）和整棵 UI 树 → OUTDIR/名字.txt
//   tap:标签1|标签2            点第一个找得到的按键（按标签）
//   tapxy:fx,fy               点键盘区内相对位置（0～1）
//   lp:名字:标签1|标签2         长按那个键（按住期间写标记让外面截屏）
//   lpxy:名字:fx,fy            长按键盘区内相对位置
//   lpall:名字[:跳过的标签,..]  长按当前页每个「单个符号」键（不含字母、数字、功能键）
//   sleep:秒
// 按住前写 OUTDIR/markers/<名字>.hold（同时打印 @@HOLD 名字），popup.py 看到后等 HOLD_SHOT 秒截屏。
import XCTest

final class KBTests: XCTestCase {
    let env = ProcessInfo.processInfo.environment
    lazy var out = env["OUTDIR"] ?? NSTemporaryDirectory()
    lazy var hold = Double(env["HOLD"] ?? "") ?? 4.0
    var app: XCUIApplication!

    func log(_ s: String) {
        print(s)
        let p = out + "/uitest-log.txt"
        if let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write((s + "\n").data(using: .utf8)!); h.closeFile() }
        else { try? (s + "\n").write(toFile: p, atomically: true, encoding: .utf8) }
    }

    struct K { let label: String; let frame: CGRect }

    /// 键盘区 frame：系统键盘用 app.keyboards；第三方键盘查不到时用宿主 App 报的 kbframe（键盘通知里的 frame）
    func kbFrame() -> CGRect {
        let kb = app.keyboards.firstMatch
        if kb.exists, kb.frame.height > 50 { return kb.frame }
        let l = app.staticTexts["kbframe"]
        if l.exists {
            let v = l.label.split(separator: ",").compactMap { Double($0) }
            if v.count == 4 { return CGRect(x: v[0], y: v[1], width: v[2], height: v[3]) }
        }
        let w = app.windows.firstMatch.frame
        return CGRect(x: 0, y: w.height * 0.6, width: w.width, height: w.height * 0.4)
    }

    func keys() -> [K] {
        var r: [K] = []
        let kb = app.keyboards.firstMatch
        let root: XCUIElement = kb.exists ? kb : app
        guard let snap = try? root.snapshot() else { return r }
        func walk(_ e: XCUIElementSnapshot) {
            let id = e.identifier
            if id.hasPrefix("kb_") { r.append(K(label: String(id.dropFirst(3)), frame: e.frame)) }
            else if kb.exists, e.elementType == .key || e.elementType == .button, e.frame.width > 4 { r.append(K(label: e.label, frame: e.frame)) }
            e.children.forEach(walk)
        }
        walk(snap)
        return r
    }

    func find(_ labels: String) -> K? {
        let ks = keys()
        for l in labels.split(separator: "|").map(String.init) {
            if let k = ks.first(where: { $0.label == l }) { return k }
        }
        return nil
    }

    func at(_ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }
    func rel(_ s: String) -> CGPoint {
        let v = s.split(separator: ",").compactMap { Double($0) }
        let f = kbFrame()
        return CGPoint(x: f.minX + f.width * v[0], y: f.minY + f.height * v[1])
    }

    func mark(_ name: String) {
        let d = out + "/markers"
        try? FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
        try? "\(Date().timeIntervalSince1970)".write(toFile: d + "/" + name + ".hold", atomically: true, encoding: .utf8)
        log("@@HOLD " + name)
    }
    func longPress(_ name: String, _ p: CGPoint) {
        mark(name)
        at(p).press(forDuration: hold)
        Thread.sleep(forTimeInterval: 0.8)
    }

    static func hex(_ s: String) -> String { s.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: "-") }

    func dump(_ name: String) {
        var s = "kbframe \(kbFrame())\n"
        for k in keys() { s += "\(k.label)\t\(Self.hex(k.label))\t\(k.frame)\n" }
        s += "\n==== tree\n" + app.debugDescription
        try? s.write(toFile: out + "/" + name + ".txt", atomically: true, encoding: .utf8)
        log("dump \(name): \(keys().count) keys")
    }

    func isSymbol(_ l: String) -> Bool {
        guard l.count == 1, let u = l.unicodeScalars.first else { return false }
        if CharacterSet.letters.contains(u) || CharacterSet.decimalDigits.contains(u) { return false }
        return !CharacterSet.whitespaces.contains(u)
    }

    func testPlan() throws {
        app = XCUIApplication(bundleIdentifier: env["BID"] ?? "test.geom.host")
        app.launch()
        _ = app.keyboards.firstMatch.waitForExistence(timeout: 12)
        Thread.sleep(forTimeInterval: 2)
        let plan = env["PLAN"] ?? "dump:start"
        log("plan: " + plan)
        for step in plan.split(separator: ";").map(String.init) {
            let p = step.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            switch p[0] {
            case "dump": dump(p[1])
            case "sleep": Thread.sleep(forTimeInterval: Double(p[1]) ?? 1)
            case "tap":
                if let k = find(p[1]) { at(CGPoint(x: k.frame.midX, y: k.frame.midY)).tap(); log("tap \(k.label)") }
                else { log("tap: 没找到 \(p[1])") }
                Thread.sleep(forTimeInterval: 0.8)
            case "tapxy": at(rel(p[1])).tap(); Thread.sleep(forTimeInterval: 0.8)
            case "lp":
                if let k = find(p[2]) { longPress(p[1], CGPoint(x: k.frame.midX, y: k.frame.midY)) }
                else { log("lp: 没找到 \(p[2])") }
            case "lpxy": longPress(p[1], rel(p[2]))
            case "lpall":
                let skip = Set((p.count > 2 ? p[2] : "").split(separator: ",").map(String.init))
                let page = keys()
                let labels = Set(page.map(\.label))
                for k in page where isSymbol(k.label) && !skip.contains(k.label) {
                    // 上一个长按上屏后系统可能换了页：标签集变了就跳过并记下
                    let now = Set(keys().map(\.label))
                    if now != labels { log("lpall \(p[1]): 页面变了，停在 \(k.label)"); break }
                    longPress(p[1] + "__" + Self.hex(k.label), CGPoint(x: k.frame.midX, y: k.frame.midY))
                }
            default: log("未知步骤 " + step)
            }
        }
    }
}
