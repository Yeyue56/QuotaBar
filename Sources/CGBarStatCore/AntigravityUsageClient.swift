import Foundation

/**
 * 模块：Antigravity 配额请求
 * 职责：用只读令牌拉取汇总，并在没有可归类窗口时再请求一次状态。
 * 边界：不写回令牌。请求只发往 cloudcode-pa.googleapis.com。
 */
public struct AntigravitySnapshot: Equatable, Sendable, Codable {
    public var boards: AntigravityBoards
    public var fetchedAt: Date
    public var stale: Bool
    public var loginSource: AntigravityLoginSource

    public init(boards: AntigravityBoards, fetchedAt: Date, stale: Bool, loginSource: AntigravityLoginSource) {
        self.boards = boards
        self.fetchedAt = fetchedAt
        self.stale = stale
        self.loginSource = loginSource
    }
}

public enum AntigravityCopy {
    public static func message(for display: AntigravityDisplay) -> String? {
        switch display {
        case .signedOut:
            return "未检测到 Antigravity 登录。请打开 Antigravity 桌面应用并登录。"
        case .loginExpired:
            return "保存的 Antigravity 登录被服务器拒绝。请在 Antigravity 中重新登录。"
        case .encryptedLogin:
            return "本机 Antigravity 登录已加密。请允许 CGBarStat 读取钥匙串，允许后会自动刷新。"
        case .unavailable:
            return "用量暂时无法更新"
        case .ready:
            return nil
        }
    }
}

public enum AntigravityDisplay: Equatable, Sendable {
    case ready(AntigravitySnapshot)
    case signedOut
    case loginExpired
    case encryptedLogin
    case unavailable
}

public enum AntigravityAPI {
    public static let summary = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary")!
    public static let status = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:fetchQuotaStatus")!
    public static let allowedHost = "cloudcode-pa.googleapis.com"
}

public struct AntigravityUsageClient: Sendable {
    public var http: any HTTPSending

    public init(http: any HTTPSending) {
        self.http = http
    }

    /// 汇总里没有 5 小时或每周窗口时，再用同一令牌请求一次状态。401/403 表示登录被拒绝。
    public func fetch(token: String, source: AntigravityLoginSource, now: Date) async throws -> AntigravitySnapshot {
        let summary = try await post(AntigravityAPI.summary, token: token)
        var boards = AntigravityQuotaJSON.boards(from: summary) ?? AntigravityBoards(gemini: .empty, other: .empty)
        if !AntigravityQuotaJSON.hasClassifiedWindow(boards) {
            let status = try await post(AntigravityAPI.status, token: token)
            if let fallback = AntigravityQuotaJSON.boards(from: status), AntigravityQuotaJSON.hasClassifiedWindow(fallback) {
                boards = fallback
            }
        }
        return AntigravitySnapshot(boards: boards, fetchedAt: now, stale: false, loginSource: source)
    }

    private func post(_ url: URL, token: String, redirected: Bool = false) async throws -> Data {
        guard url.scheme == "https", url.host == AntigravityAPI.allowedHost else {
            throw UsageClientError.transport
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        let response: HTTPResponse
        do {
            response = try await http.send(request)
        } catch let error as UsageClientError {
            throw error
        } catch {
            throw UsageClientError.transport
        }
        if (300..<400).contains(response.statusCode) {
            guard !redirected,
                  let location = response.location,
                  location.scheme == "https",
                  location.host == AntigravityAPI.allowedHost else {
                throw UsageClientError.transport
            }
            return try await post(location, token: token, redirected: true)
        }
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageClientError.unauthorized
        }
        guard (200..<300).contains(response.statusCode) else {
            throw UsageClientError.transport
        }
        return response.data
    }
}

enum AntigravityQuotaJSON {
    static func hasClassifiedWindow(_ boards: AntigravityBoards) -> Bool {
        boards.gemini.fiveHour != nil || boards.gemini.weekly != nil
            || boards.other.fiveHour != nil || boards.other.weekly != nil
    }

