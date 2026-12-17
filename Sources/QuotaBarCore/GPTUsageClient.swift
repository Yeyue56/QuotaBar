import Foundation

/**
 * 模块：GPT 用量请求
 * 职责：官方账号只问 chatgpt.com；第三方只问当前供应商的固定查询地址。
 * 边界：不写回令牌。自动重定向不跟随。错误值不带响应正文。
 */
public enum GPTAPI {
    public static let usage = URL(string: "https://chatgpt.com/backend-api/wham/usage")!

    public static func allowsOfficial(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "chatgpt.com" && url.path == "/backend-api/wham/usage"
    }
}

public struct GPTUsageClient: Sendable {
    public var http: any HTTPSending
    public var reader: GPTSessionReader

    public init(http: any HTTPSending, reader: GPTSessionReader) {
        self.http = http
        self.reader = reader
    }

    public func fetch(now: Date) async -> GPTFetchResult {
        switch reader.read() {
        case .signedOut:
            return GPTFetchResult(providerID: nil, display: .signedOut)
        case .notice(let snapshot):
            return GPTFetchResult(providerID: snapshot.providerID, display: .ready(snapshot))
        case .official(let login, let providerID, let providerName):
            return await official(login, providerID: providerID, providerName: providerName, now: now)
        case .thirdParty(let query):
            return await thirdParty(query, now: now)
        }
    }

    private func official(
        _ login: GPTOfficialLogin,
        providerID: String,
        providerName: String,
        now: Date
    ) async -> GPTFetchResult {
        let failure = GPTFetchResult(providerID: providerID, display: .unavailable)
        guard GPTAPI.allowsOfficial(GPTAPI.usage) else { return failure }
        var request = URLRequest(url: GPTAPI.usage)
        request.httpMethod = "GET"
        request.setValue("Bearer \(login.token)", forHTTPHeaderField: "Authorization")
        if let accountID = login.accountID {
            request.setValue(accountID, forHTTPHeaderField: "ChatGPT-Account-Id")
        }
        do {
            let response = try await send(request, allowedHost: "chatgpt.com")
            if response.statusCode == 401 || response.statusCode == 403 {
                return GPTFetchResult(providerID: providerID, display: .loginExpired(.official))
            }
            guard response.statusCode == 200,
                  let snapshot = GPTQuotaParser.official(
                    data: response.data,
                    now: now,
                    providerID: providerID,
                    providerName: providerName
                  ) else {
                return failure
            }
            return GPTFetchResult(providerID: providerID, display: .ready(snapshot))
        } catch {
            return failure
        }
    }

    private func thirdParty(_ query: GPTThirdPartyQuery, now: Date) async -> GPTFetchResult {
        let failure = GPTFetchResult(providerID: query.providerID, display: .unavailable)
        guard query.url.scheme == "https", let host = query.url.host, query.url.user == nil else {
            return failure
        }
        var request = URLRequest(url: query.url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(query.apiKey)", forHTTPHeaderField: "Authorization")
        do {
            let response = try await send(request, allowedHost: host)
            if response.statusCode == 401 || response.statusCode == 403 {
                return GPTFetchResult(providerID: query.providerID, display: .loginExpired(.provider))
            }
            guard response.statusCode == 200 else { return failure }
            if let snapshot = GPTQuotaParser.thirdParty(
                data: response.data,
                now: now,
                providerID: query.providerID,
                providerName: query.providerName
            ) {
                return GPTFetchResult(providerID: query.providerID, display: .ready(snapshot))
            }
            let notice = GPTSnapshot(
                providerID: query.providerID,
                providerName: query.providerName,
                windows: [],
                creditsText: nil,
                notice: .unrecognized,
                fetchedAt: now,
                stale: false
            )
            return GPTFetchResult(providerID: query.providerID, display: .ready(notice))
        } catch {
            return failure
        }
    }

    /// 只允许回到同一台已经允许的主机。其它重定向直接放弃，避免把密钥送出去。
    private func send(_ request: URLRequest, allowedHost: String) async throws -> HTTPResponse {
        let response = try await http.send(request)
        guard (300...399).contains(response.statusCode),
              let location = response.location,
              location.scheme == "https",
              location.host == allowedHost,
              location.user == nil else {
            return response
        }
        var retry = request
        retry.url = location
        return try await http.send(retry)
    }
}

public struct GPTSnapshotStore: @unchecked Sendable {
    public static let key = "quotabar.gptSnapshot"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> GPTSnapshot? {
        guard let data = defaults.data(forKey: Self.key),
              var snapshot = try? JSONDecoder().decode(GPTSnapshot.self, from: data) else {
            return nil
        }
        snapshot.stale = true
        return snapshot
    }

    public func save(_ snapshot: GPTSnapshot) {
        guard snapshot.notice == nil, let data = try? JSONEncoder().encode(snapshot) else {
            defaults.removeObject(forKey: Self.key)
            return
        }
        defaults.set(data, forKey: Self.key)
    }
}
