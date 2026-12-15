import Foundation

/**
 * 模块：Antigravity 配额请求
 * 职责：用本机登录拉取汇总。access token 过期时只在内存中换新，再问配额。
 * 边界：不写回令牌。配额先问桌面客户端使用的 daily 主机，不行再问生产主机。换票只问 oauth2.googleapis.com。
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
            return "本机 Antigravity 登录已加密。请允许 QuotaBar 读取钥匙串，允许后会自动刷新。"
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
    public static let dailySummary = URL(string: "https://daily-cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary")!
    public static let dailyStatus = URL(string: "https://daily-cloudcode-pa.googleapis.com/v1internal:fetchQuotaStatus")!
    public static let dailyModels = URL(string: "https://daily-cloudcode-pa.googleapis.com/v1internal:fetchAvailableModels")!
    public static let summary = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:retrieveUserQuotaSummary")!
    public static let status = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:fetchQuotaStatus")!
    public static let models = URL(string: "https://cloudcode-pa.googleapis.com/v1internal:fetchAvailableModels")!
    public static let token = URL(string: "https://oauth2.googleapis.com/token")!
    /// 没有这个前缀时，配额主机会对仍然有效的登录返回 403。
    public static let userAgentPrefix = "antigravity/"

    public static func allows(_ url: URL) -> Bool {
        guard url.scheme == "https", let host = url.host else { return false }
        switch host {
        case "daily-cloudcode-pa.googleapis.com", "cloudcode-pa.googleapis.com", "oauth2.googleapis.com":
            return true
        default:
            return false
        }
    }
}

public struct AntigravityOAuthClient: Equatable, Sendable {
    public var clientID: String
    public var clientSecret: String

    public init(clientID: String, clientSecret: String) {
        self.clientID = clientID
        self.clientSecret = clientSecret
    }
}

public struct AntigravityUsageClient: Sendable {
    public var http: any HTTPSending
    public var userAgent: String
    public var localUsage: @Sendable (Date, Date) -> AntigravityLocalTokens
    public var oauthClients: @Sendable () -> [AntigravityOAuthClient]
    public var hubLookup: @Sendable () -> AntigravityHubEndpoint?

    public init(http: any HTTPSending) {
        self.init(
            http: http,
            userAgent: AntigravityClientStamp.userAgent,
            localUsage: { geminiStart, otherStart in
                AntigravityLocalUsage.read(geminiStart: geminiStart, otherStart: otherStart)
            },
            oauthClients: { AntigravityOAuth.discoverLocalClients() },
            hubLookup: { AntigravityHubDiscovery.current() }
        )
    }

    public init(
        http: any HTTPSending,
        userAgent: String,
        localUsage: @escaping @Sendable (Date, Date) -> AntigravityLocalTokens = { _, _ in .empty },
        oauthClients: @escaping @Sendable () -> [AntigravityOAuthClient] = {
            [AntigravityOAuthClient(clientID: "test-client", clientSecret: "test-secret")]
        },
        hubLookup: @escaping @Sendable () -> AntigravityHubEndpoint? = { nil }
    ) {
        self.http = http
        self.userAgent = userAgent
        self.localUsage = localUsage
        self.oauthClients = oauthClients
        self.hubLookup = hubLookup
    }

    /// 桌面应用正在运行、钥匙串里还没有可用登录时，直接读本机语言服务器。
    public func fetchFromRunningHub(now: Date) async -> AntigravitySnapshot? {
        guard let boards = await AntigravityHubQuota.fetch(http: http, lookup: hubLookup) else { return nil }
        let merged = mergeLocalUsage(into: boards, now: now)
        return AntigravitySnapshot(boards: merged, fetchedAt: now, stale: false, loginSource: .desktop)
    }

    /// 未过期的 access token 直接使用。过期或被 401 拒绝时，用 refresh token 在内存中换一次再请求。两台主机都拒绝才算登录失效。
    public func fetch(credential: AntigravityCredential, source: AntigravityLoginSource, now: Date) async throws -> AntigravitySnapshot {
        try await fetch(credential: credential, source: source, now: now, canRefresh: true)
    }

    private func fetch(
        credential: AntigravityCredential,
        source: AntigravityLoginSource,
        now: Date,
        canRefresh: Bool
    ) async throws -> AntigravitySnapshot {
        if let boards = await AntigravityHubQuota.fetch(http: http, lookup: hubLookup) {
            let merged = mergeLocalUsage(into: boards, now: now)
            return AntigravitySnapshot(boards: merged, fetchedAt: now, stale: false, loginSource: source)
        }
        var current = credential
        var refreshStillAllowed = canRefresh && current.refreshToken?.isEmpty == false
        if refreshStillAllowed, needsRefresh(current, now: now) {
            do {
                current = try await refreshed(current)
                refreshStillAllowed = false
            } catch UsageClientError.unauthorized {
                throw UsageClientError.unauthorized
            } catch {
                refreshStillAllowed = false
            }
        }
        var lastBoards: AntigravityBoards?
        var sawAuthFailure = false
        let hosts = [
            (AntigravityAPI.dailySummary, AntigravityAPI.dailyStatus, AntigravityAPI.dailyModels),
            (AntigravityAPI.summary, AntigravityAPI.status, AntigravityAPI.models),
        ]
        for (summaryURL, statusURL, modelsURL) in hosts {
            do {
                let boards = try await boards(summaryURL: summaryURL, statusURL: statusURL, token: current.accessToken)
                let enriched = await attachingModels(modelsURL, token: current.accessToken, to: boards)
                if AntigravityQuotaJSON.hasClassifiedWindow(enriched) {
                    let merged = mergeLocalUsage(into: enriched, now: now)
                    return AntigravitySnapshot(boards: merged, fetchedAt: now, stale: false, loginSource: source)
                }
                lastBoards = enriched
            } catch UsageClientError.unauthorized {
                sawAuthFailure = true
                if refreshStillAllowed {
                    let renewed = try await refreshed(current)
                    return try await fetch(credential: renewed, source: source, now: now, canRefresh: false)
                }
            } catch {
                continue
            }
        }
        if let lastBoards {
            let merged = mergeLocalUsage(into: lastBoards, now: now)
            return AntigravitySnapshot(boards: merged, fetchedAt: now, stale: false, loginSource: source)
        }
        if sawAuthFailure {
            throw UsageClientError.unauthorized
        }
        throw UsageClientError.transport
    }

    /// 到期前 60 秒就换票，避免配额请求打在刚好失效的 access token 上。
    private func needsRefresh(_ credential: AntigravityCredential, now: Date) -> Bool {
        if credential.accessToken.isEmpty { return true }
        guard let expiry = credential.expiry else { return false }
        return expiry.timeIntervalSince(now) <= 60
    }

    private func boards(summaryURL: URL, statusURL: URL, token: String) async throws -> AntigravityBoards {
        let summary = try await postJSON(summaryURL, token: token)
        var boards = AntigravityQuotaJSON.boards(from: summary) ?? AntigravityBoards(gemini: .empty, other: .empty)
        if !AntigravityQuotaJSON.hasClassifiedWindow(boards) {
            let status = try await postJSON(statusURL, token: token)
            if let fallback = AntigravityQuotaJSON.boards(from: status), AntigravityQuotaJSON.hasClassifiedWindow(fallback) {
                boards = fallback
            }
        }
        return boards
    }

    /// 模型目录失败时保留汇总。没有 `hub` 身份时汇总常常只有 CGM，目录里的 Gemini 配额用来补上 GM。
    private func attachingModels(_ url: URL, token: String, to boards: AntigravityBoards) async -> AntigravityBoards {
        guard let data = try? await postJSON(url, token: token) else { return boards }
        return AntigravityPanelCopy.applying(models: AntigravityQuotaJSON.catalog(from: data), to: boards)
    }

    /// 用各池各自的每周重置时间往前推 7 天作为统计起点；缺省时取最近 7 天。
    private func mergeLocalUsage(into boards: AntigravityBoards, now: Date) -> AntigravityBoards {
        let fallback = now.addingTimeInterval(-7 * 86_400)
        let geminiStart = boards.gemini.weekly?.resetAt?.addingTimeInterval(-7 * 86_400) ?? fallback
        let otherStart = boards.other.weekly?.resetAt?.addingTimeInterval(-7 * 86_400) ?? fallback
        let local = localUsage(geminiStart, otherStart)
        return AntigravityLocalUsage.apply(local, to: boards)
    }

    /// 从本机已安装的 Antigravity 应用读取公开 OAuth 客户端标识，只用来给本机已有的 refresh token 换 access token。
    private func refreshed(_ credential: AntigravityCredential) async throws -> AntigravityCredential {
        guard let refresh = credential.refreshToken, !refresh.isEmpty else {
            throw UsageClientError.unauthorized
        }
        let clients = oauthClients()
        guard !clients.isEmpty else {
            throw UsageClientError.unauthorized
        }
        var sawAuthFailure = false
        for client in clients {
            var request = URLRequest(url: AntigravityAPI.token)
            request.httpMethod = "POST"
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.httpBody = form([
                ("client_id", client.clientID),
                ("client_secret", client.clientSecret),
                ("refresh_token", refresh),
                ("grant_type", "refresh_token"),
            ])
            request.timeoutInterval = 10
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.httpShouldHandleCookies = false
            let response = try await send(request)
            if response.statusCode == 400 || response.statusCode == 401 || response.statusCode == 403 {
                sawAuthFailure = true
                continue
            }
            guard (200..<300).contains(response.statusCode),
                  let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
                  let access = root["access_token"] as? String else {
                throw UsageClientError.transport
            }
            let trimmed = access.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw UsageClientError.transport }
            let lifetime = (root["expires_in"] as? NSNumber)?.doubleValue
            let expiry = lifetime.flatMap { value -> Date? in
                value.isFinite && value > 0 ? Date().addingTimeInterval(value) : nil
            }
            return AntigravityCredential(accessToken: trimmed, refreshToken: refresh, expiry: expiry)
        }
        throw sawAuthFailure ? UsageClientError.unauthorized : UsageClientError.transport
    }

    private func postJSON(_ url: URL, token: String, redirected: Bool = false) async throws -> Data {
        guard AntigravityAPI.allows(url) else { throw UsageClientError.transport }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpShouldHandleCookies = false
        let response = try await send(request)
        if (300..<400).contains(response.statusCode) {
            guard !redirected,
                  let location = response.location,
                  location.scheme == "https",
                  location.host == url.host,
                  AntigravityAPI.allows(location) else {
                throw UsageClientError.transport
            }
            return try await postJSON(location, token: token, redirected: true)
        }
        if response.statusCode == 401 || response.statusCode == 403 {
            throw UsageClientError.unauthorized
        }
        guard (200..<300).contains(response.statusCode) else {
            throw UsageClientError.transport
        }
        return response.data
    }

    private func send(_ request: URLRequest) async throws -> HTTPResponse {
        do {
            return try await http.send(request)
        } catch let error as UsageClientError {
            throw error
        } catch {
            throw UsageClientError.transport
        }
    }

    private func form(_ pairs: [(String, String)]) -> Data {
        let encoded = pairs.map { key, value in
            "\(key.formEscaped)=\(value.formEscaped)"
        }.joined(separator: "&")
        return Data(encoded.utf8)
    }
}

enum AntigravityOAuth {
    private static let cacheLock = NSLock()
    private nonisolated(unsafe) static var cachedClients: [AntigravityOAuthClient]?

    /// 从本机已安装的 Antigravity.app 只读发现 OAuth 客户端参数，不在源码中硬编码凭据。
    static func discoverLocalClients(home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> [AntigravityOAuthClient] {
        cacheLock.lock()
        if let cached = cachedClients {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let candidates = [
            URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Resources/bin/language_server"),
            URL(fileURLWithPath: home + "/Applications/Antigravity.app/Contents/Resources/bin/language_server"),
        ]
        var found: [AntigravityOAuthClient] = []
        for url in candidates {
            if let data = try? Data(contentsOf: url, options: .mappedIfSafe) {
                found = extractClients(from: data)
                if !found.isEmpty { break }
            }
        }
        if !found.isEmpty {
            cacheLock.lock()
            cachedClients = found
            cacheLock.unlock()
        }
        return found
    }

    /// 按字节扫描 Google 安装版客户端标识与密钥前缀，返回去重后的配对列表。
    static func extractClients(from data: Data) -> [AntigravityOAuthClient] {
        let idSuffix = Data(".apps.googleusercontent.com".utf8)
        let secretPrefix = Data("GOCSPX-".utf8)
        let ids = findClientIDs(in: data, suffix: idSuffix)
        let secrets = findClientSecrets(in: data, prefix: secretPrefix)
        let count = min(ids.count, secrets.count)
        guard count > 0 else { return [] }
        return (0..<count).map { AntigravityOAuthClient(clientID: ids[$0], clientSecret: secrets[$0]) }
    }

    private static func findClientIDs(in data: Data, suffix: Data) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        var searchStart = data.startIndex
        let prefixLen = 45 // 12 digits + '-' + 32 lowercase alnum
        while searchStart < data.endIndex,
              let range = data.range(of: suffix, options: [], in: searchStart..<data.endIndex) {
            searchStart = range.upperBound
            guard range.lowerBound - data.startIndex >= prefixLen else { continue }
            let start = range.lowerBound - prefixLen
            let slice = data[start..<range.upperBound]
            guard isValidClientIDPrefix(data[start..<range.lowerBound]),
                  let text = String(data: slice, encoding: .ascii),
                  seen.insert(text).inserted else {
                continue
            }
            result.append(text)
        }
        return result
    }

    private static func isValidClientIDPrefix(_ slice: Data) -> Bool {
        guard slice.count == 45 else { return false }
        let bytes = Array(slice)
        for i in 0..<12 where !(48...57).contains(bytes[i]) { return false }
        guard bytes[12] == 45 else { return false } // '-'
        for i in 13..<45 {
            let b = bytes[i]
            if !((48...57).contains(b) || (97...122).contains(b)) { return false }
        }
        return true
    }

    private static func findClientSecrets(in data: Data, prefix: Data) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        var searchStart = data.startIndex
        let totalLen = prefix.count + 28
        while searchStart < data.endIndex,
              let range = data.range(of: prefix, options: [], in: searchStart..<data.endIndex) {
            searchStart = range.upperBound
            guard data.endIndex - range.lowerBound >= totalLen else { break }
            let end = range.lowerBound + totalLen
            let tail = data[range.upperBound..<end]
            guard tail.allSatisfy({ b in
                (48...57).contains(b) || (65...90).contains(b) || (97...122).contains(b) || b == 45 || b == 95
            }),
            let text = String(data: data[range.lowerBound..<end], encoding: .ascii),
            seen.insert(text).inserted else {
                continue
            }
            result.append(text)
        }
        return result
    }
}

enum AntigravityClientStamp {
    /// 必须带 `hub`。不带时同一账号的汇总会丢掉 Gemini Models，GM 就是空的。
    static func userAgent(version: String) -> String {
        "antigravity/hub/\(version) (aidev_client; os_type=darwin; arch=arm64)"
    }

    /// 版本取本机桌面应用，使用户标识和正在运行的客户端一致。
    static var userAgent: String {
        let plist = URL(fileURLWithPath: "/Applications/Antigravity.app/Contents/Info.plist")
        let version = (NSDictionary(contentsOf: plist)?["CFBundleShortVersionString"] as? String) ?? "2.39.0"
        return userAgent(version: version)
    }
}

private extension String {
    var formEscaped: String {
        addingPercentEncoding(withAllowedCharacters: .formAllowed) ?? self
    }
}

private extension CharacterSet {
    static let formAllowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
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
        walk(root, group: nil, buckets: &buckets, models: &models)
        return AntigravityQuota.assemble(buckets: buckets, models: models)
    }

    /// `models` 表是目录，不走窗口归类，避免每个模型的 quotaInfo 被当成账户级窗口灌进两池。
    static func catalog(from data: Data) -> [AntigravityModel] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        let table = (root["models"] as? [String: Any])
            ?? ((root["response"] as? [String: Any])?["models"] as? [String: Any])
            ?? [:]
        return table.compactMap { key, value in
            guard let dict = value as? [String: Any], dict["isInternal"] as? Bool != true else { return nil }
            let name = text(dict["displayName"]) ?? text(dict["label"]) ?? key
            let quota = dict["quotaInfo"] as? [String: Any]
            let remaining = number(quota?["remainingFraction"]) ?? number(dict["remainingFraction"])
            let used: Double?
            if let remaining, remaining.isFinite, (0...1).contains(remaining) {
                used = 1 - remaining
            } else {
                used = nil
            }
            let tokens = int(dict["totalTokenCount"]) ?? int(dict["usage"]) ?? int(dict["tokens"])
            return AntigravityModel(
                name: name,
                usage: tokens,
                key: key,
                usedFraction: used,
                resetAt: date(quota?["resetTime"]) ?? date(dict["resetTime"])
            )
        }
    }

    private static func walk(_ value: Any, group: String?, buckets: inout [RawQuotaBucket], models: inout [RawModelUsage]) {
        if let dict = value as? [String: Any] {
            let nextGroup = dict["buckets"] != nil
                ? (firstText(dict, keys: ["displayName", "name"]) ?? group)
                : group
            if var bucket = bucket(from: dict) {
                bucket.groupName = group
                buckets.append(bucket)
            }
            if let model = model(from: dict) {
                models.append(model)
            }
            for child in dict.values {
                walk(child, group: nextGroup, buckets: &buckets, models: &models)
            }
        } else if let list = value as? [Any] {
            for child in list {
                walk(child, group: group, buckets: &buckets, models: &models)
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
            windowName: firstText(dict, keys: ["windowName", "window", "name", "displayName"]),
            resetAt: reset,
            remainingFraction: fraction,
            usedPercent: number(dict["usedPercent"]),
            remainingAmount: amount,
            modelKeys: modelKeys(dict),
            bucketID: firstText(dict, keys: ["bucketId", "bucketID"])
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
    public static let key = "quotabar.antigravitySnapshot"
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