    static func boards(from data: Data) -> AntigravityBoards? {
        guard let root = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var buckets: [RawQuotaBucket] = []
        var models: [RawModelUsage] = []
        walk(root, buckets: &buckets, models: &models)
        return AntigravityQuota.assemble(buckets: buckets, models: models)
    }

    private static func walk(_ value: Any, buckets: inout [RawQuotaBucket], models: inout [RawModelUsage]) {
        if let dict = value as? [String: Any] {
            if let bucket = bucket(from: dict) {
                buckets.append(bucket)
            }
            if let model = model(from: dict) {
                models.append(model)
            }
            for child in dict.values {
                walk(child, buckets: &buckets, models: &models)
            }
        } else if let list = value as? [Any] {
            for child in list {
                walk(child, buckets: &buckets, models: &models)
            }
        }
    }

    private static func bucket(from dict: [String: Any]) -> RawQuotaBucket? {
        let fraction = number(dict["remainingFraction"])
        let amount = dict["remainingAmount"].flatMap { text($0) }
        let reset = date(dict["resetTime"])
        let duration = durationSeconds(dict["duration"]) ?? number(dict["durationSeconds"])
        guard fraction != nil || amount != nil || reset != nil || duration != nil else { return nil }
        return RawQuotaBucket(
            duration: duration,
            windowName: firstText(dict, keys: ["windowName", "name", "displayName"]),
            resetAt: reset,
            remainingFraction: fraction,
            usedPercent: number(dict["usedPercent"]),
            remainingAmount: amount,
            modelKeys: modelKeys(dict)
        )
    }

    private static func model(from dict: [String: Any]) -> RawModelUsage? {
        guard let usage = int(dict["usage"]) ?? int(dict["tokens"]) ?? int(dict["requestCount"]) else { return nil }
        let key = firstText(dict, keys: ["modelId", "id", "name"]) ?? ""
        guard !key.isEmpty else { return nil }
        let name = firstText(dict, keys: ["displayName", "name", "modelId"]) ?? key
        return RawModelUsage(key: key, name: name, usage: usage)
    }

    private static func modelKeys(_ dict: [String: Any]) -> [String] {
        var keys: [String] = []
        if let list = dict["modelIds"] as? [Any] {
            keys.append(contentsOf: list.compactMap { text($0) })
        }
        if let one = firstText(dict, keys: ["modelId"]) {
            keys.append(one)
        }
        return keys
    }

    private static func firstText(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let value = text(dict[key]) { return value }
        }
        return nil
    }

    private static func text(_ value: Any?) -> String? {
        guard let value else { return nil }
        if let string = value as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }

    private static func int(_ value: Any?) -> Int? {
        guard let number = number(value) else { return nil }
        return Int(number)
    }

    private static func durationSeconds(_ value: Any?) -> Double? {
        if let number = number(value) { return number }
        if let string = value as? String {
            if string.hasSuffix("s"), let seconds = Double(string.dropLast()) { return seconds }
            if string.hasSuffix("h"), let hours = Double(string.dropLast()) { return hours * 3600 }
        }
        if let dict = value as? [String: Any] {
            return number(dict["seconds"])
        }
        return nil
    }

    private static func date(_ value: Any?) -> Date? {
        if let string = value as? String {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: string) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            return formatter.date(from: string)
        }
        if let dict = value as? [String: Any], let seconds = number(dict["seconds"]) {
            return Date(timeIntervalSince1970: seconds)
        }
        return nil
    }
}

public struct AntigravitySnapshotStore: @unchecked Sendable {
    public static let key = "cgbarstat.antigravitySnapshot"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 从磁盘读出的上一份还没在这次启动里核对过，标成过期。
    public func load() -> AntigravitySnapshot? {
        guard let data = defaults.data(forKey: Self.key),
              var snapshot = try? JSONDecoder().decode(AntigravitySnapshot.self, from: data) else {
            return nil
        }
        snapshot.stale = true
        return snapshot
    }

    public func save(_ snapshot: AntigravitySnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
