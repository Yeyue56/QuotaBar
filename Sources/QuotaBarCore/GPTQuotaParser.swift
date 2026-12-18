import Foundation

/**
 * 模块：GPT 用量解析
 * 职责：把官方窗口或第三方余额响应收成可展示的余量和用量。
 * 边界：不保留响应原文。认不出字段时返回 nil，由调用方给出提示。
 */
public enum GPTQuotaParser {
    public static func official(
        data: Data,
        now: Date,
        providerID: String,
        providerName: String
    ) -> GPTSnapshot? {
        guard let root = jsonObject(data) else { return nil }
        var windows = rateWindows(root["rate_limit"] as? [String: Any])
        if let extras = root["additional_rate_limits"] as? [[String: Any]] {
            for extra in extras {
                windows.append(contentsOf: rateWindows(extra))
            }
        }
        guard !windows.isEmpty else { return nil }
        return GPTSnapshot(
            providerID: providerID,
            providerName: providerName,
            windows: windows,
            creditsText: credits(root["credits"]),
            notice: nil,
            fetchedAt: now,
            stale: false
        )
    }

    public static func thirdParty(
        data: Data,
        now: Date,
        providerID: String,
        providerName: String
    ) -> GPTSnapshot? {
        guard let root = jsonObject(data) else { return nil }
        let dataObject = root["data"] as? [String: Any] ?? root
        var windows = limitWindows(dataObject["limits"])
        let currency = dataObject["currency"] as? String
        if let amount = nestedNumber(dataObject["available"], key: "amount") ?? number(dataObject["available"]) {
            windows.append(balanceWindow(amount: amount, unit: currency, used: nestedNumber(dataObject["today"], key: "cost")))
        } else if windows.isEmpty, let remaining = number(root["remaining"] ?? dataObject["remaining"] ?? dataObject["balance"]) {
            let total = number(root["total"] ?? dataObject["total"] ?? dataObject["quota"])
            let used = number(root["used"] ?? dataObject["used"] ?? dataObject["used_quota"])
            windows.append(measuredWindow(title: "余量", code: "BAL", used: used, total: total, remaining: remaining, unit: currency))
        }
        guard !windows.isEmpty else { return nil }
        return GPTSnapshot(
            providerID: providerID,
            providerName: providerName,
            windows: windows,
            creditsText: nil,
            notice: nil,
            fetchedAt: now,
            stale: false
        )
    }

    private static func rateWindows(_ object: [String: Any]?) -> [GPTWindow] {
        guard let object else { return [] }
        return ["primary_window", "secondary_window"].compactMap { key in
            window(object[key] as? [String: Any])
        }
    }

    private static func window(_ object: [String: Any]?) -> GPTWindow? {
        guard let object, let used = number(object["used_percent"]) else { return nil }
        let seconds = number(object["limit_window_seconds"]).map { Int($0) }
        let title = windowTitle(seconds: seconds)
        let resetAt = number(object["reset_at"]).map { Date(timeIntervalSince1970: $0) }
        let remaining = max(0, min(100, 100 - used))
        return GPTWindow(
            code: windowCode(title: title),
            title: title,
            usedPercent: used,
            remainingText: GPTAmount.format(remaining) + "%",
            usedText: GPTAmount.format(used) + "%",
            resetAt: resetAt
        )
    }

    private static func limitWindows(_ any: Any?) -> [GPTWindow] {
        guard let object = any as? [String: Any] else { return [] }
        return object.keys.sorted().compactMap { key in
            guard let window = object[key] as? [String: Any] else { return nil }
            let limit = number(window["limit"])
            let used = number(window["used"])
            let remaining = number(window["remaining"])
            guard limit != nil || used != nil || remaining != nil else { return nil }
            return measuredWindow(title: key, code: "LM", used: used, total: limit, remaining: remaining, unit: nil)
        }
    }

    private static func balanceWindow(amount: Double, unit: String?, used: Double?) -> GPTWindow {
        GPTWindow(
            code: "BAL",
            title: "余额",
            usedPercent: nil,
            remainingText: amountText(amount, unit: unit),
            usedText: used.map { amountText($0, unit: unit) },
            resetAt: nil
        )
    }

    private static func measuredWindow(
        title: String,
        code: String,
        used: Double?,
        total: Double?,
        remaining: Double?,
        unit: String?
    ) -> GPTWindow {
        let percent: Double?
        if let used, let total, total > 0 {
            percent = used / total * 100
        } else if let remaining, let total, total > 0 {
            percent = (total - remaining) / total * 100
        } else {
            percent = nil
        }
        return GPTWindow(
            code: code,
            title: title,
            usedPercent: percent,
            remainingText: remaining.map { amountText($0, unit: unit) },
            usedText: used.map { amountText($0, unit: unit) },
            resetAt: nil
        )
    }

    private static func amountText(_ value: Double, unit: String?) -> String {
        let number = GPTAmount.balance(value)
        guard let unit, !unit.isEmpty else { return number }
        return number + " " + unit
    }

    private static func credits(_ any: Any?) -> String? {
        guard let object = any as? [String: Any] else { return nil }
        if let text = object["balance"] as? String, !text.isEmpty { return text }
        return number(object["balance"]).map { GPTAmount.format($0) }
    }

    static func windowTitle(seconds: Int?) -> String {
        guard let seconds else { return "窗口" }
        switch seconds {
        case 17_000...19_000: return "5 小时"
        case 80_000...90_000: return "每天"
        case 600_000...610_000: return "每周"
        default:
            let hours = seconds / 3600
            if hours >= 24, hours % 24 == 0 { return "\(hours / 24) 天" }
            if hours > 0 { return "\(hours) 小时" }
            return "窗口"
        }
    }

    static func windowCode(title: String) -> String {
        switch title {
        case "5 小时": return "5H"
        case "每周": return "WK"
        case "每天": return "DAY"
        default: return "GPT"
        }
    }

    private static func jsonObject(_ data: Data) -> [String: Any]? {
        try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func nestedNumber(_ any: Any?, key: String) -> Double? {
        guard let object = any as? [String: Any] else { return nil }
        return number(object[key])
    }

    private static func number(_ any: Any?) -> Double? {
        if any is Bool { return nil }
        if let number = any as? NSNumber { return number.doubleValue }
        if let text = any as? String { return Double(text) }
        return nil
    }
}
