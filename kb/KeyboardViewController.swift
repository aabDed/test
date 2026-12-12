// 测试键盘壳：字母页几何（NativeGeometry.swift）+ 长按弹出层（AltPopup，绘制同正式键盘）+「全 / 半」角标（PopupBadge.swift，
// 两个文件与正式键盘同一份）。用来和系统键盘截图对照。没有输入引擎：点按直接上屏键上的字，长按弹出和正式键盘相同的选项。
// 页面（同正式键盘 iPhone 竖屏）：字母页 中 / 英（长按选项 = 正式键盘 longPressChoices）、数字页（123）、符号页（符，中 / 英两套标点，
// 长按 = 同一标点的中英两种写法）、#+= 页（无长按）。结构同正式键盘：根视图高 = 候选栏 52 + 按键区（required 约束）。
import UIKit

struct Theme {
    var key: UIColor, special: UIColor, keyText: UIColor, shadow: UIColor, accent: UIColor, accentText: UIColor
    private static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor { UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }
    // 正式键盘 Theme.classic / classicDark 的对应字段
    static let classic = Theme(key: .white, special: rgb(172, 177, 187), keyText: .black, shadow: rgb(137, 139, 143), accent: rgb(0, 122, 255), accentText: .white)
    static let classicDark = Theme(key: rgb(107, 107, 107), special: rgb(70, 70, 70), keyText: .white, shadow: rgb(20, 20, 20), accent: rgb(10, 132, 255), accentText: .white)
}

struct Key {
    enum Kind { case char, page(Int), lang, back, space, ret, shift }
    var kind: Kind
    var label: String
    var width: CGFloat = 1
    var alts: [String] = []
    var altDefault = 0
}

final class KeyboardViewController: UIInputViewController {
    private let bar = UIView()
    private let keys = KeysView()
    private var hc: NSLayoutConstraint?
    /// UI 测试定位用：品红小方块（4pt，候选栏左下角）。XCUITest 拿到的扩展里元素 frame 没加键盘在屏幕上的位置，
    /// 测试截屏找这块品红，和它的元素 frame 相减得到平移量
    private let mark = UIView()

    private var keysH: CGFloat {
        let sc = UIScreen.main.bounds
        let m = NativeGeometry.metrics(screenWidth: sc.width, screenHeight: sc.height, osMajor: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        return m.areaHeight(rows: 4)
    }
    override func viewDidLoad() {
        super.viewDidLoad()
        let c = view.heightAnchor.constraint(equalToConstant: 52 + keysH)
        c.priority = .required; c.isActive = true; hc = c
        view.addSubview(bar); view.addSubview(keys)
        mark.backgroundColor = UIColor(red: 1, green: 0, blue: 1, alpha: 1)
        mark.isAccessibilityElement = true; mark.accessibilityIdentifier = "kb_@mark"; mark.accessibilityLabel = "@mark"
        view.addSubview(mark)
        keys.onText = { [weak self] s in self?.textDocumentProxy.insertText(s) }
        keys.onBack = { [weak self] in self?.textDocumentProxy.deleteBackward() }
        keys.rebuild()
    }
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let k = keysH
        bar.frame = CGRect(x: 0, y: h - k - 52, width: w, height: 52)
        keys.frame = CGRect(x: 0, y: h - k, width: w, height: k)
        mark.frame = CGRect(x: 2, y: h - k - 8, width: 4, height: 4)
        let dark = traitCollection.userInterfaceStyle == .dark
        view.backgroundColor = dark ? UIColor(red: 32/255, green: 32/255, blue: 32/255, alpha: 1) : UIColor(red: 224/255, green: 225/255, blue: 232/255, alpha: 1)
        if keys.dark != dark { keys.dark = dark; keys.rebuild() }
    }
}

final class KeysView: UIView {
    var dark = false
    var onText: ((String) -> Void)?
    var onBack: (() -> Void)?
    private var page = 0          // 0 字母  3 数字  4 符号  1 #+=
    private var chinese = true
    private var rows: [[Key]] = []
    private var caps: [[UILabel]] = []
    private var popup: AltPopup?
    private var lpTimer: Timer?
    private var downKey: (Int, Int)?
    var theme: Theme { dark ? .classicDark : .classic }

