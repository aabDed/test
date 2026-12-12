import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif   // Linux（tests-linux.yml）：CGFloat / CGRect 在 Foundation 里
#if canImport(UIKit)
import UIKit
#endif

/// 2026-12-12（用户）：长按弹出层（AltPopup）里「全 / 半」角标，对齐系统简体拼音键盘。
/// 念青五笔、念青拼音、念青仓颉三个仓库共用这一个文件，内容一致——改一处，三个仓库同步。
///
/// 规则：同一个弹出层里，某个符号的全角和半角形态都在时，全角那格右上角标「全」、半角那格标「半」；
/// 只有一种形态的符号不标。弹出层的大小、顺序、默认选中项都不动。
/// 范围：只 iPhone 竖屏（applies）；iPad、横屏、Duo 内屏不加。
///
/// 位置、字号、字重、透明度来自模拟器截图实测（公开截图仓库 aabDed/test，fullhalf-badge-1212 分支的 popup.py；
/// 测量记录见各仓库 docs/fullhalf/测量.md）。iOS 26 起一套（glass），iOS 18 及以下一套（classic），运行时按系统版本选。
/// 颜色跟随主题：用该格文字色（未选中 = 主题 keyText，选中 = accentText）乘以系统量出的透明度。
///
/// 纯判断（forms / style / frame）不依赖 UIKit：单元测试 tools/test/popupbadge（Linux 能跑）。
enum PopupBadge {
    enum Form: Equatable { case full, half }

    /// 全角 → 半角（同一个符号的两种宽度）。全角 ASCII 标点 U+FF01～U+FF5E 对应 U+0021～U+007E（不含字母、数字），
    /// 另加中文排版里当全角用的 。“ ” ‘ ’ 和 ￥。、《》【】—— … 这些和半角不是同一个符号，不算。
    static let fullToHalf: [String: String] = {
        var m: [String: String] = [:]
        for v in 0xFF01...0xFF5E {
            let h = v - 0xFEE0
            guard let fu = Unicode.Scalar(v), let hu = Unicode.Scalar(h) else { continue }
            let hc = Character(hu)
            if hc.isLetter || hc.isNumber { continue }
            m[String(fu)] = String(hu)
        }
        m["。"] = "."
        m["“"] = "\""; m["”"] = "\""
        m["‘"] = "'"; m["’"] = "'"
        m["￥"] = "¥"
        return m
    }()

    /// 每格的角标：nil = 不标
    static func forms(_ choices: [String]) -> [Form?] {
        let set = Set(choices)
        return choices.map { c in
            if let h = fullToHalf[c], set.contains(h) { return .full }
            if fullToHalf.contains(where: { $0.value == c && set.contains($0.key) }) { return .half }
            return nil
        }
    }

    static func text(_ f: Form) -> String { f == .full ? "全" : "半" }

    /// 只 iPhone 竖屏（同 NativeGeometry.applies：屏宽 300～500，Duo 内屏等宽屏不走）
    static func applies(isPad: Bool, screenWidth w: CGFloat, screenHeight h: CGFloat) -> Bool {
        !isPad && w < h && w >= 300 && w <= 500
    }

    /// 角标样式。right / top：角标文字墨迹（字形实际笔画）右边、上边距离格子右边、上边的点数；
    /// size：字号（pt，系统字体）；weight：UIFont.Weight 的数值；alpha：相对该格文字色的透明度。
    struct Style: Equatable {
        var right: CGFloat
        var top: CGFloat
        var size: CGFloat
        var weight: CGFloat
        var alpha: CGFloat
        var selectedAlpha: CGFloat
    }

    /// iOS 26 起（glass）/ iOS 18 及以下（classic），浅色 / 深色
    static func style(osMajor: Int, dark: Bool) -> Style {
        if osMajor >= 26 {
            return dark ? glassDark : glassLight
        }
        return dark ? classicDark : classicLight
    }
    static let classicLight = Style(right: 3, top: 3, size: 9, weight: 0, alpha: 0.55, selectedAlpha: 0.8)
    static let classicDark = Style(right: 3, top: 3, size: 9, weight: 0, alpha: 0.55, selectedAlpha: 0.8)
    static let glassLight = Style(right: 3, top: 3, size: 9, weight: 0, alpha: 0.55, selectedAlpha: 0.8)
    static let glassDark = Style(right: 3, top: 3, size: 9, weight: 0, alpha: 0.55, selectedAlpha: 0.8)

    /// 汉字墨迹在系统字体行框里的位置（相对字号）：墨迹上沿离行框顶 inkTop×size，墨迹右沿离字宽右边 inkRight×size。
    /// 苹方「全」「半」实测（UILabel sizeToFit 的行框）。
    static let inkTop: CGFloat = 0.14
    static let inkRight: CGFloat = 0.04

    /// 角标标签（sizeToFit 后大小 = labelSize）在格子 cell 里的 frame：按墨迹对齐 right / top
    static func frame(cell: CGRect, labelSize: CGSize, style s: Style) -> CGRect {
        let x = cell.maxX - s.right + inkRight * s.size - labelSize.width
        let y = cell.minY + s.top - inkTop * s.size
        return CGRect(x: x, y: y, width: labelSize.width, height: labelSize.height)
    }
}

#if canImport(UIKit)
extension PopupBadge {
    /// 系统主版本（运行时）
    static var osMajor: Int { ProcessInfo.processInfo.operatingSystemVersion.majorVersion }

    /// 当前是否该加角标（iPhone 竖屏）
    static var enabledHere: Bool {
        let b = UIScreen.main.bounds
        return applies(isPad: UIDevice.current.userInterfaceIdiom == .pad, screenWidth: b.width, screenHeight: b.height)
    }

    /// 给弹出层每格建角标标签（不该加的格子 = nil）；调用方 addSubview（加在格子标签之后，盖在上面）
    static func makeLabels(for choices: [String]) -> [UILabel?] {
        guard enabledHere else { return choices.map { _ in nil } }
        return forms(choices).map { f in
            guard let f else { return nil }
            let l = UILabel()
            l.text = text(f)
            l.isUserInteractionEnabled = false
            l.isAccessibilityElement = false
            return l
        }
    }

    /// 主题是不是深色：按主题按键文字色的亮度（浅字 = 深色主题），自定义主题也适用
    static func isDark(keyText: UIColor) -> Bool {
        var white: CGFloat = 0, a: CGFloat = 1
        keyText.getWhite(&white, alpha: &a)
        return white > 0.5
    }

    /// 排角标：cell = 这一格在弹出层里的 frame；textColor = 这一格现在的文字色（选中时是 accentText）；
    /// dark = isDark(keyText: 主题 keyText)
    static func update(_ badge: UILabel?, cell: CGRect, textColor: UIColor, selected: Bool, dark: Bool) {
        guard let b = badge else { return }
        var white: CGFloat = 0, a: CGFloat = 1
        textColor.getWhite(&white, alpha: &a)
        let s = style(osMajor: osMajor, dark: dark)
        b.font = .systemFont(ofSize: s.size, weight: UIFont.Weight(rawValue: s.weight))
        b.textColor = textColor.withAlphaComponent(a * (selected ? s.selectedAlpha : s.alpha))
        b.sizeToFit()
        b.frame = frame(cell: cell, labelSize: b.bounds.size, style: s)
    }
}
#endif
