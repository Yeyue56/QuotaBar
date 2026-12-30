# 工程约定

[English](#english)

QuotaBar 用 Swift 6 编写，运行在 macOS 14 及以上。源码有两个产品目标。依赖只有一个方向：`QuotaBarApp` 依赖 `QuotaBarCore`，测试目标 `QuotaBarCoreTests` 也只依赖 `QuotaBarCore`。

## 目标

`QuotaBarCore` 链接系统库 `sqlite3`。登录读取、用量请求、响应解析、快照、菜单栏文案和界面句子都在这里。该目标不引用 AppKit 或 SwiftUI，也不创建窗口。

`QuotaBarApp` 是可执行文件。它创建菜单栏状态项、悬浮窗和控制台，保存会变化的界面状态，并把 `URLSession` 适配成 Core 使用的发送接口。视图不直接打开数据库，也不自行选择请求主机。

入口文件是 `Sources/QuotaBarApp/QuotaBarMain.swift`。不要把它改名为 `main.swift`。Swift 6.3 会把该文件名当成顶层代码，从而拒绝 `@main`。

## 目录

新增文件使用所在目录已有的 PascalCase 文件名，并归入下面对应的一组。不为单个功能增加第三个目标或平行目录。

### Core

路径是 `Sources/QuotaBarCore/`。

- Cursor 登录与用量：`CursorSessionReader`、`CursorSafeStorage`、`CursorJSON`、`PeriodUsageClient`、`UsageParsers`、`UsageDisplay`、`MenuBarLabel`、`SnapshotStore`、`UsageSnapshot`
- Antigravity：`AntigravitySession`、`AntigravityUsageClient`、`AntigravityHubClient`、`AntigravityLocalUsage`、`AntigravityLocalCache`、`AntigravityQuota`、`AntigravitySummaryCopy`
- GPT 与 CC Switch：`GPTSessionReader`、`GPTProviderConfig`、`GPTProviderJSON`、`GPTUsageClient`、`GPTQuotaParser`、`GPTModels`、`GPTMenuLabel`
- 厂商、语言与展示：`VendorSelection`、`PercentDisplayMode`、`MenuBarVisibility`、`MenuBarPreferences`、`MenuBarSlot`、`MenuBarSlotMeta`、`MenuBarResetDisplay`、`TokenBreakdown`、`ModelDistributionCopy`、`AppVersion`、`HoverSession`、`AppLanguage`、`L10n`，以及 `L10nZhHans`、`L10nZhHant`、`L10nEn`、`L10nJa`
- 工作流、节奏分析、提醒与导出：`ActiveAppVendorMatcher`、`PowerRefreshPolicy`、`QuotaPacing`、`QuotaBurnTracker`、`QuotaObservationBuilder`、`QuotaAlertEngine`、`StatusExport`

### App

路径是 `Sources/QuotaBarApp/`。

- 启动与刷新：`QuotaBarMain`、`AppMainMenu`、`AppModel`、`AppModelWorkflow`、`RefreshLoop`、`SystemLifecycleMonitor`、`GPTRefresh`、`URLSessionHTTP`、`MenuBarController`、`MenuBarStatusViews`、`StatusContextMenu`
- 悬浮窗与控制台：`UsagePanelView`、`ConsoleWindow`、`ConsoleFooterBar`、`CardVisibilityHeader`、`AntigravityCycleTile`、`HoverTooltipModifier`、`HiddenMenuBarHoverView`、`ModelDistributionSection`、`ModelDistributionRowView`、`QuotaPacingBar`、`DailyTrendCard`、`RecoveryBellButton`、`QuotaTheme`、`QuotaPalette`、`QuotaPercentStyle`、`HoverConsoleButton`、`HoverClock`、`GPTMeterView`、`GPTConsoleSection`
- 语言、偏好与辅助能力：`LanguagePreference`、`ConsoleLanguageMenu`、`LanguageChoiceList`、`LanguageChoiceRow`、`LanguageMenuController`、`PercentModePreference`、`ConsolePercentModeControl`、`MenuBarVisibilityPreference`、`WorkflowPreferences`、`ConsoleSettingsButton`、`ConsoleSettingsPopover`、`QuotaNotifier`、`StatusFileExporter`

测试在 `Tests/QuotaBarCoreTests/`，只覆盖 Core。

## 文件职责

一个文件承担一类职责。

- 视图文件不超过 180 行
- 逻辑、服务和工具文件不超过 220 行
- 纯类型定义和测试文件不计入上述上限
- 已经超过上限的文件和当前行数记在 [CONTRIBUTING.md](../CONTRIBUTING.md) 的「文件职责」。新的界面或请求写入新文件，原文件只保留调用
- 会被多处使用，或自身带有选中、悬停等独立交互的界面块，单独成文件。只给当前界面使用、没有单独含义的辅助视图留在使用它的文件里
- 一个视图里直接声明的本地状态不超过 4 个
- 一次点击、选择或关闭的处理超过 15 行时，抽成同文件中的辅助函数，或抽成独立类型
- 列表中每一项的界面超过 15 行时，抽成单独的行视图

源文件开头用注释写明模块、职责和边界。

## 语言

界面句子写在 Core 的 `L10n` 和四张语言表里。`scripts/package-app.sh` 把可执行文件、`Support/Info.plist` 和 `Support/AppIcon.icns` 放进应用包，再对整个包做 ad-hoc 签名，因此不使用 `.lproj` 或 String Catalog。

没有保存过选择时，系统语言对应到简体中文、繁体中文、英文或日文；其余情况使用简体中文。用户做出选择后，写入 `UserDefaults` 键 `quotabar.language`，值为 `zh-Hans`、`zh-Hant`、`en` 或 `ja`。菜单栏简拼、产品名和用量数字不随语言改变。语言菜单显示各语言的本名。

## 百分比展示、工作流偏好与版本号

控制台顶部公共区的百分比展示开关由 Cursor、Antigravity 与 GPT 共用。没有保存过选择时默认使用已用百分比；用户切换后写入 `UserDefaults` 键 `quotabar.percentMode`，值为 `used` 或 `remaining`。切换后立即作用于三端菜单栏、悬浮窗和控制台的主额度百分比、进度条、色阶与说明文案；模型用量分布和今日 Tokens 占比等消费结构占比保持不变。

控制台中每个厂商的每张用量卡片右上角都带有系统样式的迷你滑动开关，默认开启，用于控制该项是否在状态栏显示。用户主动关闭的卡片标识保存在 `UserDefaults` 键 `quotabar.hiddenMenuBarItems`（字符串数组，不保存凭据）。当全部可见卡片都被关闭时，状态栏改为显示一枚紧凑的系统模板仪表盘图标，点击即可重新打开控制台。当任一状态栏用量项已用达到 99.5% 或剩余不足 0.5%（含周配额耗尽阻塞短周期窗口）且存在有效刷新时间时，状态栏下行自适应替换为紧凑倒计时（`*d*h`、`*d`、`*h*m`、`*h` 或 `*m`）；仅短周期耗尽时取有效未来刷新中最快的一次。

控制台顶栏齿轮按钮（`ConsoleSettingsButton` / `ConsoleSettingsPopover`）与状态栏右键菜单（`StatusContextMenu`）集中管理工作流与提醒偏好，原生主菜单（`AppMainMenu`）提供快捷键支持。全部工作流、提醒与本地趋势键均保存在本机 `UserDefaults`（不含凭据）：

- `quotabar.menuBarScope`：菜单栏范围，值为 `singleVendor`（默认）或 `allVendors`（跨厂商同显所有已就绪且开启显示的卡片，并由 `PowerRefreshPolicy` 驱动多厂商并发刷新）
- `quotabar.menuBarStyle`：状态栏视觉样式，值为 `monochrome`（默认）、`tinted`（低饱和警戒着彩与过期圆点）或 `microBar`（着彩加 1.5pt 底部微进度条）
- `quotabar.refreshInterval`：后台刷新间隔秒数，值为 `15`（默认）、`30`、`60` 或 `300`；结合 `SystemLifecycleMonitor` 在息屏/锁屏时暂停后台定时轮询、唤醒/解锁时立即刷新，低电量模式下自动降频
- `quotabar.autoFollowIDE`：布尔值，单厂商模式下基于 `NSWorkspace` 前台 `bundleIdentifier` 和 `ActiveAppVendorMatcher` 自动切换厂商（无需辅助功能权限）
- `quotabar.statusExportEnabled`：布尔值（默认 `false`），开启后每次刷新由 `StatusExport` 与 `StatusFileExporter` 原子写入脱敏的 `~/.cache/quotabar/status.json`
- `quotabar.alertSettings`：JSON 编码的 `QuotaAlertSettings`（高占用预警阈值 `off`/`80`/`90`/`95`、耗尽后自动回血提醒与登录失效提醒开关）
- `quotabar.recoveryWatches`：字符串数组，记录用户通过卡片或悬浮窗铃铛（`RecoveryBellButton`）订阅单次回血通知的池标识，由 `QuotaAlertEngine` 去重评估并由 `QuotaNotifier` 在 `.app` 环境下投递
- `quotabar.burnHistory`：JSON 编码的无凭据 `BurnHistoryData`，由 `QuotaBurnTracker` 保存最多 6 小时 / 180 条采样与 14 天每日峰值 Tokens，支撑进度条节奏刻度（`QuotaPacing` / `QuotaPacingBar`）、速率触顶预测及控制台可折叠「近 7 天趋势」卡片（`DailyTrendCard`）

此外，开机自动启动通过 `WorkflowPreferences` 内的 `LaunchAtLoginService` 调用系统原生 `SMAppService.mainApp`；Antigravity 本机对话扫描由 `AntigravityLocalCache` 按主库与 `-wal` 文件指纹在内存中做增量缓存，并连同 Cursor 聚合解析一起保留 `TokenBreakdown`（输入、输出、缓存读写与缓存命中率），支撑零额外请求的「本期 / 今日」模型分布切换（`ModelDistributionSection`）。

应用版本号与构建号以 `Support/Info.plist`（`CFBundleShortVersionString` 与 `CFBundleVersion`）为唯一来源，由 Core 的 `AppVersion` 从 `Bundle.main.infoDictionary` 读取并在控制台固定底栏 `ConsoleFooterBar` 右侧显示为 `vX.Y.Z`（悬停提示含构建号），源码中不硬编码版本号。

## 数据

用量快照、滚动历史、脱敏状态 JSON 与诊断报告只保留百分比、Tokens、重置时间、登录来源、供应商名称和提示。绝不写入 access token、refresh token、API Key、Cookie 或用量脚本。允许的读取路径、本机键与请求主机见 [SECURITY.md](../SECURITY.md)。

## English

QuotaBar is a Swift 6 menu-bar app for macOS 14 and later. There are two product targets. The dependency direction is one way: `QuotaBarApp` depends on `QuotaBarCore`, and the `QuotaBarCoreTests` target depends only on `QuotaBarCore`.

`QuotaBarCore` links the system `sqlite3` library. Login reading, quota requests, response parsing, snapshots, menu-bar copy, and interface sentences live there. That target does not import AppKit or SwiftUI and does not create windows.

`QuotaBarApp` is the executable. It creates the status items, hover panels, and console, holds changing interface state, and adapts `URLSession` to the sending interface Core expects. Views do not open databases and do not choose the request host themselves.

The entry file is `Sources/QuotaBarApp/QuotaBarMain.swift`. Do not rename it to `main.swift`. Swift 6.3 treats that filename as top-level code and rejects `@main`.

New files use the PascalCase names already used in their directory and join the group below. Do not add a third target or a parallel directory for one feature.

Core files are in `Sources/QuotaBarCore/`.

- Cursor login and usage: `CursorSessionReader`, `CursorSafeStorage`, `CursorJSON`, `PeriodUsageClient`, `UsageParsers`, `UsageDisplay`, `MenuBarLabel`, `SnapshotStore`, `UsageSnapshot`
- Antigravity: `AntigravitySession`, `AntigravityUsageClient`, `AntigravityHubClient`, `AntigravityLocalUsage`, `AntigravityLocalCache`, `AntigravityQuota`, `AntigravitySummaryCopy`
- GPT and CC Switch: `GPTSessionReader`, `GPTProviderConfig`, `GPTProviderJSON`, `GPTUsageClient`, `GPTQuotaParser`, `GPTModels`, `GPTMenuLabel`
- Vendor, language, and display: `VendorSelection`, `PercentDisplayMode`, `MenuBarVisibility`, `MenuBarPreferences`, `MenuBarSlot`, `MenuBarSlotMeta`, `MenuBarResetDisplay`, `TokenBreakdown`, `ModelDistributionCopy`, `AppVersion`, `HoverSession`, `AppLanguage`, `L10n`, plus `L10nZhHans`, `L10nZhHant`, `L10nEn`, and `L10nJa`
- Workflow, pacing, alerts, and export: `ActiveAppVendorMatcher`, `PowerRefreshPolicy`, `QuotaPacing`, `QuotaBurnTracker`, `QuotaObservationBuilder`, `QuotaAlertEngine`, `StatusExport`

App files are in `Sources/QuotaBarApp/`.

- Launch and refresh: `QuotaBarMain`, `AppMainMenu`, `AppModel`, `AppModelWorkflow`, `RefreshLoop`, `SystemLifecycleMonitor`, `GPTRefresh`, `URLSessionHTTP`, `MenuBarController`, `MenuBarStatusViews`, `StatusContextMenu`
- Hover panels and console: `UsagePanelView`, `ConsoleWindow`, `ConsoleFooterBar`, `CardVisibilityHeader`, `AntigravityCycleTile`, `HoverTooltipModifier`, `HiddenMenuBarHoverView`, `ModelDistributionSection`, `ModelDistributionRowView`, `QuotaPacingBar`, `DailyTrendCard`, `RecoveryBellButton`, `QuotaTheme`, `QuotaPalette`, `QuotaPercentStyle`, `HoverConsoleButton`, `HoverClock`, `GPTMeterView`, `GPTConsoleSection`
- Language, preferences, and utilities: `LanguagePreference`, `ConsoleLanguageMenu`, `LanguageChoiceList`, `LanguageChoiceRow`, `LanguageMenuController`, `PercentModePreference`, `ConsolePercentModeControl`, `MenuBarVisibilityPreference`, `WorkflowPreferences`, `ConsoleSettingsButton`, `ConsoleSettingsPopover`, `QuotaNotifier`, `StatusFileExporter`

Tests are in `Tests/QuotaBarCoreTests/` and cover Core only.

Keep one responsibility in each file.

- A view file stays within 180 lines.
- A logic, service, or utility file stays within 220 lines.
- Type-only files and tests are exempt.
- Files already over the limit, with their current line counts, are listed under File responsibilities in [CONTRIBUTING.md](../CONTRIBUTING.md). Put new interface or request code in a new file and leave a call site in the old one.
- A view block that is reused, or that has its own selection or hover interaction, gets its own file. A helper with no separate meaning stays in the file that uses it.
- A view declares at most four pieces of local state.
- A click, selection, or dismiss handler longer than 15 lines moves into a helper in the same file or into its own type.
- A list row whose interface is longer than 15 lines becomes its own row view.

Start a source file with a comment that names the module, its responsibility, and its boundary.

Interface sentences live in Core, in `L10n` and the four language tables. `scripts/package-app.sh` copies the executable, `Support/Info.plist`, and `Support/AppIcon.icns` into the bundle, then ad-hoc signs the whole bundle, so the app does not use `.lproj` files or a String Catalog.

With no saved choice, the system language maps to Simplified Chinese, Traditional Chinese, English, or Japanese. Any other system language uses Simplified Chinese. A saved choice is the `UserDefaults` key `quotabar.language`, with the value `zh-Hans`, `zh-Hant`, `en`, or `ja`. Menu-bar abbreviations, product names, and usage numbers do not change with the language. The language menu shows each language’s own name.

The percentage display switch in the shared console header applies to Cursor, Antigravity, and GPT together. With no saved choice, it defaults to used percentage. A saved choice is stored under the `UserDefaults` key `quotabar.percentMode`, with the value `used` or `remaining`. Switching updates the menu bar, hover panels, and console immediately for main quota percentages, progress bars, color scales, and captions, while keeping consumption breakdown ratios such as model usage distribution and today’s token share unchanged.

Each usage card in the console carries a native mini switch at its top-right corner, on by default, to choose whether that item appears in the menu bar. Card IDs that the user turns off are stored as a string array under `UserDefaults` key `quotabar.hiddenMenuBarItems` (no credentials). When every visible card is switched off, the menu bar falls back to a single compact template gauge icon that reopens the console on click. When a menu-bar item reaches at least 99.5% used or at most 0.5% remaining (including when a longer weekly cap blocks a shorter window) and has a valid reset timestamp, its bottom line adapts to a compact reset countdown (`*d*h`, `*d`, `*h*m`, `*h`, or `*m`), picking the earliest upcoming reset when only the shorter window is depleted.

The console header gear popover (`ConsoleSettingsButton` / `ConsoleSettingsPopover`) and the menu-bar right-click menu (`StatusContextMenu`) manage workflow and alert preferences, while `AppMainMenu` installs native keyboard shortcuts. All workflow, alert, and local history preferences are stored in local `UserDefaults` (never credentials):

- `quotabar.menuBarScope`: menu-bar scope, `singleVendor` (default) or `allVendors` (pinning enabled cards across all ready vendors simultaneously, refreshed concurrently via `PowerRefreshPolicy`)
- `quotabar.menuBarStyle`: status-bar visual style, `monochrome` (default), `tinted` (low-glare severity tinting and stale indicator dot), or `microBar` (tinting plus a 1.5pt bottom micro-progress bar)
- `quotabar.refreshInterval`: background refresh interval in seconds (`15` default, `30`, `60`, or `300`); paired with `SystemLifecycleMonitor` to pause background timer polling on screen sleep/lock, refresh on wake/unlock, and back off in Low Power Mode
- `quotabar.autoFollowIDE`: boolean enabling single-vendor automatic switching via `NSWorkspace` foreground `bundleIdentifier` and `ActiveAppVendorMatcher` (no Accessibility permission)
- `quotabar.statusExportEnabled`: boolean (`false` by default) enabling atomic local writes of redacted `~/.cache/quotabar/status.json` via `StatusExport` and `StatusFileExporter`
- `quotabar.alertSettings`: JSON-encoded `QuotaAlertSettings` (usage threshold `off`/`80`/`90`/`95`, automatic recovery notification, and login-expired alert flag)
- `quotabar.recoveryWatches`: string array of pool keys armed via `RecoveryBellButton` for a one-shot recovery alert, evaluated with per-window deduplication by `QuotaAlertEngine` and delivered by `QuotaNotifier` when running as an `.app` bundle
- `quotabar.burnHistory`: JSON-encoded credential-free `BurnHistoryData` managed by `QuotaBurnTracker` (up to 6 hours / 180 samples per pool and 14 days of daily peak token totals) powering pacing markers (`QuotaPacing` / `QuotaPacingBar`), burn-rate ETA captions, and the collapsible 7-day trend card (`DailyTrendCard`)

Launch at Login uses macOS’s native `SMAppService.mainApp` through `LaunchAtLoginService` in `WorkflowPreferences`. Antigravity local conversation scans use `AntigravityLocalCache` for in-memory incremental caching keyed by `.db` and `-wal` file fingerprints, and both Cursor aggregation and Antigravity local usage preserve `TokenBreakdown` (input, output, cache write/read, and cache hit rate) to power the zero-extra-request `Period / Today` model distribution toggle (`ModelDistributionSection`).

The app version and build number have `Support/Info.plist` (`CFBundleShortVersionString` and `CFBundleVersion`) as their single source of truth. `AppVersion` in Core reads `Bundle.main.infoDictionary` and `ConsoleFooterBar` displays `vX.Y.Z` on the right of the pinned console footer (with the full build number on hover). Version numbers are never hardcoded in Swift source.

Usage snapshots, rolling burn history, redacted status JSON exports, and diagnostic reports keep only percentages, token counts, reset times, the login source, the provider name, and a notice. They never persist or export access tokens, refresh tokens, API keys, cookies, or usage scripts. The allowed local paths, preference keys, and request hosts are in [SECURITY.md](../SECURITY.md).
