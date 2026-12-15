import CommonCrypto
import Foundation

/**
 * 模块：Antigravity 登录读取
 * 职责：先读桌面应用钥匙串，没有登录再读 IDE。明文只留在内存。
 * 边界：不写回桌面应用或 IDE，不把令牌放进快照。
 */
public enum AntigravityLoginSource: String, Codable, Sendable {
    case desktop
    case ide

    public var consoleLine: String {
        switch self {
        case .desktop:
            return "登录来自 Antigravity"
        case .ide:
            return "登录来自 Antigravity IDE"
        }
    }
}

/// 只留在内存里的登录材料。refresh token 用来向 Google 换新的 access token，不写回钥匙串。
public struct AntigravityCredential: Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiry: Date?

    public init(accessToken: String, refreshToken: String?, expiry: Date?) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiry = expiry
    }
}

public enum AntigravityLoginRead: Equatable, Sendable {
    case missing
    case sealed
    case token(AntigravityCredential, AntigravityLoginSource)

    /// 钥匙串没有可用登录时，仍可先问正在运行的桌面应用。
    public var needsHubBeforeCloud: Bool {
        switch self {
        case .missing, .sealed:
            return true
        case .token:
            return false
        }
    }
}

public enum AntigravitySessionResolver {
    /// 桌面应用已经有登录或钥匙串还没允许时，不再读 IDE。
    public static func resolve(desktop: AntigravityLoginRead, ide: () -> AntigravityLoginRead) -> AntigravityLoginRead {
        if case .missing = desktop {
            return ide()
        }
        return desktop
    }
}

public enum AntigravityDesktopToken {
    public static let prefix = "go-keyring-base64:"
    public static let keychainService = "gemini"
    public static let keychainAccount = "antigravity"

    /// 钥匙串里的值是 `go-keyring-base64:` 加一份 JSON。同时保留 refresh token 和到期时间，供内存中续期。
    public static func credential(from stored: String) -> AntigravityCredential? {
        guard stored.hasPrefix(prefix) else { return nil }
        let encoded = String(stored.dropFirst(prefix.count))
        guard let data = Data(base64Encoded: encoded),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = root["token"] as? [String: Any] else {
            return nil
        }
        return credential(fromToken: token)
    }

    public static func accessToken(from stored: String) -> String? {
        let access = credential(from: stored)?.accessToken ?? ""
        return access.isEmpty ? nil : access
    }

    static func credential(fromToken token: [String: Any]) -> AntigravityCredential? {
        let access = (token["access_token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let refresh = (token["refresh_token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let credential = AntigravityCredential(
            accessToken: access,
            refreshToken: refresh?.isEmpty == false ? refresh : nil,
            expiry: absoluteExpiry(token["expiry"]) ?? relativeExpiry(token["expires_in"]).map { Date().addingTimeInterval($0) }
        )
        guard !credential.accessToken.isEmpty || credential.refreshToken != nil else { return nil }
        return credential
    }

    /// `expiry` 是绝对时间。`expires_in` 是从读取时刻起的秒数。
    private static func absoluteExpiry(_ value: Any?) -> Date? {
        if let string = value as? String {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: string) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            return formatter.date(from: string)
        }
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            guard raw.isFinite else { return nil }
            if raw > 1_000_000_000_000 { return Date(timeIntervalSince1970: raw / 1000) }
            if raw > 1_000_000_000 { return Date(timeIntervalSince1970: raw) }
        }
        return nil
    }

    private static func relativeExpiry(_ value: Any?) -> TimeInterval? {
        if let number = value as? NSNumber {
            let raw = number.doubleValue
            return raw.isFinite && raw > 0 && raw < 1_000_000_000 ? raw : nil
        }
        if let string = value as? String, let raw = TimeInterval(string), raw > 0 { return raw }
        return nil
    }
}

public struct AntigravitySessionReader: Sendable {
    public var readDesktop: @Sendable () -> AntigravityLoginRead
    public var readIDE: @Sendable () -> AntigravityLoginRead

    public init(
        readDesktop: @escaping @Sendable () -> AntigravityLoginRead,
        readIDE: @escaping @Sendable () -> AntigravityLoginRead
    ) {
        self.readDesktop = readDesktop
        self.readIDE = readIDE
    }

    public func read() -> AntigravityLoginRead {
        AntigravitySessionResolver.resolve(desktop: readDesktop(), ide: readIDE)
    }
}

public enum AntigravityLiveSession {
    public static func reader() -> AntigravitySessionReader {
        AntigravitySessionReader(
            readDesktop: { desktop() },
            readIDE: { ide() }
        )
    }

