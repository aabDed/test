import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif   // Linux（tests-linux.yml）：CGFloat / CGRect 在 Foundation 里

/// 2026-12-12（用户）：iPhone 竖屏字母区几何对齐系统原生键盘（英文 / 拼音 / 五笔原生键位相同）。
/// 念青五笔、念青拼音、念青仓颉三个仓库共用这一个文件，内容一致——改一处，三个仓库同步。
///
/// 范围：只 iPhone 竖屏字母页（前三行字母键含 ⇧ / ⌫、底行的高度 / y / 边距 / 键间距；底行键个数和宽度按我们自己的单位宽度）、
/// 键的圆角和底下的细阴影。横屏、iPad、Duo 内屏、123 / 符号页的排法不走这里。字号、字体、键色、候选栏不管。
///
/// 数值来自模拟器截图实测（tools/shots/shot_native.py + native_measure.py，数值表 docs/native-geom/），两套：
///  · 经典（iOS 18 及以下）：键位 = 屏宽 / 10，键宽 = 键位 − 6，左右边距 3，⇧ / ⌫ 宽 = 键宽 × 4/3，
///    键高 42，行距 54（键缝 12），圆角 5，键底 1pt 阴影；
///  · 玻璃（iOS 26 起）：键位 = (屏宽 − 7) / 10，键宽 = 键位 − 6，左右边距 6.5，⇧ / ⌫ 宽见 shiftWidth，
///    键高见 keyHeight，行距 54，圆角 8.5（连续曲线），无阴影。
/// 竖向都从按键区（我们 216 的那一块）顶上量：第一行顶 = 8（玻璃 iOS 27 起、有底部横条的机型 = 15，
///   最后一行原生会伸到我们按键区下沿以下 4pt——系统给第三方键盘的底部条更高、根视图以外会被裁掉，只能把底行截到区内）。
/// 按键区高度不等于 54 × 行数（设置里的「键盘高度」倍数）时，竖向数值按比例缩放，横向不变。
///
/// 纯计算、不依赖 UIKit：单元测试 tools/test/nativegeom（Linux 能跑）。
enum NativeGeometry {
    enum Era: Equatable {
        case classic        // iOS 18 及以下
        case glass          // iOS 26 起（iOS 19～25 不存在）
    }
    static func era(osMajor: Int) -> Era { osMajor >= 26 ? .glass : .classic }

    /// 一个宽度档 × 系统的数值（单位 pt）。横向都按屏幕宽度（= 键盘宽度）算。
    struct Metrics: Equatable {
        let width: CGFloat
        let pitch: CGFloat        // 一个键位（键宽 + 键缝）
        let gap: CGFloat          // 横向键缝
        let side: CGFloat         // 第一行第一个键的左边 = 最后一个键右边到屏幕右边
        let keyW: CGFloat         // 字母键宽
        let shiftW: CGFloat       // ⇧ / ⌫ 宽（我们第三行左边的「符」和 ⇧ 同位置同宽）
        let keyH: CGFloat         // 键高
        let rowPitch: CGFloat     // 行距（上一行顶到下一行顶）
        let top: CGFloat          // 第一行顶到按键区顶
        let radius: CGFloat       // 圆角
        let continuousCorners: Bool
        let shadow: Bool          // 键底 1pt 细阴影
        /// 按键区内最后一行底边到区底的距离（负数 = 原生伸出区外，我们截在区内）
        var bottomInset: CGFloat { 0 }   // 只作说明；实际由 frames 按 top / rowPitch / keyH 推出
    }

    /// 屏幕高宽比 > 2 = 全面屏（有底部横条、系统在键盘下面另画地球 / 话筒条）
    static func hasHomeIndicator(screenWidth w: CGFloat, screenHeight h: CGFloat) -> Bool {
        min(w, h) > 0 && max(w, h) / min(w, h) > 2
    }

    /// 是否走原生几何：iPhone（非 iPad 习惯用法）、竖屏、屏宽不超过 500（Duo 内屏等宽屏不走）
    static func applies(isPad: Bool, screenWidth w: CGFloat, screenHeight h: CGFloat) -> Bool {
        !isPad && w < h && w >= 300 && w <= 500
    }

    // MARK: 实测表（宽度档 → 键高 / ⇧ 宽）。公式算不准的档在这里写实测值；表外宽度用公式。
    /// 玻璃：键高。实测 375(SE) 42、402 43……（见 docs/native-geom/table.md）
    static var glassKeyHeight: [Int: CGFloat] = [:]
    static var glassShiftWidth: [Int: CGFloat] = [:]
    static var classicKeyHeight: [Int: CGFloat] = [:]
    static var classicShiftWidth: [Int: CGFloat] = [:]

