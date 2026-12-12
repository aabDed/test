// 正式键盘 Keyboard/KeyboardView.swift 的 AltPopup（原样复制，含「全 / 半」角标调用）
import UIKit

/// 长按字母 / 标点键弹出的一排选择（和系统键盘一样：滑到哪个，松手输入哪个）
final class AltPopup: UIView {
    private var cells: [UILabel] = []
    /// 2026-12-12「全 / 半」角标（PopupBadge.swift，三款共用）：nil = 这格不标
    private var badges: [UILabel?] = []
    private(set) var choices: [String] = []
    private(set) var selected = 0
    private var theme: Theme = .classic
    private let cellW: CGFloat
    /// 2026-12-10 @键短语：每格宽度（邮箱这种长选项按文字量宽，短的仍 cellW）；nil = 全部 cellW（原来的样子）
    private let widths: [CGFloat]

    /// 各格宽度：wide 以外 = cellW；wide 里的（邮箱等短语）= 16pt 字宽 + 16（54～220）；总宽超过 maxWidth 时整体等比缩
    /// （字随 adjustsFontSizeToFitWidth 缩）。wide 空 = 全部 cellW，和原来完全一样
    static func cellWidths(_ choices: [String], cellW: CGFloat, wide: Set<Int>, maxWidth: CGFloat) -> [CGFloat] {
        guard !wide.isEmpty else { return choices.map { _ in cellW } }
        let f = UIFont.systemFont(ofSize: 16)
        var w = choices.enumerated().map { i, c -> CGFloat in
            guard wide.contains(i) else { return cellW }
            let tw = (c as NSString).size(withAttributes: [.font: f]).width
            return min(220, max(54, ceil(tw) + 16))
        }
        let total = w.reduce(0, +) + 8
        if maxWidth > 40, total > maxWidth { let k = (maxWidth - 8) / (total - 8); w = w.map { floor($0 * k) } }
        return w
    }

    init(choices: [String], cellW: CGFloat, theme: Theme, selected sel: Int = 0, wide: Set<Int> = [], maxWidth: CGFloat = 0,
         chinese: Bool? = nil) {
        self.choices = choices
        self.cellW = cellW
        self.widths = AltPopup.cellWidths(choices, cellW: cellW, wide: wide, maxWidth: maxWidth)
        self.theme = theme
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        backgroundColor = theme.key.withAlphaComponent(1)      // 2026-12-07 整图皮肤：长按条不透明
        layer.cornerRadius = 8
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 3
        layer.shadowOffset = CGSize(width: 0, height: 1)
        layer.shadowColor = theme.shadow.cgColor
        for (i, c) in choices.enumerated() {
            let l = UILabel()
            l.text = c
            l.textAlignment = .center
            l.font = .systemFont(ofSize: wide.contains(i) ? 16 : (c.count > 1 ? 18 : 24))
            l.adjustsFontSizeToFitWidth = true
            l.minimumScaleFactor = 0.5
            l.layer.cornerRadius = 6
            l.clipsToBounds = true
            addSubview(l)
            cells.append(l)
        }
        badges = PopupBadge.makeLabels(for: choices, chinese: chinese)   // chinese：所在键盘的中 / 英状态（nil = 不标）
        badges.forEach { if let b = $0 { addSubview(b) } }
        select(sel)
    }
    required init?(coder: NSCoder) { fatalError() }

    var preferredWidth: CGFloat { widths.reduce(0, +) + 8 }
    /// 第 i 格左边（相对弹出条左沿，含 4pt 边距）
    func cellX(_ i: Int) -> CGFloat { 4 + widths.prefix(max(0, min(i, widths.count))).reduce(0, +) }
    func cellWidth(_ i: Int) -> CGFloat { i >= 0 && i < widths.count ? widths[i] : cellW }

    func select(_ i: Int) {
        selected = max(0, min(choices.count - 1, i))
        for (k, l) in cells.enumerated() {
            l.backgroundColor = k == selected ? theme.accent : .clear
            l.textColor = k == selected ? theme.accentText : theme.keyText
        }
        layoutBadges()
    }

    /// 手指在键盘区坐标 x 处：选中对应的格子
    func select(atX x: CGFloat) {
        let dx = x - frame.minX
        var i = 0
        while i < widths.count - 1 && dx >= cellX(i + 1) { i += 1 }
        select(dx < 4 ? 0 : i)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        for (k, l) in cells.enumerated() {
            l.frame = CGRect(x: cellX(k), y: 4, width: cellWidth(k), height: bounds.height - 8)
        }
        layoutBadges()
    }

    /// 2026-12-12 角标随格子位置、选中状态（文字色）更新
    private func layoutBadges() {
        for (k, b) in badges.enumerated() where b != nil && k < cells.count {
            PopupBadge.update(b, cell: cells[k].frame, keyText: theme.keyText, accentText: theme.accentText, selected: k == selected)
        }
    }
}
