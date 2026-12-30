import Foundation

/**
 * 模块：配额消耗节奏评估
 * 职责：对比窗口已过时间比例与已用配额比例，计算节奏偏差、状态分级以及进度条期望刻度位置。
 * 边界：纯数值与时间计算，不访问网络、磁盘或界面，也不对未开始或已结束的窗口输出误导性刻度。
 */
public enum PaceStatus: String, Equatable, Sendable, Codable {
    case ahead
    case onTrack
    case comfortable
}

public struct QuotaPacingInfo: Equatable, Sendable {
    /// 窗口内已过去的时间比例，范围 0...1。
    public var timeElapsedFraction: Double
    /// 当前已用额度比例，范围 0...1。
    public var usedFraction: Double
    /// `(usedFraction - timeElapsedFraction) * 100`；正数表示消耗快于时间流逝。
    public var deltaPercent: Double
    public var status: PaceStatus

    public init(
        timeElapsedFraction: Double,
        usedFraction: Double,
        deltaPercent: Double,
        status: PaceStatus
    ) {
        self.timeElapsedFraction = timeElapsedFraction
        self.usedFraction = usedFraction
        self.deltaPercent = deltaPercent
        self.status = status
    }
}

public enum QuotaPacing {
    public static let fiveHourDuration: TimeInterval = 5 * 3600
    public static let dayDuration: TimeInterval = 24 * 3600
    public static let weekDuration: TimeInterval = 7 * 24 * 3600
    public static let defaultMonthDuration: TimeInterval = 30 * 24 * 3600

    private static let thresholdDeltaPercent: Double = 12
    private static let epsilon: Double = 1e-9

    /// 评估当前时刻在窗口 `[windowStart, windowEnd]` 内的消耗节奏。
    /// 窗口未开始（`now <= windowStart`）或已结束（`now >= windowEnd`）时返回 `nil`。
    public static func evaluate(
        usedPercent: Double?,
        now: Date,
        windowStart: Date?,
        windowEnd: Date?
    ) -> QuotaPacingInfo? {
        guard let usedPercent, usedPercent.isFinite,
              let windowStart, let windowEnd,
              windowStart < windowEnd,
              now > windowStart, now < windowEnd else {
            return nil
        }

        let duration = windowEnd.timeIntervalSince(windowStart)
        let elapsed = now.timeIntervalSince(windowStart)
        let timeElapsedFraction = clampUnit(elapsed / duration)
        let usedFraction = clampUnit(usedPercent / 100.0)
        let deltaPercent = (usedFraction - timeElapsedFraction) * 100.0

        let status: PaceStatus
        if deltaPercent >= thresholdDeltaPercent - epsilon {
            status = .ahead
        } else if deltaPercent <= -thresholdDeltaPercent + epsilon {
            status = .comfortable
        } else {
            status = .onTrack
        }

        return QuotaPacingInfo(
            timeElapsedFraction: timeElapsedFraction,
            usedFraction: usedFraction,
            deltaPercent: deltaPercent,
            status: status
        )
    }

    /// 根据刷新时刻与标准窗口时长反推起点并评估消耗节奏。
    public static func evaluate(
        usedPercent: Double?,
        now: Date,
        resetAt: Date?,
        duration: TimeInterval
    ) -> QuotaPacingInfo? {
        guard let resetAt, duration.isFinite, duration > 0 else { return nil }
        let windowStart = resetAt.addingTimeInterval(-duration)
        return evaluate(usedPercent: usedPercent, now: now, windowStart: windowStart, windowEnd: resetAt)
    }

    /// GPT 标准窗口代码对应的周期时长。
    public static func duration(forGPTWindowCode code: String) -> TimeInterval? {
        switch code {
        case "5H":
            return fiveHourDuration
        case "DAY":
            return dayDuration
        case "WK":
            return weekDuration
        default:
            return nil
        }
    }

    /// 计算期望节奏刻度在进度条上的归一化位置（0...1）。
    /// 已用模式下从左到右表示已过时间比例；剩余模式下表示期望剩余比例 `1 - timeElapsedFraction`。
    public static func markerFraction(timeElapsedFraction: Double, mode: PercentDisplayMode) -> Double {
        let clamped = timeElapsedFraction.isFinite ? clampUnit(timeElapsedFraction) : 0
        switch mode {
        case .used:
            return clamped
        case .remaining:
            return clampUnit(1.0 - clamped)
        }
    }

    /// 与当前百分比模式对齐的简明时间基准文案（如“周期已过 60.0%”或“周期剩余 40.0%”）。
    public static func referenceText(_ info: QuotaPacingInfo, mode: PercentDisplayMode) -> String {
        switch mode {
        case .used:
            return L10n.format(.paceTimeElapsed, PercentText.format(info.timeElapsedFraction * 100))
        case .remaining:
            return L10n.format(.paceTimeRemaining, PercentText.format((1 - info.timeElapsedFraction) * 100))
        }
    }

    /// 悬停刻度进度条或节奏标签时的完整自解释说明。
    public static func tooltipText(_ info: QuotaPacingInfo, mode: PercentDisplayMode) -> String {
        switch mode {
        case .used:
            return L10n.format(
                .paceTooltipUsed,
                PercentText.format(info.timeElapsedFraction * 100),
                PercentText.format(info.usedFraction * 100)
            )
        case .remaining:
            return L10n.format(
                .paceTooltipRemaining,
                PercentText.format((1 - info.timeElapsedFraction) * 100),
                PercentText.format((1 - info.usedFraction) * 100)
            )
        }
    }

    private static func clampUnit(_ value: Double) -> Double {
        min(1.0, max(0.0, value))
    }
}
