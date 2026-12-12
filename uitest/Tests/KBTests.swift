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
        let l = app.staticTexts.matching(identifier: "kbframe").firstMatch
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
        // 第三方键盘：元素 frame 是扩展视图里的坐标（没加键盘在屏幕上的位置），按测试键盘里品红定位块平移
        let off: CGPoint = kb.exists ? .zero : thirdPartyOffset(snap)
        func walk(_ e: XCUIElementSnapshot) {
            let id = e.identifier
            if id.hasPrefix("kb_") { r.append(K(label: String(id.dropFirst(3)), frame: e.frame.offsetBy(dx: off.x, dy: off.y))) }
            else if kb.exists, e.elementType == .key || e.elementType == .button, e.frame.width > 4 { r.append(K(label: e.label, frame: e.frame)) }
            e.children.forEach(walk)
        }
        walk(snap)
        return r
    }

    var cachedOff: CGPoint?
    func thirdPartyOffset(_ snap: XCUIElementSnapshot) -> CGPoint {
        if let o = cachedOff { return o }
        var local: CGRect?
        func w(_ e: XCUIElementSnapshot) { if e.identifier == "kb_@mark" { local = e.frame }; e.children.forEach(w) }
        w(snap)
        guard let lf = local, let cg = XCUIScreen.main.screenshot().image.cgImage else { log("定位块：找不到"); return .zero }
        let W = cg.width, H = cg.height
        var px = [UInt8](repeating: 0, count: W * H * 4)
        let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
        let scale = CGFloat(W) / app.windows.firstMatch.frame.width
        var minX = W, minY = H
        for y in 0..<H { for x in 0..<W {
            let i = (y * W + x) * 4
            if px[i] > 235 && px[i + 1] < 25 && px[i + 2] > 235 { minX = min(minX, x); minY = min(minY, y) }
        } }
        guard minX < W else { log("定位块：截图里没有品红"); return .zero }
        let o = CGPoint(x: CGFloat(minX) / scale - lf.minX, y: CGFloat(minY) / scale - lf.minY)
        log("定位块：本地 \(lf.origin) 屏幕 \(CGFloat(minX) / scale),\(CGFloat(minY) / scale) 平移 \(o)")
        cachedOff = o
        return o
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
    /// 按住期间截屏：外面 simctl io screenshot 会被按住的事件挡住（要等松手才返回），所以在测试里截——
    /// 主线程 runloop 上的定时器（XCUITest 等事件完成时会转 runloop）和后台线程各截一张；外面另录整段视频兜底。
    lazy var shotAt = Double(env["SHOT_AT"] ?? "") ?? 2.0
    func longPress(_ name: String, _ p: CGPoint) {
        mark(name)
        let t0 = Date()
        let path = out + "/" + name
        let timer = Timer(timeInterval: shotAt, repeats: false) { [weak self] _ in
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try? png.write(to: URL(fileURLWithPath: path + ".png"))
            self?.log("shot \(name) timer \(String(format: "%.2f", Date().timeIntervalSince(t0)))")
        }
        RunLoop.main.add(timer, forMode: .common)
        if env["BG_SHOT"] == "1" {
            DispatchQueue.global().asyncAfter(deadline: .now() + shotAt + 0.5) { [weak self] in
                let png = XCUIScreen.main.screenshot().pngRepresentation
                try? png.write(to: URL(fileURLWithPath: path + "_bg.png"))
                self?.log("shot \(name) bg \(String(format: "%.2f", Date().timeIntervalSince(t0)))")
            }
        }
        at(p).press(forDuration: hold)
        log("released \(name) \(String(format: "%.2f", Date().timeIntervalSince(t0)))")
        timer.invalidate()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// 长按后横向拖 dx 点（选中弹出层里别的格子）再按住，按住期间截屏
    func longPressDrag(_ name: String, _ p: CGPoint, _ dx: CGFloat) {
        mark(name)
        let t0 = Date()
        let path = out + "/" + name
        let timer = Timer(timeInterval: shotAt + 1.2, repeats: false) { [weak self] _ in
            let png = XCUIScreen.main.screenshot().pngRepresentation
            try? png.write(to: URL(fileURLWithPath: path + ".png"))
            self?.log("shot \(name) timer \(String(format: "%.2f", Date().timeIntervalSince(t0)))")
        }
        RunLoop.main.add(timer, forMode: .common)
        at(p).press(forDuration: 1.0, thenDragTo: at(CGPoint(x: p.x + dx, y: p.y - 4)), withVelocity: .slow, thenHoldForDuration: hold)
        log("released \(name) \(String(format: "%.2f", Date().timeIntervalSince(t0)))")
        timer.invalidate()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// 导航：「>」分隔的几步，每步「|」分隔的候选标签
    func nav(_ s: String) {
        for step in s.split(separator: ">").map(String.init) {
            if let k = find(step) { at(CGPoint(x: k.frame.midX, y: k.frame.midY)).tap(); Thread.sleep(forTimeInterval: 0.8) }
            else { log("nav: 没找到 \(step)") }
        }
    }
    func present(_ k: K) -> Bool {
        keys().contains { $0.label == k.label && abs($0.frame.midX - k.frame.midX) < 3 && abs($0.frame.midY - k.frame.midY) < 3 }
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
            case "lpdrag":
                // lpdrag:名字:标签|候选,dx
                let q = p[2], i = q.lastIndex(of: ",") ?? q.endIndex
                let lab = String(q[..<i]), dx = i < q.endIndex ? Double(q[q.index(after: i)...]) ?? 0 : 0
                if let k = find(lab) { longPressDrag(p[1], CGPoint(x: k.frame.midX, y: k.frame.midY), CGFloat(dx)) }
                else { log("lpdrag: 没找到 \(lab)") }
            case "lpall":
                // lpall:名字:回到这一页的导航（从字母页起，见 nav）。长按上屏后系统可能跳回字母页，每个键按之前检查、不在就重新导航
                let back = p.count > 2 ? p[2] : ""
                let page = keys()
                for k in page where isSymbol(k.label) {
                    if !present(k) { log("lpall \(p[1]): \(k.label) 不在，重新导航"); nav(back) }
                    if !present(k) { log("lpall \(p[1]): \(k.label) 还是不在，跳过"); continue }
                    longPress(p[1] + "__" + Self.hex(k.label), CGPoint(x: k.frame.midX, y: k.frame.midY))
                }
                if !back.isEmpty, let first = page.first(where: { isSymbol($0.label) }), !present(first) { nav(back) }
            case "nav": nav(p[1])
            default: log("未知步骤 " + step)
            }
        }
    }
}
