import QuotaBarCore
import SwiftUI

/**
 * 模块：主额度色阶映射
 * 职责：根据主额度百分比展示模式选择已用色阶或剩余色阶与进度条渐变。
 * 边界：只复用 QuotaTheme 定义的色板，不改变消费结构占比的配色。
 */
enum QuotaPercentStyle {
    static func color(usedPercent: Double?, mode: PercentDisplayMode) -> Color {
        switch mode {
        case .used:
            return QuotaTheme.usedColor(percent: usedPercent)
        case .remaining:
            return QuotaTheme.remainingColor(fraction: QuotaPercent.fraction(usedPercent: usedPercent, mode: .remaining))
        }
    }

    static func gradient(usedPercent: Double?, mode: PercentDisplayMode) -> LinearGradient {
        switch mode {
        case .used:
            return QuotaTheme.usedGradient(percent: usedPercent)
        case .remaining:
            return QuotaTheme.remainingGradient(fraction: QuotaPercent.fraction(usedPercent: usedPercent, mode: .remaining))
        }
    }
}
