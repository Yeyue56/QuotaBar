# 安全说明

[English](#english)

QuotaBar 在本机读取 Cursor、Antigravity 与 GPT 的登录材料，并用这些材料向对应服务查询用量。仓库、CI 和应用包都不保存这些材料。

## 本机读取范围

- Cursor：`state.vscdb` 中的 access token、refresh token 和套餐用户标识。加密值只用登录钥匙串里的 `Cursor Safe Storage` 在内存中解开。服务器换发的新令牌才写回原来的键。
- Antigravity：登录钥匙串项 `gemini` / `antigravity`，否则读取 IDE 的 `state.vscdb`。桌面应用正在运行时，向 `127.0.0.1` 上的语言服务器读取配额。refresh token 只在内存中向 `oauth2.googleapis.com` 换一次 access token，不写回桌面应用或 IDE。
- OAuth 客户端标识从本机已安装的 Antigravity 二进制中发现，不写进源码。
- 模型 Tokens 来自本机对话数据库的只读扫描。
- GPT：只读 `~/.cc-switch/cc-switch.db` 里当前的 Codex 供应商，以及 `~/.codex/auth.json`、`~/.cc-switch/codex_oauth_auth.json`、`~/.cc-switch/codex-login-stash.json`。不写回这些文件，不执行用量脚本。

用量快照只保留百分比、Tokens、重置时间、登录来源、供应商名称和提示，不保留令牌或 API Key。界面偏好只保存在本机 `UserDefaults` 的 `quotabar.language`（语言代码）、`quotabar.percentMode`（`used` 或 `remaining`）与 `quotabar.hiddenMenuBarItems`（隐藏卡片标识数组）。

## 网络边界

Cursor 请求只发往 `api2.cursor.sh`、`cursor.com` 和 `www.cursor.com`。Antigravity 云端请求只发往 `daily-cloudcode-pa.googleapis.com`、`cloudcode-pa.googleapis.com` 和 `oauth2.googleapis.com`。GPT 官方用量只请求 `https://chatgpt.com/backend-api/wham/usage`。第三方用量只请求当前供应商自己的 HTTPS 主机。自动重定向一律拒绝；只有当前允许的主机上的 HTTPS 重定向会再请求一次。明文 HTTP 只允许 `127.0.0.1` 与 `localhost`。`Info.plist` 不开启 `NSAllowsArbitraryLoads`。

源码不调用 `print`、`NSLog`、`debugPrint` 或 `dump`。错误值不携带响应正文。

## CI

每个分支的每次推送，以及每个拉取请求，都运行 `security` 和 `test`。检查环境没有钥匙串、登录数据库或真实令牌。单次作业最长 6 小时，这是 GitHub 托管运行器的上限。合并进 `main` 且这两项通过后，才运行 `package`：

- `security`：`scripts/check-security.py` 扫描已跟踪文本，拒绝私钥、常见令牌格式、完整的 Google OAuth 客户端凭据、源码日志调用、非回环明文 HTTP，以及 `NSAllowsArbitraryLoads`
- `test`：`swift test`，覆盖当前测试目标里的全部用例
- `package`：只在 `main` 上运行。`scripts/package-app.sh` 生成应用包，并对整个包做 ad-hoc 签名，封存 `Info.plist` 和资源。这个签名不是 Developer ID，也没有公证。产物作为保留 90 天的工件上传，不是正式发布。Actions 工件不能永久保留；可长期下载的安装包仍是 Release

标签 `vX.Y.Z`，或对一个已经存在于 `main` 的同名标签手动重跑，会触发 Release 工作流。`gate` 作业只有 `contents: read`：它先用 `main` 上的脚本确认标签提交是 `main` 的祖先，然后才检出该提交并执行扫描、测试和打包。`publish` 作业才有 `contents: write`，并且只运行 `main` 上的发布脚本，把 `gate` 交出的应用包交给官方 `gh`。这一步把该作业自带的令牌赋给 `GH_TOKEN`，不另建令牌，也不把令牌写进日志。不使用第三方发布 Action，也不读取钥匙串。发布说明是固定模板加 SHA-256，不收录提交说明。文件上传后会再下载核对哈希，一致才把草稿改为公开。已经公开的 Release 不会被替换。低于当前 Latest 的版本不会被标成 Latest。打包时对整个应用包做 ad-hoc 签名，并要求签名校验通过。这种签名不能代替 Developer ID 或公证。

发现 `GOCSPX-` 前缀或 `.apps.googleusercontent.com` 后缀本身并不失败。这两段用于在本机二进制中定位客户端参数。完整的客户端标识或密钥会出现在扫描结果中并导致失败。

## 报告漏洞

不要在公开 Issue 或拉取请求中粘贴令牌、钥匙串导出、请求头或对话数据库。请使用 [GitHub Security Advisories](https://github.com/Yeyue56/QuotaBar/security/advisories/new)。

## English

QuotaBar reads Cursor, Antigravity, and GPT login material on the local Mac and uses it only to query quota. The repository, CI, and the app bundle do not store that material.

Cursor tokens come from `state.vscdb`. Encrypted values are unwrapped in memory with the login keychain item `Cursor Safe Storage`. A replacement token is written back only when the server issues one. Antigravity login comes from the keychain item `gemini` / `antigravity`, or from the IDE database when that item is absent. While the desktop app is running, quota is read from its language server on `127.0.0.1`. A refresh token is exchanged once in memory at `oauth2.googleapis.com` and is not written back. OAuth client parameters are discovered from the installed Antigravity binary and are not stored in source. GPT reads the current Codex provider from `~/.cc-switch/cc-switch.db` and, when that provider is an official login, reads `~/.codex/auth.json`, `~/.cc-switch/codex_oauth_auth.json`, or `~/.cc-switch/codex-login-stash.json`. Those files are not written back, and usage scripts are not executed. Quota snapshots keep percentages, token counts, reset times, the login source, the provider name, and a notice. They do not keep tokens or API keys. Interface preferences are stored only in local `UserDefaults` under `quotabar.language` (a language code), `quotabar.percentMode` (`used` or `remaining`), and `quotabar.hiddenMenuBarItems` (an array of hidden card identifiers).

Cursor requests go only to `api2.cursor.sh`, `cursor.com`, and `www.cursor.com`. Antigravity cloud requests go only to `daily-cloudcode-pa.googleapis.com`, `cloudcode-pa.googleapis.com`, and `oauth2.googleapis.com`. Official GPT usage is requested only from `https://chatgpt.com/backend-api/wham/usage`. A third-party usage request goes only to that provider’s own HTTPS host. Automatic redirects are refused. An HTTPS redirect is retried once only on the host just requested. Cleartext HTTP is limited to `127.0.0.1` and `localhost`. `NSAllowsArbitraryLoads` stays off. Application source does not call `print`, `NSLog`, `debugPrint`, or `dump`.

Every branch push and every pull request runs `security` and `test` without a keychain, login database, or live token. A job can run for up to six hours, which is the GitHub-hosted runner limit. The `package` job runs only on `main`, after those checks pass. It produces a bundle, ad-hoc signs the whole bundle so that `Info.plist` and resources are sealed, and uploads it as an artifact kept for 90 days, not as a release. That signature is not a Developer ID signature, and the app is not notarized. Actions artifacts cannot be kept forever; the durable installer remains the Release. A `vX.Y.Z` tag, or a manual rerun for a tag already on `main`, starts the Release workflow. The `gate` job has `contents: read` only. It uses the script on `main` to require that the tagged commit is an ancestor of `main` before checking out that commit, then runs the scan, tests, and packaging. The `publish` job is the one with `contents: write`. It runs the publisher from `main` and gives the app built by `gate` to the official `gh` command. The workflow does not use a third-party release action and does not read the keychain. Release notes are a fixed template plus the SHA-256. Commit messages are not copied. The uploaded files are downloaded and hashed again, and the draft is published only when the hashes match. A published release is not replaced. A version older than the current Latest is not marked Latest. Packaging ad-hoc signs the whole app bundle and requires the signature check to pass. That signature is not a Developer ID signature and is not notarization.

The literal prefix `GOCSPX-` and the suffix `.apps.googleusercontent.com` are allowed because the app uses them to locate client parameters inside the local binary. A complete client id or secret fails the scan.

Report a vulnerability through [GitHub Security Advisories](https://github.com/Yeyue56/QuotaBar/security/advisories/new). Do not paste tokens, keychain exports, request headers, or conversation databases into a public issue or pull request.
