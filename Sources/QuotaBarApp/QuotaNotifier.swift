import Foundation
import QuotaBarCore
import UserNotifications

/**
 * 模块：配额系统通知投递器
 * 职责：在应用包环境下按需请求通知权限，并将 Core 生成的配额阈值、耗尽、恢复与登录失效事件格式化后投递给 UNUserNotificationCenter。
 * 边界：非 .app 运行时静默跳过，不做去重状态判断，不保存凭据。
 */
@MainActor
final class QuotaNotifier {
    private var authorizationRequested = false

    private var isBundledApp: Bool {
        Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
    }

    func requestAuthorizationIfNeeded() {
        guard isBundledApp, !authorizationRequested else { return }
        authorizationRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func deliver(_ events: [QuotaAlertEvent], now: Date = Date()) {
        guard isBundledApp, !events.isEmpty else { return }
        requestAuthorizationIfNeeded()
        let center = UNUserNotificationCenter.current()
        for event in events {
            let copy = Self.copy(for: event, now: now)
            let content = UNMutableNotificationContent()
            content.title = copy.title
            content.body = copy.body
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: UUID().uuidString,
                content: content,
                trigger: nil
            )
            center.add(request, withCompletionHandler: nil)
        }
    }

    private static func copy(for event: QuotaAlertEvent, now: Date) -> (title: String, body: String) {
        switch event {
        case .thresholdReached(_, let name, let usedPercent, _):
            return (
                L10n.format(.notifyThresholdTitle, name),
                L10n.format(.notifyThresholdBody, PercentText.format(usedPercent))
            )
        case .exhausted(_, let name, let resetAt):
            let body: String
            if let resetAt {
                let countdown = ResetCountdown.text(now: now, resetAt: resetAt)
                body = L10n.format(.notifyExhaustedBody, countdown)
            } else {
                body = L10n.text(.resetUnknown)
            }
            return (L10n.format(.notifyExhaustedTitle, name), body)
        case .recovered(_, let name):
            return (
                L10n.format(.notifyRecoveredTitle, name),
                L10n.text(.notifyRecoveredBody)
            )
        case .loginExpired(let vendor):
            return (
                L10n.format(.notifyLoginExpiredTitle, vendorName(vendor)),
                L10n.text(.notifyLoginExpiredBody)
            )
        }
    }

    private static func vendorName(_ vendor: VendorID) -> String {
        switch vendor {
        case .cursor: return "Cursor"
        case .antigravity: return "Antigravity"
        case .gpt: return "GPT"
        }
    }
}
