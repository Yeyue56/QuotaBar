import Foundation

/**
 * 模块：GPT 菜单栏文案
 * 职责：用一个 GPT 项显示当前供应商最紧的已用比例，没有比例时显示余额。
 * 边界：不读取登录，不访问网络。
 */
public enum GPTMenuLabel {
    public static func labels(for display: GPTDisplay) -> [StatusItemLabel] {
        switch display {
        case .ready(let snapshot):
            return [item(snapshot)]
        case .signedOut, .loginExpired, .unavailable:
            return [placeholder]
        }
    }

    public static func menuCode(for snapshot: GPTSnapshot) -> String {
        primary(snapshot)?.code ?? "GPT"
    }

    public static func menuValue(for snapshot: GPTSnapshot) -> String {
        guard snapshot.notice == nil, let window = primary(snapshot) else { return "—" }
        if let used = window.usedPercent {
            return PercentText.format(used)
        }
        return window.remainingText ?? "—"
    }

    private static func item(_ snapshot: GPTSnapshot) -> StatusItemLabel {
        let value = menuValue(for: snapshot)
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