    // 正式键盘 KeyboardViewController.punctPairs / punctPairsBack
    static let punctPairs: [String: String] = [
        "，": ",", "。": ".", "？": "?", "！": "!", "：": ":", "；": ";", "（": "(", "）": ")",
        "“": "\"", "”": "\"", "‘": "'", "’": "'", "、": "\\", "～": "~", "—": "_", "－": "-",
        "／": "/", "＠": "@", "…": "...", "《": "<", "》": ">", "【": "[", "】": "]", "·": "`",
    ]
    static let punctPairsBack: [String: String] = [
        ",": "，", ".": "。", "?": "？", "!": "！", ":": "：", ";": "；", "(": "（", ")": "）",
        "\"": "“", "'": "‘", "\\": "、", "~": "～", "_": "—", "-": "－", "/": "／", "@": "＠",
        "<": "《", ">": "》", "[": "【", "]": "】", "`": "·",
    ]
    // 正式键盘 longPressChoices
    static func longPressChoices(letter: String, alt: String?, upper: Bool) -> [String] {
        let digits: [String: String] = ["q": "1", "w": "2", "e": "3", "r": "4", "t": "5", "y": "6", "u": "7", "i": "8", "o": "9", "p": "0"]
        let extra: [String: [String]] = [
            "！": ["!"], "@": [], "#": [], "￥": ["$", "¥"], "%": [], "&": [], "*": [], "（": ["("], "）": [")"],
            "-": ["——", "_"], "：": [":"], "；": [";"], "“": ["‘", "\""], "”": ["’"], "、": ["《", "/", "\\"],
            "？": ["》", "！", "?", "…"],
            "!": ["！"], "$": ["¥", "￥"], "(": ["（"], ")": ["）"], ":": ["："], ";": ["；"],
            "\"": ["“", "”"], "'": ["‘", "’"], "/": ["、", "\\"], "?": ["？", "!"],
        ]
        var out: [String] = []
        func add(_ s: String?) { if let s, !s.isEmpty, !out.contains(s) { out.append(s) } }
        add(alt); add(digits[letter])
        let dsX = letter == "x"
        if upper { add(letter.uppercased()); if dsX { add("\u{1D54F}") }; add(letter) }
        else { add(letter); add(letter.uppercased()); if dsX { add("\u{1D54F}") } }
        if let a = alt { extra[a]?.forEach { add($0) } }
        return out
    }

