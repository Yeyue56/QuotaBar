# QuotaBar

[中文](README.md)

A macOS menu bar app. The leftmost item is the QuotaBar icon. Click it to open the console. The console switches between Cursor and Antigravity and includes a manual refresh button to re-check the local login session and usage for the active vendor immediately; the menu bar items follow the selected vendor. Cursor is the default. The top line of each usage item is the abbreviation, and the bottom line is the usage percentage. Percentages whose absolute value is at least 10 keep one decimal place; smaller values keep two.

## Download

The current version is [0.2.1](https://github.com/Yeyue56/QuotaBar/releases/tag/v0.2.1), for Apple silicon Macs running macOS 14 or later.

[Download CGBarStat-0.2.1-arm64.zip](https://github.com/Yeyue56/QuotaBar/releases/download/v0.2.1/CGBarStat-0.2.1-arm64.zip)

Other versions are listed on [Releases](https://github.com/Yeyue56/QuotaBar/releases).

Unzip the download to get the app bundle (`QuotaBar.app` when built from source). The current build is not notarized by Apple. The first time you open it, Control-click the app in Finder and choose Open. On macOS 26 or later, allow QuotaBar under System Settings → Menu Bar. The app does not appear in the Dock. Cursor must be installed and signed in before its usage can be shown. Antigravity usage reads the Antigravity desktop app login first, and the Antigravity IDE login when the desktop app is not signed in.

## Interface

With Cursor selected, CM, OM, and GB appear to the right of the icon. These three items in the figure are QuotaBar.

![CM, OM, and GB in the menu bar](docs/screenshots/menu-bar.png)

Hovering CM opens Cursor Models. The first row is the quota percentage and tokens for the current period. The second row is today's share of the period and today's tokens. Each following row is one model's bar, share, and tokens. Below the model list is the time until the plan period ends. At one day or more, that line shows days and hours. Below one day, it shows hours and minutes, followed by “后过期”. When the period has ended, the line is “套餐已过期”. The line is omitted when the response has no cycle end.

![Cursor Models panel](docs/screenshots/cursor-models.png)

Hovering OM opens Other Models. The layout matches CM. A model is classified as CM when its name, compared case-insensitively, contains `composer`, `grok`, or `cursor`, equals `auto`, or starts with `auto-`. Every other model is OM. In the figure, `github_bugbot` and `default` therefore appear under OM.

![Other Models panel](docs/screenshots/other-models.png)

Hovering GB opens Grok Bot. The panel shows only the percentage and the time until the next reset. At one day or more, it shows days and hours, followed by “后重置”.

![Grok Bot panel](docs/screenshots/grok-bot.png)

A model name that does not fit is truncated at the end. Hovering a truncated name shows the full name. A model row keeps its share and token count in separate columns. The share, including `100.0%`, stays on one line.

![Full model name on hover](docs/screenshots/model-name-tooltip.png)

With Antigravity selected, GM (Gemini Models) and CGM (Claude and GPT models) appear to the right of the icon. The menu bar percentage is the 5-hour window’s used percentage. The hover panel lists the 5-hour remaining capacity and reset time, then the weekly remaining capacity and reset time, then each model that has usage, with its share. Models without usage are omitted. A truncated model name shows its full text on hover. A model whose name contains `gemini`, ignoring case, goes to GM. Every other model goes to CGM. A window is classified by the duration or name in the response. The time remaining until reset is not used to guess the window.

The console shows the same figures as the hover panel, plus the same three summary tiles as Cursor. Period tokens are the local conversation tokens inside the current weekly window of GM and CGM combined. Today’s tokens are the part of that total from local midnight onward. The plan cycle is the weekly quota reset. When the two weekly resets are less than one hour apart, the earlier one is shown; a larger gap lists GM and CGM separately. The status pill names whether the login came from the desktop app or the IDE. The app only reads that login. It does not write tokens back to either app.

The images above show the menu bar and hover panels. Current console screenshots are not in `docs/screenshots/` yet.

## Requirements

- macOS 14 or later
- Apple silicon
- Cursor installed and signed in on this Mac when viewing Cursor
- Antigravity desktop app or Antigravity IDE signed in when viewing Antigravity

## Build and run

Building from source requires the Swift 6 toolchain.

```bash
python3 scripts/check-security.py
swift test
scripts/package-app.sh
open QuotaBar.app
```

`scripts/package-app.sh` writes `QuotaBar.app` at the repository root. The executable is `QuotaBar.app/Contents/MacOS/QuotaBarApp`. The bundle is built for the architecture of the machine running the script. The repository does not store the app bundle or zip; packaged builds are published on [Releases](https://github.com/Yeyue56/QuotaBar/releases).

Pull requests and pushes to `main` run the credential scan, `swift test`, and app packaging. CI has no keychain and no live login. The packaged artifact is unsigned and is not a release. See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## Data source

The app opens this file read-only:

`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`

It reads `cursorAuth/accessToken`, `cursorAuth/refreshToken`, and the plan user id `cursorAuth/stripeMembershipAuthId` from `ItemTable`. Starting with Cursor 3.27, the access token and refresh token are stored with the `cursor-safe-storage:v1:` prefix. The app decrypts them in memory with the login-keychain item `Cursor Safe Storage` / `Cursor Key`. The password macOS asks for is the login keychain password: this Mac’s login password. If that login password was changed later, the keychain may still use the previous one. The password stays in memory for the current launch, so the prompt appears once per launch. Choosing Always Allow skips the question on later launches. Decrypted values remain in memory. The database, snapshot, logs, and repository do not store that plaintext. When the server issues a replacement token, the new value is written back to the original two keys.

When `api2.cursor.sh` rejects that access token, the app sends the plan user id and access token as a `WorkosCursorSessionToken` cookie to `https://cursor.com/api/dashboard/get-current-period-usage`. If the dashboard also rejects the session, the app exchanges the refresh token at `https://api2.cursor.sh/oauth/token` and writes the new tokens back to those same keys. Usage requests go only to `api2.cursor.sh`, `cursor.com`, and `www.cursor.com`. Automatic redirects are refused; an HTTPS redirect is retried once only when the new host is one of those three.

Usage comes from these `api2.cursor.sh` calls:

- `DashboardService/GetCurrentPeriodUsage`: `autoPercentUsed`, `apiPercentUsed`, and `billingCycleEnd`
- `DashboardService/GetPlanInfo`: `planInfo.billingCycleEnd` when the period-usage call is rejected
- `DashboardService/GetAggregatedUsageEvents`: model tokens for the current period and for today
- `DashboardService/GetSandUsageStatus`: Grok Bot `usagePercent` and `nextResetTimestampUtc`

When `api2.cursor.sh` rejects the access token, the same period usage is read from `cursor.com` at `api/dashboard/get-current-period-usage`. The fields match the period-usage call above.

These endpoints have no public compatibility guarantee. When the reset timestamp is absent, the interface shows “重置时间未知” and does not infer a 7-day period from the cycle start.

When the Antigravity desktop app is running, QuotaBar first reads `RetrieveUserQuotaSummary` from the language server on the local loopback address, the same quota the desktop app shows. When that server does not respond, it reads the login keychain item `gemini` / `antigravity`. When that item is absent, it reads Antigravity IDE’s `state.vscdb`. The token stays in memory. When the access token is near expiry or is rejected, the same login’s refresh token is exchanged once at `oauth2.googleapis.com` for a new access token. That new token is not written back to the desktop app or the IDE. Usage requests identify themselves as `antigravity/hub`. Without that identity the summary omits Gemini Models. Requests go first to `retrieveUserQuotaSummary` on `daily-cloudcode-pa.googleapis.com`. When that host has no classifiable window or the request fails, the app asks `cloudcode-pa.googleapis.com`. When a response has no classifiable 5-hour or weekly window, the app requests `fetchQuotaStatus` once on that same host. After a summary is read, the app requests `fetchAvailableModels` once and reads local `~/.gemini/antigravity*/conversations/*.db` files in read-only mode to fill each used model’s weekly token counts and share for GM and CGM. Automatic redirects are refused. An HTTPS redirect is retried once only when the new host is the host just requested. The sign-in rejection is shown only after both hosts refuse.

## Menu bar and panels

Cursor usage items are created in the order GB, OM, CM, and the icon is created last, so the visual order from left to right is the icon, CM, OM, GB. Antigravity items are created as CGM, GM, then the icon, so the visual order is the icon, GM, CGM. The layout is shown in Interface above. Below one day, the reset time is hours and minutes. At one day or more, it is days and hours. When the reset timestamp is absent, the text is “重置时间未知”. The CM and OM panels share one countdown for the plan period. When that period has ended, the text is “套餐已过期”. With no local Cursor login, the panel says “未检测到本机 Cursor 登录”. When the saved login is encrypted and the keychain has not allowed decryption, the panel says 「本机 Cursor 登录已加密。请允许 QuotaBar 读取钥匙串项 “Cursor Safe Storage”，允许后会自动刷新。」. When both the saved access token and refresh token are rejected, the panel says “本机保存的登录仍被服务器拒绝。请完全退出 Cursor，再从账号菜单退出并重新登录。” and does not keep labeling the previous usage as “数据已过期”. When a login is present but this refresh did not return usage, the previous snapshot stays and is marked “数据已过期”. With no previous snapshot, the panel says “用量暂时无法更新”.

## Refresh

The app refreshes at launch, every 300 seconds, and when the system wakes. While the keychain has not allowed decryption, the interval stays at 300 seconds, so the system prompt is not repeated on the short timer. While the server rejects the saved login, the app retries every 15 seconds, so a new Cursor login is picked up without quitting this app. When a panel changes from hidden to visible, it refreshes again if the last success was more than 30 seconds ago.

## Community

[LINUX DO](https://linux.do)

## License

This repository uses the [MIT License](LICENSE). Keep the copyright notice and license text to use, modify, and redistribute the software, including in closed-source software. The software is provided as is, without warranty.
