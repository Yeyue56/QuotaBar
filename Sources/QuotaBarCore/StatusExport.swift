import Foundation

/**
 * 模块：状态 JSON 导出与脱敏诊断报告
 * 职责：把三端当前状态序列化为可供脚本消费的无凭据 JSON，并生成可直接粘贴到 Issue 的 Markdown 诊断摘要。
 * 边界：只输出百分比、Tokens 计数、ISO 时间戳、状态枚举与供应商显示名；绝不输出凭据、密钥、路径、URL 或响应正文。
 */
public struct StatusExportPayload: Equatable, Sendable, Codable {
    public struct CursorPoolSummary: Equatable, Sendable, Codable {
        public var usedPercent: Double?
        public var periodTokens: Int?
        public var todayTokens: Int?
    }

    public struct GrokSummary: Equatable, Sendable, Codable {
        public var allowance: String
        public var usedPercent: Double?
        public var resetAt: Date?
    }

    public struct CursorSummary: Equatable, Sendable, Codable {
        public var status: String
        public var fetchedAt: Date? = nil
        public var stale: Bool? = nil
        public var periodEnd: Date? = nil
        public var cursorModels: CursorPoolSummary? = nil
        public var otherModels: CursorPoolSummary? = nil
        public var grokBot: GrokSummary? = nil
    }

    public struct AntigravityPoolSummary: Equatable, Sendable, Codable {
        public var usedPercent: Double?
        public var fiveHourRemainingPercent: Double?
        public var fiveHourResetAt: Date?
        public var weeklyRemainingPercent: Double?
        public var weeklyResetAt: Date?
        public var periodTokens: Int?
        public var todayTokens: Int?
    }

    public struct AntigravitySummary: Equatable, Sendable, Codable {
        public var status: String
        public var fetchedAt: Date? = nil
        public var stale: Bool? = nil
        public var loginSource: String? = nil
        public var gemini: AntigravityPoolSummary? = nil
        public var other: AntigravityPoolSummary? = nil
    }

    public struct GPTWindowSummary: Equatable, Sendable, Codable {
        public var code: String
        public var usedPercent: Double?
        public var resetAt: Date?
    }

    public struct GPTSummary: Equatable, Sendable, Codable {
        public var status: String
        public var loginKind: String? = nil
        public var fetchedAt: Date? = nil
        public var stale: Bool? = nil
        public var providerName: String? = nil
        public var notice: String? = nil
        public var windows: [GPTWindowSummary] = []
    }

    public var version: Int
    public var generatedAt: Date
    public var activeVendor: String
    public var mode: String
    public var cursor: CursorSummary
    public var antigravity: AntigravitySummary
    public var gpt: GPTSummary
}

public enum StatusExporter {
    public static func makePayload(
        vendor: VendorID, mode: PercentDisplayMode, cursor: UsageDisplay,
        antigravity: AntigravityDisplay, gpt: GPTDisplay, now: Date = Date()
    ) -> StatusExportPayload {
        StatusExportPayload(
            version: 1, generatedAt: now, activeVendor: vendor.rawValue, mode: mode.rawValue,
            cursor: cursorSummary(cursor), antigravity: antigravitySummary(antigravity), gpt: gptSummary(gpt)
        )
    }

