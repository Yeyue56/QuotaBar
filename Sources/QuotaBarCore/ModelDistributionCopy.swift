import Foundation

/**
 * 模块：模型分布展示数据构建
 * 职责：将 Cursor 与 Antigravity 的本期/今日模型列表统一转换成带 Token 构成明细的展示行，供控制台与悬浮窗复用。
 * 边界：纯值格式化，不持有状态，不访问网络或 UI。
 */
public enum ModelDistributionScope: String, CaseIterable, Equatable, Sendable {
    case period
    case today
}

public struct ModelDistributionRow: Equatable, Sendable {
    public var name: String
    public var fraction: Double
    public var percentText: String
    public var amountText: String
    public var showsBar: Bool
    public var breakdown: TokenBreakdown?

    public init(
        name: String,
        fraction: Double,
        percentText: String,
        amountText: String,
        showsBar: Bool = true,
        breakdown: TokenBreakdown? = nil
    ) {
        self.name = name
        self.fraction = fraction
        self.percentText = percentText
        self.amountText = amountText
        self.showsBar = showsBar
        self.breakdown = breakdown
    }

    /// 本地化的 Token 构成与缓存命中说明；无细分数据时返回 nil。
    public var breakdownDetailText: String? {
        guard let breakdown, !breakdown.isEmpty else { return nil }
        let parts = TokenBreakdownFormatter.summaryParts(breakdown)
        let base = L10n.format(.tokenBreakdownFormat, parts.input, parts.output, parts.cacheRead)
        if let hit = parts.hitRatePercent {
            return "\(base) · \(L10n.format(.cacheHitRate, hit))"
        }
        return base
    }
}

public enum ModelDistributionCopy {
    public static func cursorRows(pool: ModelPool, scope: ModelDistributionScope) -> [ModelDistributionRow] {
        let source = scope == .period ? pool.models : pool.todayModels
        let explicitTotal = scope == .period ? pool.periodTokens : pool.todayTokens
        let computed = source.filter { $0.tokens > 0 }.reduce(0) { $0 + $1.tokens }
        let total = explicitTotal ?? computed
        guard total > 0 else { return [] }
        return source
            .filter { $0.tokens > 0 }
            .sorted { lhs, rhs in
                if lhs.tokens == rhs.tokens { return lhs.name < rhs.name }
                return lhs.tokens > rhs.tokens
            }
            .map { model in
                let fraction = min(1, max(0, Double(model.tokens) / Double(total)))
                let percent = Double(model.tokens) / Double(total) * 100
                return ModelDistributionRow(
                    name: model.name,
                    fraction: fraction,
                    percentText: PercentText.format(percent),
                    amountText: TokenQuantity.format(model.tokens),
                    showsBar: true,
                    breakdown: model.breakdown
                )
            }
    }

    public static func antigravityRows(pool: AntigravityPool, scope: ModelDistributionScope) -> [ModelDistributionRow] {
        let models = scope == .period ? pool.models : pool.todayModels
        let shared: Double? = scope == .period ? pool.usedPercent : nil
        return AntigravityPanelCopy.modelRows(models: models, sharedUsedPercent: shared).map { row in
            ModelDistributionRow(
                name: row.name,
                fraction: row.fraction,
                percentText: row.percentText,
                amountText: row.amountText,
                showsBar: row.showsBar,
                breakdown: row.breakdown
            )
        }
    }
}
