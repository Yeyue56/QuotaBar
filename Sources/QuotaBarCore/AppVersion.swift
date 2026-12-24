import Foundation

/**
 * 模块：应用版本信息
 * 职责：从应用包的 Info.plist 读取版本号与构建号，并格式化为界面展示文案。
 * 边界：不硬编码版本号，不访问网络，也不依赖 AppKit 或 SwiftUI。
 */
public struct AppVersion: Equatable, Sendable {
    public let shortVersion: String
    public let buildNumber: String?

    public init?(infoDictionary: [String: Any]?) {
        guard let rawShort = infoDictionary?["CFBundleShortVersionString"] as? String else { return nil }
        let short = rawShort.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !short.isEmpty else { return nil }
        self.shortVersion = short
        let rawBuild = (infoDictionary?["CFBundleVersion"] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        self.buildNumber = (rawBuild?.isEmpty == false) ? rawBuild : nil
    }

    public static var current: AppVersion? {
        AppVersion(infoDictionary: Bundle.main.infoDictionary)
    }

    /// 控制台底栏展示的简短版本号，例如 `v0.4.0`。
    public var badgeText: String {
        "v\(shortVersion)"
    }

    /// 悬停提示与无障碍读出的完整版本说明，例如 `QuotaBar v0.4.0 (6)`。
    public var detailText: String {
        if let buildNumber {
            return "QuotaBar v\(shortVersion) (\(buildNumber))"
        }
        return "QuotaBar v\(shortVersion)"
    }
}
