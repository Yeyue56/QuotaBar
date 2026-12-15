# 安全说明

[English](#english)

QuotaBar 在本机读取 Cursor 与 Antigravity 的登录材料，并用这些材料向对应服务查询用量。仓库、CI 和应用包都不保存这些材料。

## 本机读取范围

- Cursor：`state.vscdb` 中的 access token、refresh token 和套餐用户标识。加密值只用登录钥匙串里的 `Cursor Safe Storage` 在内存中解开。服务器换发的新令牌才写回原来的键。
- Antigravity：登录钥匙串项 `gemini` / `antigravity`，否则读取 IDE 的 `state.vscdb`。桌面应用正在运行时，向 `127.0.0.1` 上的语言服务器读取配额。refresh token 只在内存中向 `oauth2.googleapis.com` 换一次 access token，不写回桌面应用或 IDE。
- OAuth 客户端标识从本机已安装的 Antigravity 二进制中发现，不写进源码。
- 模型 Tokens 来自本机对话数据库的只读扫描。

用量快照只保留百分比、Tokens、重置时间和登录来源，不保留令牌。

## 网络边界

Cursor 请求只发往 `api2.cursor.sh`、`cursor.com` 和 `www.cursor.com`。Antigravity 云端请求只发往 `daily-cloudcode-pa.googleapis.com`、`cloudcode-pa.googleapis.com` 和 `oauth2.googleapis.com`。自动重定向一律拒绝；只有当前允许的主机上的 HTTPS 重定向会再请求一次。明文 HTTP 只允许 `127.0.0.1` 与 `localhost`。`Info.plist` 不开启 `NSAllowsArbitraryLoads`。

源码不调用 `print`、`NSLog`、`debugPrint` 或 `dump`。错误值不携带响应正文。

## CI

拉取请求和 `main` 上的推送运行三项检查，检查环境没有钥匙串、登录数据库或真实令牌：

- `security`：`scripts/check-security.py` 扫描已跟踪文本，拒绝私钥、常见令牌格式、完整的 Google OAuth 客户端凭据、源码日志调用、非回环明文 HTTP，以及 `NSAllowsArbitraryLoads`
- `test`：`swift test`
- `package`：`scripts/package-app.sh` 生成未签名、未公证的应用包，并核对其标识。产物作为短期工件上传，不是正式发布

发现 `GOCSPX-` 前缀或 `.apps.googleusercontent.com` 后缀本身并不失败。这两段用于在本机二进制中定位客户端参数。完整的客户端标识或密钥会出现在扫描结果中并导致失败。

## 报告漏洞

不要在公开 Issue 或拉取请求中粘贴令牌、钥匙串导出、请求头或对话数据库。请使用 [GitHub Security Advisories](https://github.com/Yeyue56/QuotaBar/security/advisories/new)。

## English

QuotaBar reads Cursor and Antigravity login material on the local Mac and uses it only to query quota. The repository, CI, and the app bundle do not store that material.

Cursor tokens come from `state.vscdb`. Encrypted values are unwrapped in memory with the login keychain item `Cursor Safe Storage`. A replacement token is written back only when the server issues one. Antigravity login comes from the keychain item `gemini` / `antigravity`, or from the IDE database when that item is absent. While the desktop app is running, quota is read from its language server on `127.0.0.1`. A refresh token is exchanged once in memory at `oauth2.googleapis.com` and is not written back. OAuth client parameters are discovered from the installed Antigravity binary and are not stored in source. Quota snapshots keep percentages, token counts, reset times, and the login source. They do not keep tokens.

Cursor requests go only to `api2.cursor.sh`, `cursor.com`, and `www.cursor.com`. Antigravity cloud requests go only to `daily-cloudcode-pa.googleapis.com`, `cloudcode-pa.googleapis.com`, and `oauth2.googleapis.com`. Automatic redirects are refused. An HTTPS redirect is retried once only on the host just requested. Cleartext HTTP is limited to `127.0.0.1` and `localhost`. `NSAllowsArbitraryLoads` stays off. Application source does not call `print`, `NSLog`, `debugPrint`, or `dump`.

CI runs `security`, `test`, and `package` without a keychain, login database, or live token. The package job produces an unsigned, unnotarized bundle and uploads it as a short-lived artifact, not a release. The literal prefix `GOCSPX-` and the suffix `.apps.googleusercontent.com` are allowed because the app uses them to locate client parameters inside the local binary. A complete client id or secret fails the scan.

Report a vulnerability through [GitHub Security Advisories](https://github.com/Yeyue56/QuotaBar/security/advisories/new). Do not paste tokens, keychain exports, request headers, or conversation databases into a public issue or pull request.
