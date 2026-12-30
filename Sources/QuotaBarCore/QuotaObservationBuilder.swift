import Foundation

/**
 * 模块：配额观测点构建器
 * 职责：把三端快照统一抽取为规范的池标识、用量观测点、失效厂商集合与本地趋势数据，供预警引擎与燃尽追踪复用。
 * 边界：纯数据转换，不持有运行态，不发起网络或通知调用。
 */
public enum QuotaPoolID {
    public static let cursorModels = "cursor.cm"
    public static let otherModels = "cursor.om"
    public static let grokBot = "cursor.gb"
    public static let geminiModels = "antigravity.gm"
    public static let claudeGPTModels = "antigravity.cgm"

    public static func gptWindow(_ key: String) -> String {
        "gpt.\(key)"
    }
}

public enum QuotaObservationBuilder {
    public static func build(
        cursor: UsageDisplay,
        antigravity: AntigravityDisplay,
        gpt: GPTDisplay,
        now: Date = Date()
    ) -> (observations: [QuotaPoolObservation], expiredVendors: Set<VendorID>) {
        var observations: [QuotaPoolObservation] = []
        var expired: Set<VendorID> = []

        switch cursor {
        case .ready(let snapshot):
            observations.append(QuotaPoolObservation(
                poolKey: QuotaPoolID.cursorModels,
                displayName: "Cursor CM",
                usedPercent: snapshot.cursorModels.percent,
                isExhausted: QuotaDepletion.isExhausted(usedPercent: snapshot.cursorModels.percent),
                resetAt: snapshot.periodEnd
            ))
            observations.append(QuotaPoolObservation(
                poolKey: QuotaPoolID.otherModels,
                displayName: "Cursor OM",
                usedPercent: snapshot.otherModels.percent,
                isExhausted: QuotaDepletion.isExhausted(usedPercent: snapshot.otherModels.percent),
                resetAt: snapshot.periodEnd
            ))
            if snapshot.grokBot.allowance != .notIncluded {
                observations.append(QuotaPoolObservation(
                    poolKey: QuotaPoolID.grokBot,
                    displayName: "Grok Bot",
                    usedPercent: snapshot.grokBot.percent,
                    isExhausted: QuotaDepletion.isExhausted(usedPercent: snapshot.grokBot.percent),
                    resetAt: snapshot.grokBot.resetAt
                ))
            }
        case .loginExpired:
            expired.insert(.cursor)
        case .signedOut, .encryptedLogin, .unavailable:
            break
        }

        switch antigravity {
        case .ready(let snapshot):
            observations.append(antigravityObservation(
                poolKey: QuotaPoolID.geminiModels,
                displayName: "Antigravity GM",
                pool: snapshot.boards.gemini,
                now: now
            ))
            observations.append(antigravityObservation(
                poolKey: QuotaPoolID.claudeGPTModels,
                displayName: "Antigravity CGM",
                pool: snapshot.boards.other,
                now: now
            ))
        case .loginExpired:
            expired.insert(.antigravity)
        case .signedOut, .encryptedLogin, .unavailable:
            break
        }

        switch gpt {
        case .ready(let snapshot) where snapshot.notice == nil:
            let keys = GPTWindowKey.keys(for: snapshot.windows)
            for (index, window) in snapshot.windows.enumerated() {
                let depletedReset = QuotaDepletion.gptResetAt(windowAt: index, in: snapshot.windows, now: now)
                observations.append(QuotaPoolObservation(
                    poolKey: QuotaPoolID.gptWindow(keys[index]),
                    displayName: "\(L10n.providerName(snapshot.providerName)) \(window.code)",
                    usedPercent: window.usedPercent,
                    isExhausted: QuotaDepletion.isExhausted(usedPercent: window.usedPercent) || depletedReset != nil,
                    resetAt: depletedReset ?? window.resetAt
                ))
            }
        case .loginExpired:
            expired.insert(.gpt)
        case .ready, .signedOut, .unavailable:
            break
        }

        return (observations, expired)
    }

    private static func antigravityObservation(
        poolKey: String,
        displayName: String,
        pool: AntigravityPool,
        now: Date
    ) -> QuotaPoolObservation {
        let depletedReset = QuotaDepletion.antigravityResetAt(pool: pool, now: now)
        let exhausted = depletedReset != nil
            || QuotaDepletion.isExhausted(usedPercent: pool.usedPercent)
            || QuotaDepletion.isExhausted(remainingFraction: pool.weekly?.remainingFraction)
        return QuotaPoolObservation(
            poolKey: poolKey,
            displayName: displayName,
            usedPercent: pool.usedPercent,
            isExhausted: exhausted,
            resetAt: depletedReset ?? pool.fiveHour?.resetAt ?? pool.weekly?.resetAt
        )
    }
}
