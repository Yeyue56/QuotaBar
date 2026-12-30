import Foundation

/**
 * 模块：界面文案
 * 职责：按当前语言取出固定句子，或把数字填进句子。
 * 边界：不决定当前语言，不访问网络。
 */
public enum L10nKey: CaseIterable, Sendable {
    case refreshLogin, refreshHelp, hoverHint, recheckLogin, recheck, openConsole, languageHelp
    case signedOut, loginExpired, waitingKeychain, temporarilyUnavailable, stale, updated
    case desktopApp, ide, justUpdated, minutesAgo, updatedAt, staleWithTime, joined
    case cursorSignedOutTitle, cursorSignedOutMessage, cursorExpiredTitle, cursorExpiredMessage
    case keychainTitle, cursorKeychainMessage, usageUnavailableTitle, usageUnavailableMessage
    case periodTokens, todayTokens, planCycle, periodUsed, periodRemaining, periodTokensShort
    case todayShare, todayMissing, todayAmount, modelDistribution, modelCount, noModelUsage, usedQuota, remainingQuota
    case fiveHourUsed, fiveHourRemaining, weeklyTokens, fiveHours, weekly, weeklyModelUsage, noWeeklyUsage
    case antigravitySignedOutTitle, antigravitySignedOutMessage, antigravityExpiredTitle, antigravityExpiredMessage
    case antigravityKeychainMessage, antigravityUnavailableTitle, antigravityUnavailableMessage
    case planExpired, afterExpiry, afterReset, resetUnknown, zeroDuration, hoursMinutes, daysHours, notStarted
    case remainingDash, remainingValue, remainingPair, noGrokAllowance
    case gptSignedOutTitle, gptSignedOutMessage, gptRejectedTitle, gptOfficialExpired, gptProviderRejected
    case gptUnavailable, gptCannotShowTitle, gptQueryDisabled, gptCustomScript, gptUnrecognized
    case currentProvider, provider, credits, status, usedValue, balance, daily, window, gptNoData, noData, vendorPicker
    case percentModeLabel, percentModeUsed, percentModeRemaining, percentModeHelp
    case menuBarShownHelp, menuBarHiddenHelp, menuBarToggleLabel, allHiddenTitle, allHiddenMessage
    case menuBarScopeLabel, scopeSingleVendor, scopeAllVendors
    case menuBarStyleLabel, styleMonochrome, styleTinted, styleMicroBar
    case refreshIntervalLabel, intervalSeconds, intervalMinutes
    case launchAtLogin, quitApp, settingsTitle, settingsHelp, autoFollowIDE, autoFollowIDEHelp
    case scopePeriod, scopeToday, noTodayModelUsage, tokenBreakdownFormat, cacheHitRate
    case paceAhead, paceOnTrack, paceComfortable, paceTimeElapsed, paceTimeRemaining, paceTooltipUsed, paceTooltipRemaining
    case burnRateETA, burnRateSafe, lastHourDelta
    case sevenDayTrend, noTrendData
    case alertsSection, thresholdAlertLabel, thresholdOff, autoRecoveryAlert
    case watchRecoveryHelp, watchingRecoveryHelp
    case notifyThresholdTitle, notifyThresholdBody, notifyExhaustedTitle, notifyExhaustedBody
    case notifyRecoveredTitle, notifyRecoveredBody, notifyLoginExpiredTitle, notifyLoginExpiredBody
    case statusExportLabel, statusExportHelp, copyDiagnostics, diagnosticsCopied, powerSavingHint
}

public enum L10n {
    public static func text(_ key: L10nKey) -> String {
        table(AppLanguageContext.current, key)
    }

    public static func format(_ key: L10nKey, _ args: CVarArg...) -> String {
        String(format: text(key), locale: AppLanguageContext.current.locale, arguments: args)
    }

    /// 名称为空，或仍是旧的简体占位，都按当前语言显示。
    public static func providerName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "当前供应商" {
            return text(.currentProvider)
        }
        return trimmed
    }

    public static func windowTitle(code: String, fallback: String) -> String {
        switch code {
        case "5H": return text(.fiveHours)
        case "WK": return text(.weekly)
        case "DAY": return text(.daily)
        case "BAL": return text(.balance)
        case "GPT": return text(.window)
        default: return fallback
        }
    }

    private static func table(_ language: AppLanguage, _ key: L10nKey) -> String {
        switch language {
        case .zhHans: return L10nZhHans.text(key)
        case .zhHant: return L10nZhHant.text(key)
        case .english: return L10nEn.text(key)
        case .japanese: return L10nJa.text(key)
        }
    }
}
