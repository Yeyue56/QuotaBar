# 安全说明

[English](#english)

QuotaBar 在本机读取 Cursor、Antigravity 与 GPT 的登录材料，并用这些材料向对应服务查询用量。仓库、CI 和应用包都不保存这些材料。

## 本机读取范围

- Cursor：`state.vscdb` 中的 access token、refresh token 和套餐用户标识。加密值只用登录钥匙串里的 `Cursor Safe Storage` 在内存中解开。服务器换发的新令牌才写回原来的键。
- Antigravity：登录钥匙串项 `gemini` / `antigravity`，否则读取 IDE 的 `state.vscdb`。桌面应用正在运行时，向 `127.0.0.1` 上的语言服务器读取配额。refresh token 只在内存中向 `oauth2.googleapis.com` 换一次 access token，不写回桌面应用或 IDE。
- OAuth 客户端标识从本机已安装的 Antigravity 二进制中发现，不写进源码。
- 模型 Tokens 来自本机对话数据库的只读扫描；内存中按主库与 `-wal` 的修改时间和大小做增量指纹缓存（`AntigravityLocalCache`），跳过未变更文件且不写回磁盘。
- GPT：只读 `~/.cc-switch/cc-switch.db` 里当前的 Codex 供应商，以及 `~/.codex/auth.json`、`~/.cc-switch/codex_oauth_auth.json`、`~/.cc-switch/codex-login-stash.json`。不写回这些文件，不执行用量脚本。

## 本机存储、导出与系统接口

- 用量快照只保留百分比、Tokens、重置时间、登录来源、供应商名称和提示，不保留任何令牌、API Key、Cookie、OAuth 密钥或脚本。
- 本机偏好与统计仅保存在 `UserDefaults` 中：
  - `quotabar.language`：界面语言代码（`zh-Hans`、`zh-Hant`、`en` 或 `ja`）
  - `quotabar.percentMode`：主额度展示模式（`used` 或 `remaining`）
  - `quotabar.hiddenMenuBarItems`：已从状态栏隐藏的卡片标识数组
  - `quotabar.menuBarScope`：菜单栏展示范围（`singleVendor` 或 `allVendors`）
  - `quotabar.menuBarStyle`：状态栏视觉样式（`monochrome`、`tinted` 或 `microBar`）
  - `quotabar.refreshInterval`：后台刷新间隔秒数（`15`、`30`、`60` 或 `300`）
  - `quotabar.autoFollowIDE`：单厂商模式下是否跟随前台应用自动切换
  - `quotabar.statusExportEnabled`：是否启用本机脱敏状态 JSON 导出（默认关闭）
  - `quotabar.alertSettings`：配额阈值、自动回血与登录失效提醒开关设置
  - `quotabar.recoveryWatches`：用户手动订阅单次回血通知的池标识数组
  - `quotabar.burnHistory`：各池无凭据滚动采样历史（最多 6 小时 / 180 条）与近 14 天每日峰值 Tokens，用于速率预测与近 7 天趋势
- 可选的脱敏状态导出（默认关闭）开启后，仅在刷新时以原子方式写入本机 `~/.cache/quotabar/status.json`，输出版本号、时间戳、当前厂商与模式、百分比、Tokens 计数、重置时间、登录来源、供应商显示名与状态枚举，绝不包含凭据、令牌、API Key、Cookie、请求头、本机路径、查询地址或脚本。控制台「复制脱敏诊断报告」遵循同样的脱敏边界。
- 活跃应用自动跟随仅监听 `NSWorkspace.didActivateApplicationNotification` 并读取前台应用的 `bundleIdentifier`，不请求辅助功能（Accessibility）权限，不读取窗口标题、键盘输入或系统进程列表。息屏、锁屏、唤醒与低电量降频仅监听本地 `NSWorkspace` 与 `ProcessInfo` 系统通知。
- 开机自动启动仅调用 macOS 原生 `SMAppService.mainApp`，不改写 `LaunchAgents` 配置文件。配额提醒仅在 `.app` 包运行时按需通过 `UNUserNotificationCenter` 投递本地通知。

## 网络边界

网络白名单保持不变：Cursor 请求只发往 `api2.cursor.sh`、`cursor.com` 和 `www.cursor.com`。Antigravity 云端请求只发往 `daily-cloudcode-pa.googleapis.com`、`cloudcode-pa.googleapis.com` 和 `oauth2.googleapis.com`。GPT 官方用量只请求 `https://chatgpt.com/backend-api/wham/usage`。第三方用量只请求当前供应商自己的 HTTPS 主机。自动重定向一律拒绝；只有当前允许的主机上的 HTTPS 重定向会再请求一次。明文 HTTP 只允许 `127.0.0.1` 与 `localhost`。`Info.plist` 不开启 `NSAllowsArbitraryLoads`。所有本机偏好、滚动历史、脱敏 JSON 导出与诊断报告均不发往网络，也绝不持久化或导出任何凭据、令牌、API Key 或脚本。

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

Cursor tokens come from `state.vscdb`. Encrypted values are unwrapped in memory with the login keychain item `Cursor Safe Storage`. A replacement token is written back only when the server issues one. Antigravity login comes from the keychain item `gemini` / `antigravity`, or from the IDE database when that item is absent. While the desktop app is running, quota is read from its language server on `127.0.0.1`. A refresh token is exchanged once in memory at `oauth2.googleapis.com` and is not written back. OAuth client parameters are discovered from the installed Antigravity binary and are not stored in source. Local conversation databases are scanned read-only, with an in-memory incremental cache (`AntigravityLocalCache`) keyed by `.db` and `-wal` modification times and sizes so unchanged files are skipped without writing to disk. GPT reads the current Codex provider from `~/.cc-switch/cc-switch.db` and, when that provider is an official login, reads `~/.codex/auth.json`, `~/.cc-switch/codex_oauth_auth.json`, or `~/.cc-switch/codex-login-stash.json`. Those files are not written back, and usage scripts are not executed.

Quota snapshots keep only percentages, token counts, reset times, the login source, the provider name, and a notice. They never persist or export credentials, tokens, API keys, cookies, OAuth secrets, or scripts. Local preferences and credential-free usage history are stored only in `UserDefaults`:

- `quotabar.language`: interface language code (`zh-Hans`, `zh-Hant`, `en`, or `ja`)
- `quotabar.percentMode`: main quota percentage mode (`used` or `remaining`)
- `quotabar.hiddenMenuBarItems`: array of hidden menu-bar card identifiers
- `quotabar.menuBarScope`: menu-bar display scope (`singleVendor` or `allVendors`)
- `quotabar.menuBarStyle`: menu-bar visual style (`monochrome`, `tinted`, or `microBar`)
- `quotabar.refreshInterval`: background refresh interval in seconds (`15`, `30`, `60`, or `300`)
- `quotabar.autoFollowIDE`: whether single-vendor mode follows the foreground app automatically
- `quotabar.statusExportEnabled`: whether optional redacted status JSON export is enabled (off by default)
- `quotabar.alertSettings`: quota threshold, automatic recovery, and login-expired alert settings
- `quotabar.recoveryWatches`: array of pool identifiers armed for a one-shot recovery notification
- `quotabar.burnHistory`: credential-free rolling samples (up to 6 hours / 180 points per pool) and 14-day daily peak token totals for burn-rate ETA and 7-day trends

When enabled, the optional status export atomically writes redacted JSON to `~/.cache/quotabar/status.json` locally on refresh—containing only schema version, timestamp, active vendor/mode, percentages, token counts, reset times, login source, provider display name, and status/notice enums, with zero credentials, tokens, API keys, cookies, headers, local paths, query URLs, or scripts. Copying a redacted Markdown diagnostic report follows the exact same redaction boundary. Active-app auto-follow observes only `NSWorkspace.didActivateApplicationNotification` and reads the foreground application’s `bundleIdentifier`—requiring zero Accessibility permissions and never inspecting window titles, keystrokes, or process lists. Screen sleep/wake, session lock/unlock, and Low Power Mode awareness rely strictly on local `NSWorkspace` and `ProcessInfo` notifications. Launch at Login uses macOS’s native `SMAppService.mainApp` API without modifying `LaunchAgents` plists. Quota notifications are delivered locally via `UNUserNotificationCenter` only when running from an `.app` bundle.

Network allowlists remain unchanged: Cursor requests go only to `api2.cursor.sh`, `cursor.com`, and `www.cursor.com`. Antigravity cloud requests go only to `daily-cloudcode-pa.googleapis.com`, `cloudcode-pa.googleapis.com`, and `oauth2.googleapis.com`. Official GPT usage is requested only from `https://chatgpt.com/backend-api/wham/usage`. A third-party usage request goes only to that provider’s own HTTPS host. Automatic redirects are refused. An HTTPS redirect is retried once only on the host just requested. Cleartext HTTP is limited to `127.0.0.1` and `localhost`. `NSAllowsArbitraryLoads` stays off. Application source does not call `print`, `NSLog`, `debugPrint`, or `dump`. Local preferences, burn history, redacted JSON exports, and diagnostic reports never leave the machine and never contain credentials, tokens, API keys, or scripts.

Every branch push and every pull request runs `security` and `test` without a keychain, login database, or live token. A job can run for up to six hours, which is the GitHub-hosted runner limit. The `package` job runs only on `main`, after those checks pass. It produces a bundle, ad-hoc signs the whole bundle so that `Info.plist` and resources are sealed, and uploads it as an artifact kept for 90 days, not as a release. That signature is not a Developer ID signature, and the app is not notarized. Actions artifacts cannot be kept forever; the durable installer remains the Release. A `vX.Y.Z` tag, or a manual rerun for a tag already on `main`, starts the Release workflow. The `gate` job has `contents: read` only. It uses the script on `main` to require that the tagged commit is an ancestor of `main` before checking out that commit, then runs the scan, tests, and packaging. The `publish` job is the one with `contents: write`. It runs the publisher from `main` and gives the app built by `gate` to the official `gh` command. The workflow does not use a third-party release action and does not read the keychain. Release notes are a fixed template plus the SHA-256. Commit messages are not copied. The uploaded files are downloaded and hashed again, and the draft is published only when the hashes match. A published release is not replaced. A version older than the current Latest is not marked Latest. Packaging ad-hoc signs the whole app bundle and requires the signature check to pass. That signature is not a Developer ID signature and is not notarization.

The literal prefix `GOCSPX-` and the suffix `.apps.googleusercontent.com` are allowed because the app uses them to locate client parameters inside the local binary. A complete client id or secret fails the scan.

Report a vulnerability through [GitHub Security Advisories](https://github.com/Yeyue56/QuotaBar/security/advisories/new). Do not paste tokens, keychain exports, request headers, or conversation databases into a public issue or pull request.