    func rebuild() {
        let zh = chinese
        func ch(_ s: String, _ w: CGFloat = 1) -> Key { Key(kind: .char, label: s, width: w) }
        switch page {
        case 3:
            // 正式键盘 iPhone 数字页：长按全是半角（+ ±、- _、* ×、/ ÷、% ‰ @、. , : ; ? !）
            func sk(_ s: String, _ a: [String]) -> Key { var k = ch(s, 2); k.alts = [s] + a; return k }
            rows = [[sk("+", ["±"]), ch("1", 2), ch("2", 2), ch("3", 2), Key(kind: .back, label: "⌫", width: 2)],
                    [sk("-", ["_"]), ch("4", 2), ch("5", 2), ch("6", 2), sk("%", ["‰", "@"])],
                    [sk("*", ["×"]), ch("7", 2), ch("8", 2), ch("9", 2), Key(kind: .page(4), label: "符", width: 2)],
                    [sk("/", ["÷"]), Key(kind: .space, label: "空格", width: 2), ch("0", 2), sk(".", [",", ":", ";", "?", "!"]), Key(kind: .ret, label: "换行", width: 2)],
                    [Key(kind: .page(0), label: "返回", width: 2)]]
        case 4:
            // 正式键盘「符」页：标点键长按 = 同一标点的中文 / 英文两种写法（默认选中键上的那个）
            func sp(_ s: String, _ w: CGFloat = 1) -> Key {
                var k = ch(s, w)
                if let o = Self.punctPairs[s] ?? Self.punctPairsBack[s], o != s {
                    let zf = Self.punctPairs[s] != nil ? s : o, ef = Self.punctPairs[s] != nil ? o : s
                    k.alts = [zf, ef]; k.altDefault = k.alts.firstIndex(of: s) ?? 0
                }
                return k
            }
            let r2 = zh ? "- / ： ； （ ） — @ “ ”" : "- / : ; ( ) _ @ \" '"
            let r3 = (zh ? "… ～ 、 ？ ！ ， 。" : "… ~ \\ ? ! , .").split(separator: " ").map(String.init)
            let midW = (10 - 2.8) / CGFloat(r3.count)
            rows = ["1234567890".map { ch(String($0)) },
                    r2.split(separator: " ").map { sp(String($0)) },
                    [Key(kind: .page(1), label: "#+=", width: 1.4)] + r3.map { sp($0, midW) } + [Key(kind: .back, label: "⌫", width: 1.4)],
                    [Key(kind: .page(3), label: "123", width: 1.2), Key(kind: .lang, label: zh ? "中" : "英", width: 1.2),
                     Key(kind: .space, label: "空格", width: 10 - 2.4 - 2), Key(kind: .ret, label: "换行", width: 2)]]
        case 1, 2:
            // 正式键盘 #+= 页：没有长按选项
            let r1 = zh ? "【 】 ｛ ｝ # % ^ * + =" : "[ ] { } # % ^ * + ="
            let r2 = zh ? "_ — \\ | ～ 《 》 ￥ & ·" : "_ \\ | ~ < > € £ ¥ •"
            let r3 = (zh ? "… ， 、 ？ ！ ‘" : ". , ? ! '").split(separator: " ").map(String.init)
            let midW = (10 - 2.8) / CGFloat(r3.count)
            rows = [r1.split(separator: " ").map { ch(String($0)) }, r2.split(separator: " ").map { ch(String($0)) },
                    [Key(kind: .page(3), label: "123", width: 1.4)] + r3.map { ch($0, midW) } + [Key(kind: .back, label: "⌫", width: 1.4)],
                    [Key(kind: .page(0), label: "返回", width: 1.3), Key(kind: .page(4), label: "符", width: 1.2),
                     Key(kind: .space, label: "空格", width: 10 - 2.5 - 2), Key(kind: .ret, label: "换行", width: 2)]]
        default:
            func L(_ s: String, _ a: String) -> [Key] {
                let al = a.split(separator: " ").map(String.init)
                return s.split(separator: " ").enumerated().map { i, c in
                    var k = Key(kind: .char, label: zh ? c.uppercased() : String(c))
                    k.alts = Self.longPressChoices(letter: String(c), alt: i < al.count ? al[i] : nil, upper: false)
                    return k
                }
            }
            let r3: [Key] = [Key(kind: .page(4), label: "符", width: 1.2)] + L("z x c v b n m", zh ? "- ： ； “ ” 、 ？" : "- : ; \" ' / ?")
                + [Key(kind: .back, label: "⌫", width: 1.4)]
            var bottom: [Key] = [Key(kind: .page(3), label: "123", width: 1.25), Key(kind: .lang, label: zh ? "中" : "英", width: 1.25)]
            if zh {
                var pk = Key(kind: .char, label: "，。")
                pk.alts = ["…", "：", "@", "/", "！", "？", "、", "，", "。"]; pk.altDefault = 8
                bottom += [Key(kind: .space, label: "空格", width: 5), pk, Key(kind: .ret, label: "换行", width: 1.5)]
            } else {
                var d = Key(kind: .char, label: ",.")
                d.alts = ["/", "@", ";", ":", "'", "\"", "!", "?", ",", "."]; d.altDefault = 9
                bottom += [Key(kind: .space, label: "空格", width: 4), Key(kind: .shift, label: "⇧", width: 1), d, Key(kind: .ret, label: "换行", width: 1.5)]
            }
            rows = [L("q w e r t y u i o p", "1 2 3 4 5 6 7 8 9 0"),
                    L("a s d f g h j k l", zh ? "！ @ # ￥ % & * （ ）" : "! @ # $ % & * ( )"), r3, bottom]
        }
        caps.joined().forEach { $0.removeFromSuperview() }
        caps = rows.map { $0.map { k in
            let l = UILabel()
            l.text = k.label; l.textAlignment = .center
            l.font = .systemFont(ofSize: k.label.count == 1 ? 22 : 16)
            l.isAccessibilityElement = true
            l.accessibilityIdentifier = "kb_" + k.label        // UI 测试按标签找键
            l.accessibilityLabel = k.label
            l.accessibilityTraits = .keyboardKey
            l.clipsToBounds = false
            addSubview(l); return l
        } }
        setNeedsLayout()
    }

    private func isSpecial(_ k: Key) -> Bool { if case .char = k.kind { return false }; if case .space = k.kind { return false }; return true }