    private static func desktop() -> AntigravityLoginRead {
        switch KeychainPassword.read(
            service: AntigravityDesktopToken.keychainService,
            account: AntigravityDesktopToken.keychainAccount
        ) {
        case .missing:
            return .missing
        case .denied:
            return .sealed
        case .value(let stored):
            guard let credential = AntigravityDesktopToken.credential(from: stored) else { return .missing }
            return .token(credential, .desktop)
        }
    }

    private static func ide() -> AntigravityLoginRead {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = home + "/Library/Application Support/Antigravity IDE/User/globalStorage/state.vscdb"
        guard FileManager.default.fileExists(atPath: path) else { return .missing }
        let key = #"secret://{"extensionId":"google.google-antigravity","key":"antigravity.authSync"}"#
        let escaped = key.replacingOccurrences(of: "'", with: "''")
        let sql = "SELECT value FROM ItemTable WHERE key = '\(escaped)' LIMIT 1;"
        guard let output = try? SQLite3CLI.query(databasePath: path, sql: sql),
              let payload = IDESecretBuffer.ciphertext(from: output) else {
            return .missing
        }
        switch KeychainPassword.read(service: "Antigravity IDE Safe Storage", account: "Antigravity IDE") {
        case .missing, .denied:
            return .sealed
        case .value(let password):
            guard let plain = ChromiumSafeStorage.openV10(payload, password: password),
                  let credential = credential(in: plain) else {
                return .sealed
            }
            return .token(credential, .ide)
        }
    }

    private static func credential(in plain: String) -> AntigravityCredential? {
        if let credential = AntigravityDesktopToken.credential(from: plain) { return credential }
        guard let data = plain.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) else {
            return nil
        }
        return firstCredential(in: root)
    }

    private static func firstCredential(in value: Any) -> AntigravityCredential? {
        if let dict = value as? [String: Any] {
            if dict["access_token"] != nil || dict["refresh_token"] != nil {
                if let credential = AntigravityDesktopToken.credential(fromToken: dict) { return credential }
            }
            for child in dict.values {
                if let found = firstCredential(in: child) { return found }
            }
        } else if let list = value as? [Any] {
            for child in list {
                if let found = firstCredential(in: child) { return found }
            }
        }
        return nil
    }
}

enum IDESecretBuffer {
    /// VS Code 把密文存成 `{"type":"Buffer","data":[...]}`。前三个字节是 `v10`。
    static func ciphertext(from stored: String) -> Data? {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let bytes = root["data"] as? [Int] else {
            return nil
        }
        let raw = Data(bytes.compactMap { UInt8(exactly: $0) })
        guard raw.starts(with: Data("v10".utf8)), raw.count > 3 else { return nil }
        return raw
    }
}

enum KeychainPassword {
    enum Result: Equatable {
        case missing
        case denied
        case value(String)
    }

    static func read(service: String, account: String) -> Result {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["find-generic-password", "-s", service, "-a", account, "-w"]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            return .denied
        }
        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errorText = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        process.waitUntilExit()
        if process.terminationStatus == 0 {
            let value = output.trimmingCharacters(in: .newlines)
            return value.isEmpty ? .missing : .value(value)
        }
        if errorText.localizedCaseInsensitiveContains("could not be found") || process.terminationStatus == 44 {
            return .missing
        }
        return .denied
    }
}

/// Chromium safeStorage：`v10` 之后是 AES-128-CBC。口令派生方式与 Cursor 的 Safe Storage 相同。
enum ChromiumSafeStorage {
    private static let salt = Data("saltysalt".utf8)
    private static let iterations: UInt32 = 1003

    static func openV10(_ blob: Data, password: String) -> String? {
        guard blob.starts(with: Data("v10".utf8)) else { return nil }
        guard let plain = decrypt(Data(blob.dropFirst(3)), password: password),
              let text = String(data: plain, encoding: .utf8) else {
            return nil
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func decrypt(_ cipher: Data, password: String) -> Data? {
        let passwordData = Data(password.utf8)
        var key = Data(count: kCCKeySizeAES128)
        let derived = key.withUnsafeMutableBytes { keyBytes in
            passwordData.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.baseAddress?.assumingMemoryBound(to: Int8.self),
                        passwordData.count,
                        saltBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                        iterations,
                        keyBytes.baseAddress?.assumingMemoryBound(to: UInt8.self),
                        kCCKeySizeAES128
                    )
                }
            }
        }
        guard derived == kCCSuccess else { return nil }
        let iv = Data(repeating: 0x20, count: kCCBlockSizeAES128)
        var output = Data(count: cipher.count + kCCBlockSizeAES128)
        var written = 0
        let status = output.withUnsafeMutableBytes { outputBytes in
            cipher.withUnsafeBytes { inputBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress,
                            kCCKeySizeAES128,
                            ivBytes.baseAddress,
                            inputBytes.baseAddress,
                            cipher.count,
                            outputBytes.baseAddress,
                            outputBytes.count,
                            &written
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return output.prefix(written)
    }
}
