import Foundation

/**
 * 模块：CC Switch 的 Codex 供应商判断
 * 职责：区分官方账号、未打开用量查询，以及可以请求的固定查询地址。
 * 边界：不执行用量脚本，不发起网络请求。查询地址必须落在该供应商自己的 HTTPS 主机上。
 */
public struct GPTProviderDraft: Equatable, Sendable {
    public var id: String
    public var name: String
    public var category: String?
    public var hasAPIKey: Bool
    public var config: String
    public var usageEnabled: Bool
    public var usageBase: String?
    public var usageCode: String

    public init(
        id: String,
        name: String,
        category: String?,
        hasAPIKey: Bool,
        config: String,
        usageEnabled: Bool,
        usageBase: String?,
        usageCode: String
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.hasAPIKey = hasAPIKey
        self.config = config
        self.usageEnabled = usageEnabled
        self.usageBase = usageBase
        self.usageCode = usageCode
    }
}

public enum GPTProviderDecision: Equatable, Sendable {
    case official
    case usageQueryDisabled
    case query(URL)
    case customScript
}

public enum GPTProviderConfig {
    public static func decide(_ draft: GPTProviderDraft) -> GPTProviderDecision {
        let base = httpsURL(draft.usageBase) ?? tomlBaseURL(draft.config)
        if draft.category == "official" || (!draft.hasAPIKey && base == nil) {
            return .official
        }
        guard draft.usageEnabled, let base else { return .usageQueryDisabled }
        guard let url = GPTUsageScript.resolve(code: draft.usageCode, base: base) else {
            return .customScript
        }
        return .query(url)
    }

    static func httpsURL(_ raw: String?) -> URL? {
        guard let raw, let url = URL(string: raw) else { return nil }
        guard url.scheme == "https", let host = url.host, !host.isEmpty, url.user == nil else { return nil }
        return url
    }

    /// Codex 的 config.toml 里，第三方供应商会写 base_url。只接受 HTTPS，取最后一条。
    static func tomlBaseURL(_ config: String) -> URL? {
        var found: URL?
        for line in config.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("base_url") else { continue }
            guard let start = trimmed.firstIndex(of: "\"") else { continue }
            let rest = trimmed[trimmed.index(after: start)...]
            guard let end = rest.firstIndex(of: "\"") else { continue }
            found = httpsURL(String(rest[..<end])) ?? found
        }
        return found
    }
}

public enum GPTUsageScript {
    /// 从脚本里取出固定的 url 模板。拼接结果的主机必须与供应商 base URL 相同。
    public static func resolve(code: String, base: URL) -> URL? {
        guard base.scheme == "https", base.host != nil, base.user == nil else { return nil }
        if let literal = urlLiteral(in: code) {
            if literal.hasPrefix("https://") {
                return sameHost(URL(string: literal), base: base)
            }
            if literal.hasPrefix("{{baseUrl}}") {
                return append(literal.dropFirst("{{baseUrl}}".count), to: base)
            }
        }
        if code.contains("{{baseUrl}}"), code.contains("/v1/user/balance") {
            return append("/v1/user/balance", to: stripTrailingV1(base))
        }
        return nil
    }

    private static func urlLiteral(in code: String) -> String? {
        guard let marker = code.range(of: "url:") else { return nil }
        let rest = code[marker.upperBound...]
        guard let open = rest.firstIndex(of: "\"") else { return nil }
        let body = rest[rest.index(after: open)...]
        guard let close = body.firstIndex(of: "\"") else { return nil }
        return String(body[..<close])
    }

    private static func append(_ suffix: Substring, to base: URL) -> URL? {
        let path = String(suffix)
        guard path.hasPrefix("/"), !path.contains(".."), !path.contains(" "), !path.contains("://") else { return nil }
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return nil }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        components.path = basePath + path
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private static func stripTrailingV1(_ base: URL) -> URL {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else { return base }
        if components.path == "/v1" || components.path.hasSuffix("/v1") {
            components.path = String(components.path.dropLast(3))
            if components.path.isEmpty { components.path = "/" }
        }
        return components.url ?? base
    }

    private static func sameHost(_ url: URL?, base: URL) -> URL? {
        guard let url, url.scheme == "https", url.host == base.host, url.user == nil else { return nil }
        guard !url.path.contains("..") else { return nil }
        return url
    }
}
