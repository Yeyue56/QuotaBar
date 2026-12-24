import Foundation

/**
 * 模块：GPT 菜单栏文案
 * 职责：用一个 GPT 项显示当前供应商最紧窗口的主额度百分比，没有比例时显示余额。
 * 边界：不读取登录，不访问网络。
 */
public enum GPTMenuLabel {
    public static func labels(for display: GPTDisplay, mode: PercentDisplayMode = .used) -> [StatusItemLabel] {
        switch display {
        case .ready(let snapshot):
            return [item(snapshot, mode: mode)]
        case .signedOut, .loginExpired, .unavailable:
            return [placeholder]
        }
    }

    public static func menuCode(for snapshot: GPTSnapshot) -> String {
        primary(snapshot)?.code ?? "GPT"
    }

    public static func menuValue(for snapshot: GPTSnapshot, mode: PercentDisplayMode = .used) -> String {
        guard snapshot.notice == nil, let window = primary(snapshot) else { return "—" }
        if let used = window.usedPercent {
            return QuotaPercent.format(usedPercent: used, mode: mode)
        }
        return window.remainingText ?? "—"
    }

    public static func windowLabel(
        _ window: GPTWindow,
        providerName: String,
        mode: PercentDisplayMode = .used
    ) -> StatusItemLabel {
        let value = windowValue(window, mode: mode)
        return StatusItemLabel(
            abbreviation: window.code,
            percentText: value,
            accessibilityText: "\(providerName) \(window.code) \(value)"
        )
    }

    public static var placeholderLabel: StatusItemLabel {
        placeholder
    }

    private static func windowValue(_ window: GPTWindow, mode: PercentDisplayMode) -> String {
        if let used = window.usedPercent {
            return QuotaPercent.format(usedPercent: used, mode: mode)
        }
        return window.remainingText ?? "—"
    }

    private static func item(_ snapshot: GPTSnapshot, mode: PercentDisplayMode) -> StatusItemLabel {
        let value = menuValue(for: snapshot, mode: mode)
        let name = snapshot.providerName
        return StatusItemLabel(
            abbreviation: menuCode(for: snapshot),
            percentText: value,
            accessibilityText: "\(name) \(value)"
        )
    }

    private static func primary(_ snapshot: GPTSnapshot) -> GPTWindow? {
        let measured = snapshot.windows.filter { $0.usedPercent != nil }
        if let tightest = measured.max(by: { ($0.usedPercent ?? 0) < ($1.usedPercent ?? 0) }) {
            return tightest
        }
        return snapshot.windows.first
    }

    private static var placeholder: StatusItemLabel {
        StatusItemLabel(
            abbreviation: "GPT",
            percentText: "—",
            accessibilityText: L10n.text(.gptNoData)
        )
    }
}
