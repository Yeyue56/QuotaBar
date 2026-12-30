# QuotaBar

[中文](README.md)

A macOS menu bar app. By default the menu bar shows only the usage items for the active vendor, and can optionally switch to cross-vendor mode (displaying enabled items across all ready vendors simultaneously) or enable active-app auto-follow in single-vendor mode to switch automatically when activating Cursor, Antigravity, or a supported terminal. Hover an item to open its preview, or right-click any menu-bar item to open a native context menu (vendor switch with inline summaries, cross-vendor mode, used/remaining toggle, status-bar style, refresh interval, Launch at Login, Refresh, Open Console, and Quit). When the panel shows an update time, the settings icon sits on the right of that line. When it does not, the icon sits at the card’s top-right. Clicking it opens the console. The shared console header switches between Cursor, Antigravity, and GPT, includes a language button, a preferences gear button, and Refresh on the top row, provides a shared percentage display toggle for all three vendors, and supports `⌘Q`, `⌘W`, `⌘R`, `⌘M`, and `⌘1`/`⌘2`/`⌘3` keyboard shortcuts. The language button opens its list below itself, offering 简体中文, 繁體中文, English, and 日本語. The choice is remembered. With no saved choice, the app follows the system language: Traditional Chinese for zh-Hant, zh-TW, zh-HK, and zh-MO; Simplified Chinese for other Chinese; Japanese or English for those systems; Simplified Chinese otherwise. The percentage toggle switches between used percentage (default) and remaining percentage and persists the selection. Switching once immediately updates the main quota percentages, progress bars, color scales, and captions across the menu bar, hover panels, and console for Cursor, Antigravity, and GPT, while keeping consumption breakdown ratios such as model usage distribution and today’s token share unchanged. Refresh re-checks the local login session and usage immediately. Cursor is the default vendor. Menu-bar abbreviations, product names, and usage numbers do not change with the language. Quoted interface sentences below are the Simplified Chinese wording. The top line of each usage item is the abbreviation, and the bottom line is the main quota percentage. Percentages whose absolute value is at least 10 keep one decimal place; smaller values keep two.

## GPT and Claude

The maintainer does not currently have a GPT or Claude subscription, so those two adaptations have not been checked against a live plan. Developers who have either subscription are welcome to help make that behavior more complete.

GPT is the GPT section in the console. It covers official Codex usage and a Codex provider in CC Switch. Claude is Claude & GPT in Antigravity. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Download

