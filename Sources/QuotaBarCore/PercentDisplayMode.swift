import Foundation

/**
 * 模块：主额度百分比展示模式
 * 职责：定义「已用百分比」与「剩余百分比」模式、持久化读写，以及主额度百分比换算与说明文案。
 * 边界：只处理主额度百分比，不改变模型用量分布或今日 Tokens 占比等消费结构比例，不访问网络或 UI。
 */
public enum PercentDisplayMode: String, CaseIterable, Codable, Sendable {
    case used
    case remaining
}

/// UserDefaults 读写是线程安全的。这里只保存展示偏好，不保存凭据。
public struct PercentDisplayStore: @unchecked Sendable {
    public static let key = "quotabar.percentMode"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 没有记录或值非法时保持已用百分比，与历史默认行为一致。
    public func load() -> PercentDisplayMode {
        guard let raw = defaults.string(forKey: Self.key), let mode = PercentDisplayMode(rawValue: raw) else {
            return .used
        }
        return mode
    }

    public func save(_ mode: PercentDisplayMode) {
        defaults.set(mode.rawValue, forKey: Self.key)
    }
}

public enum QuotaPercent {
    /// 按展示模式把已用百分比换算为待展示的百分比数值。剩余模式限制在 0...100，避免超额时出现负剩余。
    public static func displayValue(usedPercent: Double?, mode: PercentDisplayMode) -> Double? {
        guard let usedPercent, usedPercent.isFinite else { return nil }
        switch mode {
        case .used:
            return usedPercent
        case .remaining:
            return min(100, max(0, 100 - usedPercent))
        }
    }

    /// 按展示模式换算主额度进度条填充比例（0...1）。
    public static func fraction(usedPercent: Double?, mode: PercentDisplayMode) -> Double? {
        guard let value = displayValue(usedPercent: usedPercent, mode: mode) else { return nil }
        return min(1, max(0, value / 100.0))
    }

    public static func format(usedPercent: Double?, mode: PercentDisplayMode) -> String {
        displayValue(usedPercent: usedPercent, mode: mode).map(PercentText.format) ?? "—"
    }

    public static func periodCaption(mode: PercentDisplayMode) -> String {
        mode == .used ? L10n.text(.periodUsed) : L10n.text(.periodRemaining)
    }

    public static func quotaCaption(mode: PercentDisplayMode) -> String {
        mode == .used ? L10n.text(.usedQuota) : L10n.text(.remainingQuota)
    }

    public static func fiveHourCaption(mode: PercentDisplayMode) -> String {
        mode == .used ? L10n.text(.fiveHourUsed) : L10n.text(.fiveHourRemaining)
    }
}
