import Foundation
import SQLite3

/**
 * 模块：GPT 登录与当前供应商
 * 职责：每次读取 CC Switch 里正在使用的 Codex 供应商；没有第三方时读取本机官方登录。
 * 边界：只读。API Key 和 access token 只留在返回值里，不写回 CC Switch、Codex 或快照。
 */
public struct GPTSessionPaths: Equatable, Sendable {
    public var database: URL
    public var codexAuth: URL
    public var oauthAuth: URL
    public var loginStash: URL

    public init(database: URL, codexAuth: URL, oauthAuth: URL, loginStash: URL) {
        self.database = database
        self.codexAuth = codexAuth
        self.oauthAuth = oauthAuth
        self.loginStash = loginStash
    }

    public static func live(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> GPTSessionPaths {
        GPTSessionPaths(
            database: home.appendingPathComponent(".cc-switch/cc-switch.db"),
            codexAuth: home.appendingPathComponent(".codex/auth.json"),
            oauthAuth: home.appendingPathComponent(".cc-switch/codex_oauth_auth.json"),
            loginStash: home.appendingPathComponent(".cc-switch/codex-login-stash.json")
        )
    }
}

public struct GPTOfficialLogin: Equatable, Sendable {
    public var token: String
    public var accountID: String?

    public init(token: String, accountID: String?) {
        self.token = token
        self.accountID = accountID
    }
}

public struct GPTThirdPartyQuery: Equatable, Sendable {
    public var providerID: String
    public var providerName: String
    public var url: URL
    public var apiKey: String

    public init(providerID: String, providerName: String, url: URL, apiKey: String) {
        self.providerID = providerID
        self.providerName = providerName
        self.url = url
        self.apiKey = apiKey
    }
}

public enum GPTRoute: Equatable, Sendable {
    case signedOut
    case official(GPTOfficialLogin, providerID: String, providerName: String)
    case thirdParty(GPTThirdPartyQuery)
    case notice(GPTSnapshot)

    public var providerID: String? {
        switch self {
        case .signedOut:
            return nil
        case .official(_, let providerID, _):
            return providerID
        case .thirdParty(let query):
            return query.providerID
        case .notice(let snapshot):
            return snapshot.providerID
        }
    }
}

public struct GPTSessionReader: Sendable {
    public var paths: GPTSessionPaths
    public var now: @Sendable () -> Date

    public init(paths: GPTSessionPaths, now: @escaping @Sendable () -> Date = { Date() }) {
        self.paths = paths
        self.now = now
    }

    public func read() -> GPTRoute {
        if let row = CCSwitchCodexRow.load(database: paths.database) {
            return route(for: row)
        }
        guard let login = officialLogin() else { return .signedOut }
        return .official(login, providerID: "codex-official", providerName: "ChatGPT")
    }

    private func route(for row: CCSwitchCodexRow) -> GPTRoute {
        let draft = row.draft()
        switch GPTProviderConfig.decide(draft) {
        case .official:
            guard let login = officialLogin() else { return .signedOut }
            return .official(login, providerID: row.id, providerName: displayName(row.name))
        case .usageQueryDisabled:
            return .notice(noticeSnapshot(row: row, notice: .usageQueryDisabled))
        case .customScript:
            return .notice(noticeSnapshot(row: row, notice: .customScript))
        case .query(let url):
            guard let apiKey = row.apiKey, !apiKey.isEmpty else {
                return .notice(noticeSnapshot(row: row, notice: .usageQueryDisabled))
            }
            return .thirdParty(GPTThirdPartyQuery(
                providerID: row.id,
                providerName: displayName(row.name),
                url: url,
                apiKey: apiKey
            ))
        }
    }

    private func noticeSnapshot(row: CCSwitchCodexRow, notice: GPTNotice) -> GPTSnapshot {
        GPTSnapshot(
            providerID: row.id,
            providerName: displayName(row.name),
            windows: [],
            creditsText: nil,
            notice: notice,
            fetchedAt: now(),
            stale: false
        )
    }

    private func displayName(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "当前供应商" : trimmed
    }

    private func officialLogin() -> GPTOfficialLogin? {
        for url in [paths.codexAuth, paths.oauthAuth, paths.loginStash] {
            guard let data = try? Data(contentsOf: url), let login = GPTOfficialLogin.parse(data) else { continue }
            return login
        }
        return nil
    }
}

struct CCSwitchCodexRow {
    var id: String
    var name: String
    var settings: String
    var category: String?
    var meta: String
    var apiKey: String?

    func draft() -> GPTProviderDraft {
        let parsed = CCSwitchCodexJSON.provider(settings: settings, meta: meta)
        return GPTProviderDraft(
            id: id,
            name: name,
            category: category,
            hasAPIKey: apiKey?.isEmpty == false,
            config: parsed.config,
            usageEnabled: parsed.usageEnabled,
            usageBase: parsed.usageBase,
            usageCode: parsed.usageCode
        )
    }

    static func load(database: URL) -> CCSwitchCodexRow? {
        guard FileManager.default.fileExists(atPath: database.path) else { return nil }
        var db: OpaquePointer?
        guard sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        defer { sqlite3_close(db) }
        let sql = """
        SELECT id, name, settings_config, category, meta
        FROM providers
        WHERE app_type = 'codex' AND is_current = 1
        LIMIT 1
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        let settings = sqliteText(statement, 2)
        return CCSwitchCodexRow(
            id: sqliteText(statement, 0),
            name: sqliteText(statement, 1),
            settings: settings,
            category: sqliteOptionalText(statement, 3),
            meta: sqliteText(statement, 4),
            apiKey: CCSwitchCodexJSON.apiKey(settings: settings)
        )
    }
}

private func sqliteText(_ statement: OpaquePointer?, _ index: Int32) -> String {
    guard let raw = sqlite3_column_text(statement, index) else { return "" }
    return String(decodingCString: raw, as: UTF8.self)
}

private func sqliteOptionalText(_ statement: OpaquePointer?, _ index: Int32) -> String? {
    guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
    let text = sqliteText(statement, index)
    return text.isEmpty ? nil : text
}
