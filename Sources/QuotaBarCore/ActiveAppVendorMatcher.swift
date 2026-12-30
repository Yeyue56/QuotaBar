import Foundation

/**
 * 模块：前台应用与厂商自动匹配
 * 职责：根据前台激活应用的 Bundle Identifier 匹配对应 AI 厂商，用于自动跟随 IDE 切换。
 * 边界：纯字符串规则匹配，不访问 NSWorkspace 或系统进程列表，不依赖 AppKit。
 */
public enum ActiveAppVendorMatcher {
    private static let cursorToDesktopBundleID = "com.todesktop.230313mzl4w4u92"
    private static let selfBundlePrefix = "dev.quotabar."

    private static let gptBundleIDs: Set<String> = [
        "com.apple.terminal",
        "com.googlecode.iterm2",
        "com.mitchellh.ghostty",
        "dev.warp.warp-stable",
        "org.alacritty",
        "net.kovidgoyal.kitty",
        "com.github.wez.wezterm",
        "com.openai.chat",
    ]

    /// 将前台应用的 Bundle Identifier 映射为目标厂商；未知应用、浏览器与本应用自身返回 nil，避免误切换。
    public static func vendor(forBundleIdentifier bundleID: String?) -> VendorID? {
        guard let raw = bundleID?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let normalized = raw.lowercased()
        if normalized == "dev.quotabar.mac" || normalized.hasPrefix(selfBundlePrefix) {
            return nil
        }
        if isCursor(normalized) {
            return .cursor
        }
        if normalized.contains("antigravity") {
            return .antigravity
        }
        if gptBundleIDs.contains(normalized) {
            return .gpt
        }
        return nil
    }

    private static func isCursor(_ bundleID: String) -> Bool {
        bundleID == cursorToDesktopBundleID
            || bundleID.hasSuffix(".cursor")
            || bundleID.contains(".cursor.")
    }
}
