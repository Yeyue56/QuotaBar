import Foundation

/**
 * 模块：GPT 用量快照
 * 职责：描述官方窗口或 CC Switch 当前供应商的余量，以及不能查询时的提示。
 * 边界：不保存访问令牌、API Key 或查询脚本。换供应商后整份快照替换，不沿用上一张卡的数字。
 */
public struct GPTWindow: Equatable, Sendable, Codable {
    public var code: String
    public var title: String
    public var usedPercent: Double?
    public var remainingText: String?
    public var usedText: String?
    public var resetAt: Date?

    public init(
        code: String,
        title: String,
        usedPercent: Double?,
        remainingText: String?,
        usedText: String?,
        resetAt: Date?
    ) {
        self.code = code
        self.title = title
        self.usedPercent = usedPercent
        self.remainingText = remainingText
        self.usedText = usedText
        self.resetAt = resetAt
    }
}

public enum GPTNotice: String, Equatable, Sendable, Codable {
    /// 第三方供应商没有打开用量查询。
    case usageQueryDisabled
    /// 打开了查询，但地址不是固定模板，应用不执行脚本。
    case customScript
    /// 接口有响应，但没有可展示的余量字段。
    case unrecognized
}

public struct GPTSnapshot: Equatable, Sendable, Codable {
    public var providerID: String
    public var providerName: String
    public var windows: [GPTWindow]
    public var creditsText: String?
    public var notice: GPTNotice?
    public var fetchedAt: Date
    public var stale: Bool

    public init(
        providerID: String,
        providerName: String,
        windows: [GPTWindow],
        creditsText: String?,
        notice: GPTNotice?,
        fetchedAt: Date,
        stale: Bool
    ) {
        self.providerID = providerID
        self.providerName = providerName
        self.windows = windows
        self.creditsText = creditsText
        self.notice = notice
        self.fetchedAt = fetchedAt
        self.stale = stale
    }
}

public enum GPTLoginKind: Equatable, Sendable {
    case official
    case provider
}

public enum GPTDisplay: Equatable, Sendable {
    case ready(GPTSnapshot)
    case signedOut
    case loginExpired(GPTLoginKind)
    case unavailable
}

public struct GPTFetchResult: Equatable, Sendable {
    public var providerID: String?
    public var display: GPTDisplay

    public init(providerID: String?, display: GPTDisplay) {
        self.providerID = providerID
        self.display = display
    }
}

public enum GPTDisplayUpdate {
    /// 同一供应商暂时查不到时保留上一份并标过期。供应商变了就不沿用旧数字。
    public static func applying(previous: GPTDisplay, result: GPTFetchResult) -> GPTDisplay {
        guard case .unavailable = result.display,
              case .ready(var snapshot) = previous,
              result.providerID == snapshot.providerID else {
            return result.display
        }
        snapshot.stale = true
        return .ready(snapshot)
    }
}

public enum GPTCopy {
    public static func message(for display: GPTDisplay) -> String? {
        switch display {
        case .signedOut:
            return L10n.text(.gptSignedOutMessage)
        case .loginExpired(.official):
            return L10n.text(.gptOfficialExpired)
        case .loginExpired(.provider):
            return L10n.text(.gptProviderRejected)
        case .unavailable:
            return L10n.text(.gptUnavailable)
        case .ready(let snapshot):
            return notice(snapshot.notice, name: snapshot.providerName)
        }
    }

    public static func notice(_ notice: GPTNotice?, name: String) -> String? {
        let provider = L10n.providerName(name)
        switch notice {
        case .usageQueryDisabled:
            return L10n.format(.gptQueryDisabled, provider)
        case .customScript:
            return L10n.format(.gptCustomScript, provider)
        case .unrecognized:
            return L10n.format(.gptUnrecognized, provider)
        case nil:
            return nil
        }
    }
}

public enum GPTAmount {
    public static func format(_ value: Double) -> String {
        guard value.isFinite else { return "—" }
        if abs(value) >= 100 {
            return text(value, minimumFractionDigits: 0, maximumFractionDigits: 0)
        }
        return text(value, minimumFractionDigits: 0, maximumFractionDigits: 1)
    }

    /// 第三方余额固定保留两位小数，不随金额大小省掉分位。
    public static func balance(_ value: Double) -> String {
        text(value, minimumFractionDigits: 2, maximumFractionDigits: 2)
    }

    private static func text(
        _ value: Double,
        minimumFractionDigits: Int,
        maximumFractionDigits: Int
    ) -> String {
        guard value.isFinite else { return "—" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.roundingMode = .halfUp
        formatter.minimumFractionDigits = minimumFractionDigits
        formatter.maximumFractionDigits = maximumFractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? "—"
    }
}
