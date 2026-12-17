import Foundation

/**
 * 模块：CC Switch 供应商 JSON
 * 职责：从 settings_config 和 meta 里取出用量查询开关、地址和官方 access token。
 * 边界：不记录字段值。API Key 只返回给当次查询。
 */
enum CCSwitchCodexJSON {
    struct UsageFields {
        var config: String
        var usageEnabled: Bool
        var usageBase: String?
        var usageCode: String
    }

    static func apiKey(settings: String) -> String? {
        guard let root = object(settings),
              let auth = root["auth"] as? [String: Any],
              let key = auth["OPENAI_API_KEY"] as? String else {
            return nil
        }
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func provider(settings: String, meta: String) -> UsageFields {
        let root = object(settings)
        let config = root?["config"] as? String ?? ""
        let usage = object(meta)?["usage_script"] as? [String: Any]
        return UsageFields(
            config: config,
            usageEnabled: usage?["enabled"] as? Bool ?? false,
            usageBase: usage?["baseUrl"] as? String,
            usageCode: usage?["code"] as? String ?? ""
        )
    }

    private static func object(_ raw: String) -> [String: Any]? {
        guard let data = raw.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json
    }
}

extension GPTOfficialLogin {
    static func parse(_ data: Data) -> GPTOfficialLogin? {
        guard let json = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let login = token(in: json) { return login }
        guard let root = json as? [String: Any] else { return nil }
        for value in root.values {
            if let login = token(in: value) { return login }
        }
        return nil
    }

    private static func token(in any: Any) -> GPTOfficialLogin? {
        guard let object = any as? [String: Any] else { return nil }
        let tokens = object["tokens"] as? [String: Any] ?? object
        guard let raw = tokens["access_token"] as? String else { return nil }
        let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return nil }
        let account = tokens["account_id"] as? String
        return GPTOfficialLogin(token: token, accountID: account?.isEmpty == false ? account : nil)
    }
}