    public static func encodeJSON(_ payload: StatusExportPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    private static func cursorSummary(_ display: UsageDisplay) -> StatusExportPayload.CursorSummary {
        switch display {
        case .ready(let s):
            return .init(
                status: "ready", fetchedAt: s.fetchedAt, stale: s.cursorStale || s.grokStale, periodEnd: s.periodEnd,
                cursorModels: .init(usedPercent: finite(s.cursorModels.percent), periodTokens: s.cursorModels.periodTokens, todayTokens: s.cursorModels.todayTokens),
                otherModels: .init(usedPercent: finite(s.otherModels.percent), periodTokens: s.otherModels.periodTokens, todayTokens: s.otherModels.todayTokens),
                grokBot: .init(allowance: s.grokBot.allowance.rawValue, usedPercent: finite(s.grokBot.percent), resetAt: s.grokBot.resetAt)
            )
        case .signedOut: return .init(status: "signedOut")
        case .loginExpired: return .init(status: "loginExpired")
        case .encryptedLogin: return .init(status: "encryptedLogin")
        case .unavailable: return .init(status: "unavailable")
        }
    }

    private static func antigravitySummary(_ display: AntigravityDisplay) -> StatusExportPayload.AntigravitySummary {
        switch display {
        case .ready(let s):
            return .init(
                status: "ready", fetchedAt: s.fetchedAt, stale: s.stale, loginSource: s.loginSource.rawValue,
                gemini: antigravityPool(s.boards.gemini), other: antigravityPool(s.boards.other)
            )
        case .signedOut: return .init(status: "signedOut")
        case .loginExpired: return .init(status: "loginExpired")
        case .encryptedLogin: return .init(status: "encryptedLogin")
        case .unavailable: return .init(status: "unavailable")
        }
    }

    private static func antigravityPool(_ p: AntigravityPool) -> StatusExportPayload.AntigravityPoolSummary {
        .init(
            usedPercent: finite(p.usedPercent), fiveHourRemainingPercent: remainingPercent(p.fiveHour?.remainingFraction),
            fiveHourResetAt: p.fiveHour?.resetAt, weeklyRemainingPercent: remainingPercent(p.weekly?.remainingFraction),
            weeklyResetAt: p.weekly?.resetAt, periodTokens: p.periodTokens, todayTokens: p.todayTokens
        )
    }

    private static func gptSummary(_ display: GPTDisplay) -> StatusExportPayload.GPTSummary {
        switch display {
        case .ready(let s):
            return .init(
                status: "ready", fetchedAt: s.fetchedAt, stale: s.stale, providerName: singleLine(s.providerName),
                notice: s.notice?.rawValue,
                windows: s.windows.map { .init(code: $0.code, usedPercent: finite($0.usedPercent), resetAt: $0.resetAt) }
            )
        case .signedOut: return .init(status: "signedOut")
        case .loginExpired(let kind): return .init(status: "loginExpired", loginKind: kind == .official ? "official" : "provider")
        case .unavailable: return .init(status: "unavailable")
        }
    }

    private static func finite(_ v: Double?) -> Double? { v.flatMap { $0.isFinite ? $0 : nil } }

    private static func remainingPercent(_ f: Double?) -> Double? {
        guard let f, f.isFinite, (0...1).contains(f) else { return nil }
        return f * 100.0
    }

    fileprivate static func singleLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum DiagnosticReportBuilder {
    public static func build(
        appVersion: AppVersion?, macOSVersion: String, activeVendor: VendorID, mode: PercentDisplayMode,
        cursor: UsageDisplay, antigravity: AntigravityDisplay, gpt: GPTDisplay, now: Date = Date()
    ) -> String {
        let p = StatusExporter.makePayload(vendor: activeVendor, mode: mode, cursor: cursor, antigravity: antigravity, gpt: gpt, now: now)
        var lines = [
            "### QuotaBar Diagnostics",
            "- App: \(appVersion?.detailText ?? "QuotaBar (dev)")",
            "- macOS: \(StatusExporter.singleLine(macOSVersion))",
            "- Generated: \(now.formatted(.iso8601))",
            "- Active vendor: \(p.activeVendor) (mode: \(p.mode))",
        ]
        if p.cursor.status == "ready" {
            let cm = QuotaPercent.format(usedPercent: p.cursor.cursorModels?.usedPercent, mode: mode)
            let om = QuotaPercent.format(usedPercent: p.cursor.otherModels?.usedPercent, mode: mode)
            let gb = p.cursor.grokBot.map { $0.allowance == "notIncluded" ? "notIncluded" : QuotaPercent.format(usedPercent: $0.usedPercent, mode: mode) } ?? "—"
            lines.append("- Cursor: ready (stale: \(p.cursor.stale ?? false))")
            lines.append("  - CM: \(cm), OM: \(om), periodEnd: \(countdown(now, p.cursor.periodEnd))")
            lines.append("  - GB: \(gb) (allowance: \(p.cursor.grokBot?.allowance ?? "unknown"), reset: \(countdown(now, p.cursor.grokBot?.resetAt)))")
        } else {
            lines.append("- Cursor: \(p.cursor.status)")
        }
        if p.antigravity.status == "ready" {
            lines.append("- Antigravity: ready (stale: \(p.antigravity.stale ?? false), source: \(p.antigravity.loginSource ?? "unknown"))")
            if let gm = p.antigravity.gemini { lines.append("  - GM: \(agPoolLine(gm, mode: mode, now: now))") }
            if let cgm = p.antigravity.other { lines.append("  - CGM: \(agPoolLine(cgm, mode: mode, now: now))") }
        } else {
            lines.append("- Antigravity: \(p.antigravity.status)")
        }
        if p.gpt.status == "ready" {
            let notice = p.gpt.notice.map { ", notice: \($0)" } ?? ""
            lines.append("- GPT: ready (stale: \(p.gpt.stale ?? false), provider: \(p.gpt.providerName ?? "—")\(notice))")
            if !p.gpt.windows.isEmpty {
                let win = p.gpt.windows.map { "\($0.code) \(QuotaPercent.format(usedPercent: $0.usedPercent, mode: mode)) (reset: \(countdown(now, $0.resetAt)))" }
                lines.append("  - Windows: \(win.joined(separator: ", "))")
            }
        } else {
            let kind = p.gpt.loginKind.map { " (\($0))" } ?? ""
            lines.append("- GPT: \(p.gpt.status)\(kind)")
        }
        return lines.joined(separator: "\n")
    }

    private static func agPoolLine(_ pool: StatusExportPayload.AntigravityPoolSummary, mode: PercentDisplayMode, now: Date) -> String {
        let pct = QuotaPercent.format(usedPercent: pool.usedPercent, mode: mode)
        let wkPct = pool.weeklyRemainingPercent.map(PercentText.format) ?? "—"
        return "5H \(pct) (reset: \(countdown(now, pool.fiveHourResetAt))), WK rem \(wkPct) (reset: \(countdown(now, pool.weeklyResetAt)))"
    }

    private static func countdown(_ now: Date, _ resetAt: Date?) -> String {
        guard let resetAt else { return "—" }
        return CompactCountdown.text(now: now, resetAt: resetAt) ?? "expired"
    }
}