    override func layoutSubviews() {
        super.layoutSubviews()
        let sc = window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let os = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let m = NativeGeometry.metrics(screenWidth: sc.width, screenHeight: sc.height, osMajor: os)
        let px = window?.windowScene?.screen.scale ?? traitCollection.displayScale
        var frames: [[CGRect]]? = nil
        if page == 0 {
            frames = NativeGeometry.frames(width: bounds.width, height: bounds.height, rows: rows.map { $0.map(\.width) },
                                           kinds: [.letters, .letters, .shiftRow, .bottom], metrics: m, scale: px)
        }
        if frames == nil {
            // 其它页：等分行高、按单位宽排（只为显示弹出层，几何不对照）
            let n = CGFloat(rows.count), top: CGFloat = 8, gap: CGFloat = 6
            let rh = (bounds.height - top - 4) / n
            frames = rows.enumerated().map { ri, row in
                let total = row.reduce(0) { $0 + $1.width }
                let unit = (bounds.width - 6) / max(10, total)
                var x = (bounds.width - unit * total) / 2
                return row.map { k in
                    defer { x += unit * k.width }
                    return CGRect(x: x + gap / 2, y: top + CGFloat(ri) * rh, width: unit * k.width - gap, height: rh - 10)
                }
            }
        }
        guard let fr = frames else { return }
        for (ri, row) in fr.enumerated() {
            for (ci, f) in row.enumerated() where ri < caps.count && ci < caps[ri].count {
                let v = caps[ri][ci], k = rows[ri][ci]
                v.frame = f
                v.textColor = theme.keyText
                v.backgroundColor = isSpecial(k) ? theme.special : theme.key
                v.layer.cornerRadius = m.radius
                v.layer.cornerCurve = m.continuousCorners ? .continuous : .circular
                v.layer.masksToBounds = false
                v.layer.shadowColor = theme.shadow.cgColor
                v.layer.shadowOffset = CGSize(width: 0, height: m.shadow ? 1 : 0)
                v.layer.shadowRadius = 0
                v.layer.shadowOpacity = m.shadow ? 1 : 0
            }
        }
    }

    private func keyAt(_ p: CGPoint) -> (Int, Int)? {
        var best: (Int, Int)? = nil, bd = CGFloat.greatestFiniteMagnitude
        for (ri, row) in caps.enumerated() { for (ci, v) in row.enumerated() {
            let f = v.frame
            let dx = max(f.minX - p.x, 0, p.x - f.maxX), dy = max(f.minY - p.y, 0, p.y - f.maxY)
            let d = dx * dx + dy * dy
            if d < bd { bd = d; best = (ri, ci) }
        } }
        return best
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let k = keyAt(t.location(in: self)) else { return }
        downKey = k
        lpTimer?.invalidate()
        guard rows[k.0][k.1].alts.count > 1 else { return }
        lpTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in self?.openPopup(k) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let t = touches.first { popup?.select(atX: t.location(in: self).x) }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lpTimer?.invalidate(); lpTimer = nil
        if let p = popup {
            let s = p.choices[p.selected]
            p.removeFromSuperview(); popup = nil
            onText?(s); return
        }
        guard let k = downKey else { return }
        downKey = nil
        let key = rows[k.0][k.1]
        switch key.kind {
        case .char: onText?(key.label == "，。" ? "，" : (key.label == ",." ? "," : key.label))
        case .page(let n): page = n; rebuild()
        case .lang: chinese.toggle(); rebuild()
        case .back: onBack?()
        case .space: onText?(" ")
        case .ret: onText?("\n")
        case .shift: break
        }
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lpTimer?.invalidate(); lpTimer = nil; popup?.removeFromSuperview(); popup = nil; downKey = nil
    }

    // 正式键盘 KeyboardView.openPopup
    private func openPopup(_ k: (Int, Int)) {
        popup?.removeFromSuperview()
        let key = rows[k.0][k.1], f = caps[k.0][k.1].frame
        let cw = key.alts.contains(where: { $0.count > 2 }) ? 54 : max(30, min(f.width, 44))
        let sel = max(0, min(key.alts.count - 1, key.altDefault))
        let p = AltPopup(choices: key.alts, cellW: cw, theme: theme, selected: sel, chinese: chinese)   // 正式键盘：符号页 symChinese，其余 chinese
        let w = p.preferredWidth, h = f.height + 8
        var x = f.midX - p.cellWidth(sel) / 2 - p.cellX(sel)
        x = min(max(x, 0), bounds.width - w)
        p.frame = CGRect(x: x, y: f.minY - h - 2, width: w, height: h)
        addSubview(p)
        popup = p
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { true }
}