Installers are attached to [Releases](https://github.com/Yeyue56/QuotaBar/releases). Cloning the repository is not required. Pushing a `vX.Y.Z` tag that matches `CFBundleShortVersionString` in `Support/Info.plist` builds that commit and uploads `QuotaBar-X.Y.Z-<architecture>.zip` together with a `.sha256` file of the same name. The tagged commit must already be on `main`.

The source version is 0.6.0 (see [CHANGELOG.md](CHANGELOG.md)). The release to download is [v0.6.0](https://github.com/Yeyue56/QuotaBar/releases/tag/v0.6.0), asset `QuotaBar-0.6.0-arm64.zip`.

Unzip the download to get the app bundle (`QuotaBar.app` when built from source). A published build has no Developer ID signature and is not notarized by Apple. The first time you open it, Control-click the app in Finder and choose Open. On macOS 26 or later, allow QuotaBar under System Settings → Menu Bar. The app does not appear in the Dock. Cursor must be installed and signed in before its usage can be shown. Antigravity usage reads the Antigravity desktop app login first, and the Antigravity IDE login when the desktop app is not signed in. GPT usage needs a local Codex login, or a Codex provider enabled in CC Switch.

## Interface

With Cursor selected, CM, OM, and GB appear from left to right. The menu-bar percentage is the current period’s main quota percentage (used by default, or remaining when switched in the console header).

![CM, OM, and GB in the menu bar](docs/screenshots/menu-bar.png)

The shared console header shows the sync time, the language button, the preferences gear button, and Refresh at the top, followed by the segmented control for Cursor, Antigravity, and GPT and the shared percentage display toggle (used / remaining). Clicking the gear button opens a compact preferences popover consolidating menu-bar mode (Active Vendor / All Ready Vendors), Follow Active App, status-bar style (Monochrome / Severity Tint / Tint & Micro Bar), refresh interval (15s / 30s / 60s / 5m), usage threshold and automatic recovery alerts, redacted `~/.cache/quotabar/status.json` export, one-click copy of a redacted Markdown diagnostic report, Launch at Login (`SMAppService.mainApp`), and Quit. Each usage card inside every vendor also includes a native mini switch at its top-right corner (on by default) to control whether that item appears in the menu bar while keeping the card readable in the console; if every visible card is switched off, the menu bar collapses to a single compact gauge icon that reopens the console on click. When a card or hover panel represents an exhausted quota, a bell button also appears on the card header or panel footer to arm a one-shot recovery notification when that pool resets. Cursor mode starts with three tiles—period tokens, today’s tokens, and the plan cycle—followed by a collapsible 7-Day Trend daily tokens bar chart card. At one day or more, the cycle shows days and hours. Below one day, it shows hours and minutes, followed by “后过期”. When the period has ended, the tile is “套餐已过期”. With no cycle end, the tile is “—”.

![Cursor console](docs/screenshots/cursor-console.png)

![Console preferences popover](docs/screenshots/console-preferences.png)

Each pool card puts the period main quota percentage (“本期已用额度” by default, or “本期剩余额度” when switched as shown) and its bar—marked with a current-time pacing hairline tick and backed by a credential-free rolling local history showing pace status, window elapsed/remaining reference, and recent 1-hour delta or cap ETA (with instant hover explanation on both the bar and pace label)—on the left, and the period tokens on the right. Under the bar, the left side is today’s share of the period tokens and the right side is today’s tokens. Below that is the model distribution with a zero-extra-request Period / Today toggle and the model count. Each row has a color dot, the model name, a share bar, the share, and the tokens. A name that does not fit is truncated. Hovering it shows the full name; when token breakdown data is available, hovering the `ⓘ` badge or stats area on a model row instantly displays input, output, and cache-read tokens together with the cache hit rate. The share and the token count stay in separate columns, including when the share is `100.0%`.

![Full model name on hover in the console](docs/screenshots/model-name-tooltip.png)

Hovering CM opens the same Cursor Models figures. The time until the plan ends is on the right of the title, using the same countdown as the console’s plan-cycle tile. The card matches the CM card in the console. The bottom line is the last update time.

![Cursor Models panel](docs/screenshots/cursor-models.png)

Hovering OM opens Other Models. The layout matches CM. A model is classified as CM when its name, compared case-insensitively, contains `composer`, `grok`, or `cursor`, equals `auto`, or starts with `auto-`. Every other model is OM. The Claude and Gemini rows in the figure are therefore OM.

![Other Models panel](docs/screenshots/other-models.png)

Hovering GB opens Grok Bot. The time until the next reset is on the right of the title. At one day or more, it shows days and hours. Below one day, it shows hours and minutes, followed by “后重置”. The card shows the main quota percentage (used or remaining) and a bar. It has no model rows.

![Grok Bot panel](docs/screenshots/grok-bot.png)

With Antigravity selected, GM and CGM appear from left to right. The menu-bar percentage is the 5-hour window’s main quota percentage (used by default, or remaining when switched).

![GM and CGM in the menu bar](docs/screenshots/menu-bar-antigravity.png)

The console again starts with three tiles, followed by a collapsible 7-Day Trend daily tokens bar chart card (hovering a day bar shows the exact date and token count). Period tokens are the local conversation tokens inside the current weekly window of GM and CGM combined. Today’s tokens are the part of that total from local midnight onward. The plan cycle is the weekly quota reset, followed by “后重置”. When the two weekly resets are less than one hour apart, the earlier one is shown. A gap of one hour or more splits GM and CGM onto two aligned rows inside the tile so neither truncates. The status pill names whether the login came from the desktop app or the IDE, and includes the update time.

![Antigravity console](docs/screenshots/antigravity-console.png)

A GM or CGM card first shows the 5-hour main quota percentage (“5 小时已用” by default, or “5 小时剩余” when switched as shown), its pacing-marked bar and burn-rate caption, and the weekly tokens, then the 5-hour remainder and reset, then the weekly remainder and reset. When the 5-hour window is still full and has no reset time, the reset position says “未开始计时”. Below that, “本周模型用量” with a Period / Today toggle lists each model that has usage, its share of that pool’s tokens, the token count, and an on-hover input/output/cache-read breakdown with cache hit rate. Models without usage are omitted. A model whose name contains `gemini`, ignoring case, goes to GM. Every other model goes to CGM. A window is classified by the duration or name in the response. The time remaining until reset is not used to guess the window.

Hovering GM or CGM uses the same figures as the matching console card. The login source is on the right of the title, and the footer shows the update time alongside the console settings icon. The app only reads that login. It does not write tokens back to the desktop app or the IDE. The pinned console footer reminds you that hovering a menu-bar item previews that pool on the left and displays the app version (`vX.Y.Z`, with the full build number on hover) on the right.

![Gemini Models panel with pacing tooltip](docs/screenshots/antigravity-gm.png)

![Claude and GPT panel](docs/screenshots/antigravity-cgm.png)

With GPT selected, the menu bar shows each enabled window card for the current provider (such as `5H` and `WK` for official Codex, each individually toggleable from its console card). When a window has a percentage, the bottom line follows the shared percentage mode (used by default, or remaining when switched), updating the window card’s main percentage, bar, and color scale in both the hover panel and console. A balance-only response continues to show the balance on the bottom line, with third-party balances kept to two decimal places. When the current CC Switch Codex provider has not enabled usage query, the menu item shows “—” and the console says to turn on “配置用量查询” before remaining quota can appear. After the user switches providers, the menu bar and console show the new provider.

## Requirements

- macOS 14 or later
- Apple silicon
- Cursor installed and signed in on this Mac when viewing Cursor
- Antigravity desktop app or Antigravity IDE signed in when viewing Antigravity
- Codex signed in, or a Codex provider enabled in CC Switch, when viewing GPT

## Build and run

Building from source requires the Swift 6 toolchain.

```bash
python3 scripts/check-security.py
swift test
scripts/package-app.sh
open QuotaBar.app
```

`scripts/package-app.sh` writes `QuotaBar.app` at the repository root and ad-hoc signs the whole bundle. The executable is `QuotaBar.app/Contents/MacOS/QuotaBarApp`. The bundle is built for the architecture of the machine running the script. The repository does not store the app bundle or zip.

Every push to every branch, and every pull request, runs the credential scan and `swift test`. Those checks have no keychain and no live login. The app is packaged only after a push to `main` passes both checks. That package is ad-hoc signed as a whole, has no Developer ID signature, is kept for 90 days as an Actions artifact, and is not attached to a Release. A job can run for up to six hours, which is the GitHub-hosted runner limit. A `vX.Y.Z` tag runs the release workflow that publishes the installer. See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md), [docs/conventions.md](docs/conventions.md), and [SECURITY.md](SECURITY.md).

## Data source

The app opens this file read-only:

`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`

It reads `cursorAuth/accessToken`, `cursorAuth/refreshToken`, and the plan user id `cursorAuth/stripeMembershipAuthId` from `ItemTable`. Starting with Cursor 3.27, the access token and refresh token are stored with the `cursor-safe-storage:v1:` prefix. The app decrypts them in memory with the login-keychain item `Cursor Safe Storage` / `Cursor Key`. The password macOS asks for is the login keychain password: this Mac’s login password. If that login password was changed later, the keychain may still use the previous one. The password stays in memory for the current launch, so the prompt appears once per launch. Choosing Always Allow skips the question on later launches. Decrypted values remain in memory. The database, snapshot, logs, and repository do not store that plaintext. When the server issues a replacement token, the new value is written back to the original two keys.

When `api2.cursor.sh` rejects that access token, the app sends the plan user id and access token as a `WorkosCursorSessionToken` cookie to `https://cursor.com/api/dashboard/get-current-period-usage`. If the dashboard also rejects the session, the app exchanges the refresh token at `https://api2.cursor.sh/oauth/token` and writes the new tokens back to those same keys. Usage requests go only to `api2.cursor.sh`, `cursor.com`, and `www.cursor.com`. Automatic redirects are refused; an HTTPS redirect is retried once only when the new host is one of those three.

Usage comes from these `api2.cursor.sh` calls:

- `DashboardService/GetCurrentPeriodUsage`: `autoPercentUsed`, `apiPercentUsed`, and `billingCycleEnd`
- `DashboardService/GetPlanInfo`: `planInfo.billingCycleEnd` when the period-usage call is rejected
- `DashboardService/GetAggregatedUsageEvents`: period and today model tokens plus `input / output / cacheWrite / cacheRead` token breakdowns (reused directly for the Period / Today toggle and hover cache hit rate with zero extra requests)
- `DashboardService/GetSandUsageStatus`: Grok Bot `usagePercent` and `nextResetTimestampUtc`

When `api2.cursor.sh` rejects the access token, the same period usage is read from `cursor.com` at `api/dashboard/get-current-period-usage`. The fields match the period-usage call above.

These endpoints have no public compatibility guarantee. When the reset timestamp is absent, the interface shows “重置时间未知” and does not infer a 7-day period from the cycle start.

When the Antigravity desktop app is running, QuotaBar first reads `RetrieveUserQuotaSummary` from the language server on the local loopback address, the same quota the desktop app shows. When that server does not respond, it reads the login keychain item `gemini` / `antigravity`. When that item is absent, it reads Antigravity IDE’s `state.vscdb`. The token stays in memory. When the access token is near expiry or is rejected, the same login’s refresh token is exchanged once at `oauth2.googleapis.com` for a new access token. That new token is not written back to the desktop app or the IDE. Usage requests identify themselves as `antigravity/hub`. Without that identity the summary omits Gemini Models. Requests go first to `retrieveUserQuotaSummary` on `daily-cloudcode-pa.googleapis.com`. When that host has no classifiable window or the request fails, the app asks `cloudcode-pa.googleapis.com`. When a response has no classifiable 5-hour or weekly window, the app requests `fetchQuotaStatus` once on that same host. After a summary is read, the app requests `fetchAvailableModels` once and reads local `~/.gemini/antigravity*/conversations/*.db` files in read-only mode to fill each used model’s period and today token counts, share, token breakdown, and 7-day daily totals for GM and CGM. Scans use an in-memory incremental cache keyed by `.db` and `-wal` modification times and sizes so unchanged databases are skipped without writing to disk. Automatic redirects are refused. An HTTPS redirect is retried once only when the new host is the host just requested. The sign-in rejection is shown only after both hosts refuse.

On each GPT refresh, QuotaBar opens `~/.cc-switch/cc-switch.db` read-only and reads the row whose `app_type` is `codex` and whose `is_current` is 1. When that provider’s category is `official`, or it has neither an API key nor an HTTPS address, the app reads `~/.codex/auth.json`, then `~/.cc-switch/codex_oauth_auth.json`, then `~/.cc-switch/codex-login-stash.json`. Official usage is requested only from `https://chatgpt.com/backend-api/wham/usage`. This version does not exchange a new token with the login service. When the saved login is rejected, the console asks the user to sign in again in Codex. A third-party provider with usage query disabled gets no request: the menu shows “—” and the console explains that “配置用量查询” has to be turned on. A request is sent with that card’s key only when the query address is a fixed path on that provider’s own HTTPS host. Custom scripts are not executed. After CC Switch switches to another provider, the next refresh reads the new current row and does not keep the previous card’s numbers. API keys, access tokens, and scripts are not stored in the snapshot. Cursor and Antigravity do not use this path.

When Export Redacted `status.json` is enabled in Preferences, each refresh atomically writes a credential-free `~/.cache/quotabar/status.json` locally for tmux, Starship, or shell scripts; Copy Redacted Diagnostics places a Markdown summary under the same redaction boundary onto the clipboard for issue reports.

## Menu bar and panels

Cursor usage items are created in the order GB, OM, CM, so the visual order from left to right is CM, OM, GB. Antigravity items are created as CGM, then GM, so the visual order is GM, CGM. GPT displays each enabled window card for the active provider; a balance-only response shows the balance on the bottom line, with third-party balances kept to two decimal places. Switching to All Ready Vendors pins enabled items from Cursor, Antigravity, and GPT simultaneously in the menu bar. Enabling Follow Active App in single-vendor mode observes only the foreground application’s `bundleIdentifier` via `NSWorkspace` (zero Accessibility permission) and switches automatically when activating Cursor, Antigravity Desktop/IDE, or supported terminals (`Terminal`, `iTerm2`, `Ghostty`, `Warp`, `Alacritty`, `kitty`, `WezTerm`, `ChatGPT`). Status-bar styling defaults to Monochrome and can optionally switch to Severity Tint (amber ≥80%, coral red ≥95% or exhausted, amber top-right stale indicator dot) or Tint & Micro Bar (adding a 1.5pt bottom micro-progress bar without widening slots). Right-clicking any menu-bar item opens the context menu, and the native main menu supports `⌘Q` (Quit), `⌘W` (Close Window), `⌘R` (Refresh), `⌘M` (toggle Used / Remaining), and `⌘1`/`⌘2`/`⌘3` (switch vendor). When a menu-bar item reaches at least 99.5% used or at most 0.5% remaining (including when an exhausted weekly cap blocks a shorter window even if the shorter window still has remaining quota) and has a valid reset timestamp, the menu bar adapts its bottom line to a compact reset countdown (`*d*h`, `*d`, `*h*m`, `*h`, or `*m`). When only a shorter window is depleted and a longer window resets sooner, the earliest upcoming reset is shown; if no valid reset timestamp exists or it is more than 60 seconds past, it falls back to the percentage while hover panels and the console keep full figures. The layout is shown in Interface above. When usage threshold alerts (80% / 90% / 95%), automatic recovery alerts, or a one-shot recovery bell watch on an exhausted pool are enabled, QuotaBar delivers per-window deduplicated local notifications via `UNUserNotificationCenter` when running as an `.app` bundle. Below one day, the reset time is hours and minutes. At one day or more, it is days and hours. When the reset timestamp is absent, the text is “重置时间未知”. The CM and OM panels show one shared plan countdown on the right of the title. When that period has ended, the text is “套餐已过期”. With no local Cursor login, the panel says “未检测到本机 Cursor 登录”. When the saved login is encrypted and the keychain has not allowed decryption, the panel says “本机 Cursor 登录已加密。请允许 QuotaBar 读取钥匙串项 “Cursor Safe Storage”，允许后会自动刷新。”. When both the saved access token and refresh token are rejected, the panel says “本机保存的登录仍被服务器拒绝。请完全退出 Cursor，再从账号菜单退出并重新登录。” and does not keep labeling the previous usage as “数据已过期”. When a login is present but this refresh did not return usage, the previous snapshot stays and is marked “数据已过期”. With no previous snapshot, the panel says “用量暂时无法更新”.

## Refresh

The app refreshes at launch and immediately when the system wakes or unlocks. Background polling defaults to every 15 seconds and can be configured to 15s, 30s, 60s, or 5m in Preferences or the context menu. Background timer ticks automatically pause when the screen sleeps or the session locks, and automatically back off in macOS Low Power Mode (doubling the interval, clamped between 30s and 600s). In All Ready Vendors mode, refreshes update the active vendor and other vendors with visible items concurrently. While the keychain has not allowed decryption, the interval stays backed off to 300 seconds, so the system prompt is not repeated on the short timer. While the server rejects the saved login, the app retries on the login-expired interval, so a new Cursor login is picked up without quitting this app. When a panel changes from hidden to visible, it refreshes again if the last success was more than 15 seconds ago. While a preview is open, the update time and reset countdown advance every second. When CC Switch changes the current provider, the next refresh reads that provider without waiting for the interval.

## Community

[LINUX DO](https://linux.do)

## License

This repository uses the [MIT License](LICENSE). Keep the copyright notice and license text to use, modify, and redistribute the software, including in closed-source software. The software is provided as is, without warranty.
