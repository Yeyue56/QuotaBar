import Darwin
import Foundation

/**
 * 模块：Antigravity 本机语言服务器配额
 * 职责：Antigravity 正在运行时，向它本机的语言服务器读取与桌面应用相同的配额汇总。
 * 边界：只连接 127.0.0.1；不保存 CSRF；读不到时交给云端接口。
 */

public struct AntigravityHubEndpoint: Equatable, Sendable {
    public var url: URL
    public var csrfToken: String

    public init(url: URL, csrfToken: String) {
        self.url = url
        self.csrfToken = csrfToken
    }
}

public enum AntigravityHubDiscovery {
    public static func current(home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> AntigravityHubEndpoint? {
        let directory = URL(fileURLWithPath: home + "/.gemini/antigravity/daemon", isDirectory: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }
        let hubs = files
            .filter { $0.lastPathComponent.hasPrefix("hub_") && $0.pathExtension == "json" }
            .sorted { modified($0) > modified($1) }
        for file in hubs {
            if let endpoint = endpoint(in: file) {
                return endpoint
            }
        }
        return nil
    }

    static func endpoint(in file: URL) -> AntigravityHubEndpoint? {
        guard let data = try? Data(contentsOf: file),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pid = (root["pid"] as? NSNumber)?.int32Value,
              isAlive(pid),
              let port = (root["httpPort"] as? NSNumber)?.intValue,
              (1...65535).contains(port),
              let csrf = root["csrfToken"] as? String,
              !csrf.isEmpty,
              let url = URL(string: "http://127.0.0.1:\(port)/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary") else {
            return nil
        }
        return AntigravityHubEndpoint(url: url, csrfToken: csrf)
    }

    private static func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private static func isAlive(_ pid: Int32) -> Bool {
        pid > 0 && kill(pid, 0) == 0
    }
}

enum AntigravityHubQuota {
    static func fetch(
        http: any HTTPSending,
        lookup: @Sendable () -> AntigravityHubEndpoint?
    ) async -> AntigravityBoards? {
        guard let endpoint = lookup(), allows(endpoint.url) else { return nil }
        var request = URLRequest(url: endpoint.url)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(endpoint.csrfToken, forHTTPHeaderField: "x-codeium-csrf-token")
        request.timeoutInterval = 5
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        guard let response = try? await http.send(request),
              (200..<300).contains(response.statusCode),
              let boards = AntigravityQuotaJSON.boards(from: response.data),
              AntigravityQuotaJSON.hasClassifiedWindow(boards) else {
            return nil
        }
        return boards
    }

    private static func allows(_ url: URL) -> Bool {
        guard url.scheme == "http", let host = url.host else { return false }
        return host == "127.0.0.1" || host == "localhost"
    }
}
