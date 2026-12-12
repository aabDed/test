// 测试键盘壳：只有字母页的几何与绘制（NativeGeometry.swift 与正式键盘同一份），用来和系统键盘截图叠比。
// 结构同正式键盘：根视图高 = 候选栏 52 + 按键区 216（required 约束），按键区贴底。没有输入逻辑。
import UIKit

final class KeyboardViewController: UIInputViewController {
    private let bar = UIView()
    private let keys = KeysView()
    private var hc: NSLayoutConstraint?

    /// 按键区高度：同正式键盘（iPhone 竖屏 = 原生高度，只按屏幕尺寸和系统算）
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
    }
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let k = keysH
        bar.frame = CGRect(x: 0, y: h - k - 52, width: w, height: 52)
        keys.frame = CGRect(x: 0, y: h - k, width: w, height: k)
        let dark = traitCollection.userInterfaceStyle == .dark
        view.backgroundColor = dark ? UIColor(red: 32/255, green: 32/255, blue: 32/255, alpha: 1) : UIColor(red: 224/255, green: 225/255, blue: 232/255, alpha: 1)
        keys.dark = dark
    }
}

final class KeysView: UIView {
    var dark = false { didSet { if dark != oldValue { setNeedsLayout() } } }
    private var caps: [[UIView]] = []
    private var units: [[CGFloat]] = []
    private var kinds: [NativeGeometry.RowKind] = []

    override func layoutSubviews() {
        super.layoutSubviews()
        let sc = window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let home = NativeGeometry.hasHomeIndicator(screenWidth: sc.width, screenHeight: sc.height)
        // 正式键盘中文字母页：全面屏第三排左边「符」1.2、退格 1.4；带 Home 键的机型（有地球键）左边是 ⇧，底行 123 / 地球 / 中英 | 空格 | 符 ，。 回车
        let bottom: [CGFloat] = home ? [1.25, 1.25, 5, 1, 1.5] : [1.2, 1.1, 1.2, 3, 1, 1, 1.5]
        let want: [[CGFloat]] = [Array(repeating: 1, count: 10), Array(repeating: 1, count: 9), [1.2] + Array(repeating: 1, count: 7) + [1.4], bottom]
        if want != units {
            caps.joined().forEach { $0.removeFromSuperview() }
            units = want
            kinds = [.letters, .letters, .shiftRow, .bottom]
            caps = want.map { $0.map { _ in let v = UIView(); addSubview(v); return v } }
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        let m = NativeGeometry.metrics(screenWidth: sc.width, screenHeight: sc.height, osMajor: os)
        let px = window?.windowScene?.screen.scale ?? traitCollection.displayScale     // 按屏幕像素倍数取整（同正式键盘）
        guard let fr = NativeGeometry.frames(width: bounds.width, height: bounds.height, rows: units, kinds: kinds, metrics: m, scale: px) else { return }
        for (ri, row) in fr.enumerated() {
            for (ci, f) in row.enumerated() {
                let v = caps[ri][ci]
                v.frame = f
                let special = ri == 3 || (ri == 2 && (ci == 0 || ci == row.count - 1))
                v.backgroundColor = dark ? (special ? UIColor(white: 0.20, alpha: 1) : UIColor(white: 0.42, alpha: 1))
                                         : (special ? UIColor(red: 172/255, green: 177/255, blue: 187/255, alpha: 1) : .white)
                v.layer.cornerRadius = m.radius
                if #available(iOS 13.0, *) { v.layer.cornerCurve = m.continuousCorners ? .continuous : .circular }
                v.layer.shadowColor = (dark ? UIColor.black : UIColor(red: 137/255, green: 139/255, blue: 143/255, alpha: 1)).cgColor
                v.layer.shadowOffset = CGSize(width: 0, height: m.shadow ? 1 : 0)
                v.layer.shadowRadius = 0
                v.layer.shadowOpacity = m.shadow ? 1 : 0
            }
        }
    }
}