    static func metrics(width W: CGFloat, era: Era, homeIndicator: Bool, osMajor: Int) -> Metrics {
        let key = Int(W.rounded())
        switch era {
        case .classic:
            let pitch = W / 10, gap: CGFloat = 6
            let keyW = pitch - gap
            let shiftW = classicShiftWidth[key] ?? (keyW * 4 / 3)
            let keyH = classicKeyHeight[key] ?? 42
            return Metrics(width: W, pitch: pitch, gap: gap, side: gap / 2, keyW: keyW, shiftW: shiftW, keyH: keyH,
                           rowPitch: 54, top: 8, radius: 5, continuousCorners: false, shadow: true)
        case .glass:
            let gap: CGFloat = 6, side: CGFloat = 6.5
            let pitch = (W - 2 * side + gap) / 10
            let keyW = pitch - gap
            let shiftW = glassShiftWidth[key] ?? (keyW + 12)
            let keyH = glassKeyHeight[key] ?? (homeIndicator ? 43 : 42)
            let top: CGFloat = (homeIndicator && osMajor >= 27) ? 15 : 8
            return Metrics(width: W, pitch: pitch, gap: gap, side: side, keyW: keyW, shiftW: shiftW, keyH: keyH,
                           rowPitch: 54, top: top, radius: 8.5, continuousCorners: true, shadow: false)
        }
    }

    /// 一行的类型
    enum RowKind: Equatable {
        case letters        // 全是字母键（宽 1）：按键位排，不足 10 个居中（第二行 A～L 退半格）
        case shiftRow       // 首 ⇧（或「符」）、尾 ⌫、中间字母：⇧ 贴左边距、⌫ 贴右边距（宽都是 shiftW），字母居中
        case bottom         // 底行：按我们自己的单位宽度排（单位 = 字母键宽，宽键吃掉中间的缝），左右边距、键缝按原生，多的平分
    }

    /// 按键区（宽 W、高 H）里每个键的位置。rows[i] = 第 i 行每个键的单位宽度；kinds[i] = 第 i 行类型（最后一行通常是 .bottom）。
    /// 返回和 rows 同形状的 frame；某行排不下（不该发生）时返回 nil，由调用方按旧办法排。
    static func frames(width W: CGFloat, height H: CGFloat, rows: [[CGFloat]], kinds: [RowKind], metrics m: Metrics) -> [[CGRect]]? {
        guard rows.count == kinds.count, !rows.isEmpty, W > 0, H > 0 else { return nil }
        let n = CGFloat(rows.count)
        // 竖向：按键区是 54 × 行数时 = 原生；否则（键盘高度倍数）按比例缩放
        let s = H / (m.rowPitch * n)
        let rowPitch = m.rowPitch * s, keyH = m.keyH * s, top = m.top * s
        var out: [[CGRect]] = []
        for (ri, row) in rows.enumerated() {
            let y = top + CGFloat(ri) * rowPitch
            let h = max(1, min(keyH, H - y))           // iOS 27 全面屏：底行截在区内
            var fs: [CGRect] = []
            switch kinds[ri] {
            case .letters:
                let cnt = CGFloat(row.count)
                let x0 = (W - (cnt * m.pitch - m.gap)) / 2
                for i in row.indices { fs.append(CGRect(x: x0 + CGFloat(i) * m.pitch, y: y, width: m.keyW, height: h)) }
            case .shiftRow:
                guard row.count >= 3 else { return nil }
                let mid = CGFloat(row.count - 2)
                let midW = mid * m.pitch - m.gap
                let x0 = (W - midW) / 2
                guard x0 >= m.side + m.shiftW + m.gap - 0.01 else { return nil }
                fs.append(CGRect(x: m.side, y: y, width: m.shiftW, height: h))
                for i in 0..<(row.count - 2) { fs.append(CGRect(x: x0 + CGFloat(i) * m.pitch, y: y, width: m.keyW, height: h)) }
                fs.append(CGRect(x: W - m.side - m.shiftW, y: y, width: m.shiftW, height: h))
            case .bottom:
                let units = row.reduce(0, +)
                let rowW = units * m.keyW + (units - 1) * m.gap
                let avail = W - 2 * m.side
                let stretch = (avail - rowW) / CGFloat(max(1, row.count))
                var x = m.side
                for u in row {
                    let w = u * m.keyW + (u - 1) * m.gap + stretch
                    guard w > 4 else { return nil }
                    fs.append(CGRect(x: x, y: y, width: w, height: h))
                    x += w + m.gap
                }
            }
            out.append(fs)
        }
        return out
    }
}
