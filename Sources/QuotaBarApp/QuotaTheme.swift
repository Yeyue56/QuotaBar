import AppKit
import QuotaBarCore
import SwiftUI

/**
 * 模块：QuotaBar 视觉样式与通用组件
 * 职责：提供语义色阶、进度条、卡片容器、空状态卡片、时间格式化等管理端与悬浮窗共用的 UI 组件。
 * 边界：纯视图与展示格式化逻辑，不访问网络或本地持久化。
 */

enum QuotaTheme {
    /// 已用比例色阶：低占用用柔和钢蓝，偏高转暖琥珀，临近耗尽转珊瑚红。
    static func usedColor(percent: Double?) -> Color {
        guard let percent, percent.isFinite else { return .secondary }
        if percent >= 85 {
            return Color(red: 0.88, green: 0.36, blue: 0.36)
        }
        if percent >= 60 {
            return Color(red: 0.88, green: 0.60, blue: 0.20)
        }
        return Color(red: 0.24, green: 0.54, blue: 0.84)
    }

    /// 剩余比例色阶：高余量用柔和翠绿，中低余量转暖琥珀，即将耗尽转珊瑚红。
    static func remainingColor(fraction: Double?) -> Color {
        guard let fraction, fraction.isFinite else { return .secondary }
        if fraction <= 0.15 {
            return Color(red: 0.88, green: 0.36, blue: 0.36)
        }
        if fraction <= 0.40 {
            return Color(red: 0.88, green: 0.60, blue: 0.20)
        }
        return Color(red: 0.20, green: 0.70, blue: 0.52)
    }

    static func usedGradient(percent: Double?) -> LinearGradient {
        guard let percent, percent.isFinite else {
            return LinearGradient(colors: [.secondary.opacity(0.45), .secondary.opacity(0.45)], startPoint: .leading, endPoint: .trailing)
        }
        if percent >= 85 {
            return LinearGradient(
                colors: [Color(red: 0.90, green: 0.44, blue: 0.32), Color(red: 0.86, green: 0.30, blue: 0.36)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        if percent >= 60 {
            return LinearGradient(
                colors: [Color(red: 0.91, green: 0.69, blue: 0.26), Color(red: 0.87, green: 0.54, blue: 0.20)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        return LinearGradient(
            colors: [Color(red: 0.25, green: 0.52, blue: 0.84), Color(red: 0.35, green: 0.63, blue: 0.88)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    static func remainingGradient(fraction: Double?) -> LinearGradient {
        guard let fraction, fraction.isFinite else {
            return LinearGradient(colors: [.secondary.opacity(0.45), .secondary.opacity(0.45)], startPoint: .leading, endPoint: .trailing)
        }
        if fraction <= 0.15 {
            return LinearGradient(
                colors: [Color(red: 0.90, green: 0.44, blue: 0.32), Color(red: 0.86, green: 0.30, blue: 0.36)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        if fraction <= 0.40 {
            return LinearGradient(
                colors: [Color(red: 0.91, green: 0.69, blue: 0.26), Color(red: 0.87, green: 0.54, blue: 0.20)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        return LinearGradient(
            colors: [Color(red: 0.18, green: 0.66, blue: 0.49), Color(red: 0.28, green: 0.76, blue: 0.58)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private static let modelPalette: [Color] = [
        Color(red: 0.28, green: 0.56, blue: 0.85),
        Color(red: 0.22, green: 0.69, blue: 0.54),
        Color(red: 0.54, green: 0.46, blue: 0.86),
        Color(red: 0.87, green: 0.58, blue: 0.24),
        Color(red: 0.84, green: 0.42, blue: 0.58),
        Color(red: 0.26, green: 0.66, blue: 0.72),
    ]

    static func modelColor(at index: Int) -> Color {
        modelPalette[index % modelPalette.count]
    }

    static func syncTimeText(fetchedAt: Date, now: Date) -> String {
        let elapsed = max(0, now.timeIntervalSince(fetchedAt))
        if elapsed < 60 {
            return L10n.text(.justUpdated)
        }
        if elapsed < 3600 {
            return L10n.format(.minutesAgo, Int(elapsed / 60))
        }
        let formatter = DateFormatter()
        formatter.locale = AppLanguageContext.current.locale
        formatter.dateFormat = "HH:mm"
        return L10n.format(.updatedAt, formatter.string(from: fetchedAt))
    }
}

/// 控制台内单池卡片容器，提供轻盈的原生半透明底面与细描边。
struct QuotaCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.75)
        )
    }
}

/// 池子标题栏：左侧胶囊简拼 + 池名，右侧可选辅助状态或倒计时。
struct PoolHeaderBar: View {
    var code: String
    var title: String
    var tint: Color
    var trailingText: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Text(code)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule()
                        .fill(tint.opacity(0.14))
                )
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Spacer(minLength: 4)
            if let trailingText {
                Text(trailingText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// 语义渐变胶囊进度条。
struct QuotaMeterBar: View {
    var fraction: Double
    var gradient: LinearGradient
    var height: CGFloat = 7

    private var clamped: Double {
        guard fraction.isFinite else { return 0 }
        return min(1, max(0, fraction))
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                if clamped > 0 {
                    Capsule()
                        .fill(gradient)
                        .frame(width: max(height, width * clamped))
                }
            }
        }
        .frame(height: height)
    }
}

/// 顶部摘要指标小卡，用于管理端总览栏。
struct SummaryMetricTile: View {
    var label: String
    var value: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.75)
        )
    }
}

/// 连接状态指示胶囊（绿色正常、琥珀过期、红/灰未登录）。
struct ConnectionPill: View {
    enum Tone {
        case online
        case stale
        case offline

        var color: Color {
            switch self {
            case .online: return Color(red: 0.16, green: 0.78, blue: 0.56)
            case .stale: return Color(red: 0.96, green: 0.64, blue: 0.16)
            case .offline: return Color(red: 0.95, green: 0.35, blue: 0.35)
            }
        }
    }

    var tone: Tone
    var text: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tone.color)
                .frame(width: 6.5, height: 6.5)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

/// 未登录 / 登录失效 / 钥匙串加密 / 暂时不可用的友好提示卡片。
struct EmptyStateCard: View {
    var symbol: String
    var title: String
    var message: String
    var tint: Color
    var actionTitle: String? = nil
    var isBusy: Bool = false
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
            }
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button {
                    action()
                } label: {
                    HStack(spacing: 6) {
                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(actionTitle)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .disabled(isBusy)
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(tint.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(tint.opacity(0.18), lineWidth: 0.75)
        )
    }
}
