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
- Antigravity：`AntigravitySession`、`AntigravityUsageClient`、`AntigravityHubClient`、`AntigravityLocalUsage`、`AntigravityQuota`、`AntigravitySummaryCopy`
- GPT 与 CC Switch：`GPTSessionReader`、`GPTProviderConfig`、`GPTProviderJSON`、`GPTUsageClient`、`GPTQuotaParser`、`GPTModels`、`GPTMenuLabel`
- 厂商、语言与展示：`VendorSelection`、`PercentDisplayMode`、`MenuBarVisibility`、`MenuBarSlot`、`MenuBarResetDisplay`、`AppVersion`、`HoverSession`、`AppLanguage`、`L10n`，以及 `L10nZhHans`、`L10nZhHant`、`L10nEn`、`L10nJa`

### App

路径是 `Sources/QuotaBarApp/`。

- 启动与刷新：`QuotaBarMain`、`AppModel`、`RefreshLoop`、`GPTRefresh`、`URLSessionHTTP`、`MenuBarController`、`MenuBarStatusViews`
- 悬浮窗与控制台：`UsagePanelView`、`ConsoleWindow`、`ConsoleFooterBar`、`CardVisibilityHeader`、`HiddenMenuBarHoverView`、`QuotaTheme`、`QuotaPalette`、`QuotaPercentStyle`、`HoverConsoleButton`、`HoverClock`、`GPTMeterView`、`GPTConsoleSection`
- 语言与展示切换：`LanguagePreference`、`ConsoleLanguageMenu`、`LanguageChoiceList`、`LanguageChoiceRow`、`LanguageMenuController`、`PercentModePreference`、`ConsolePercentModeControl`、`MenuBarVisibilityPreference`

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

## 百分比展示、卡片开关与版本号

控制台顶部公共区的百分比展示开关由 Cursor、Antigravity 与 GPT 共用。没有保存过选择时默认使用已用百分比；用户切换后写入 `UserDefaults` 键 `quotabar.percentMode`，值为 `used` 或 `remaining`。切换后立即作用于三端菜单栏、悬浮窗和控制台的主额度百分比、进度条、色阶与说明文案；模型用量分布和今日 Tokens 占比等消费结构占比保持不变。

控制台中每个厂商的每张用量卡片右上角都带有系统样式的迷你滑动开关，默认开启，用于控制该项是否在状态栏显示。用户主动关闭的卡片标识保存在 `UserDefaults` 键 `quotabar.hiddenMenuBarItems`（字符串数组，不保存凭据）。当当前厂商的全部卡片都被关闭时，状态栏改为显示一枚紧凑的系统模板仪表盘图标，点击即可重新打开控制台。当任一状态栏用量项已用达到 99.5% 或剩余不足 0.5%（含周配额耗尽阻塞短周期窗口）且存在有效刷新时间时，状态栏下行自适应替换为紧凑倒计时（`*d*h`、`*d`、`*h*m`、`*h` 或 `*m`）；仅短周期耗尽时取有效未来刷新中最快的一次。

应用版本号与构建号以 `Support/Info.plist`（`CFBundleShortVersionString` 与 `CFBundleVersion`）为唯一来源，由 Core 的 `AppVersion` 从 `Bundle.main.infoDictionary` 读取并在控制台固定底栏 `ConsoleFooterBar` 右侧显示为 `vX.Y.Z`（悬停提示含构建号），源码中不硬编码版本号。

## 数据

用量快照可以保留百分比、Tokens、重置时间、登录来源、供应商名称和提示。不写入 access token、refresh token、API Key 或用量脚本。允许的读取路径和请求主机见 [SECURITY.md](../SECURITY.md)。

## English

QuotaBar is a Swift 6 menu-bar app for macOS 14 and later. There are two product targets. The dependency direction is one way: `QuotaBarApp` depends on `QuotaBarCore`, and the `QuotaBarCoreTests` target depends only on `QuotaBarCore`.

`QuotaBarCore` links the system `sqlite3` library. Login reading, quota requests, response parsing, snapshots, menu-bar copy, and interface sentences live there. That target does not import AppKit or SwiftUI and does not create windows.

`QuotaBarApp` is the executable. It creates the status items, hover panels, and console, holds changing interface state, and adapts `URLSession` to the sending interface Core expects. Views do not open databases and do not choose the request host themselves.

The entry file is `Sources/QuotaBarApp/QuotaBarMain.swift`. Do not rename it to `main.swift`. Swift 6.3 treats that filename as top-level code and rejects `@main`.

New files use the PascalCase names already used in their directory and join the group below. Do not add a third target or a parallel directory for one feature.

Core files are in `Sources/QuotaBarCore/`.

- Cursor login and usage: `CursorSessionReader`, `CursorSafeStorage`, `CursorJSON`, `PeriodUsageClient`, `UsageParsers`, `UsageDisplay`, `MenuBarLabel`, `SnapshotStore`, `UsageSnapshot`
- Antigravity: `AntigravitySession`, `AntigravityUsageClient`, `AntigravityHubClient`, `AntigravityLocalUsage`, `AntigravityQuota`, `AntigravitySummaryCopy`
- GPT and CC Switch: `GPTSessionReader`, `GPTProviderConfig`, `GPTProviderJSON`, `GPTUsageClient`, `GPTQuotaParser`, `GPTModels`, `GPTMenuLabel`
- Vendor, language, and display: `VendorSelection`, `PercentDisplayMode`, `MenuBarVisibility`, `MenuBarSlot`, `MenuBarResetDisplay`, `AppVersion`, `HoverSession`, `AppLanguage`, `L10n`, plus `L10nZhHans`, `L10nZhHant`, `L10nEn`, and `L10nJa`

App files are in `Sources/QuotaBarApp/`.

- Launch and refresh: `QuotaBarMain`, `AppModel`, `RefreshLoop`, `GPTRefresh`, `URLSessionHTTP`, `MenuBarController`, `MenuBarStatusViews`
- Hover panels and console: `UsagePanelView`, `ConsoleWindow`, `ConsoleFooterBar`, `CardVisibilityHeader`, `HiddenMenuBarHoverView`, `QuotaTheme`, `QuotaPalette`, `QuotaPercentStyle`, `HoverConsoleButton`, `HoverClock`, `GPTMeterView`, `GPTConsoleSection`
- Language and display switch: `LanguagePreference`, `ConsoleLanguageMenu`, `LanguageChoiceList`, `LanguageChoiceRow`, `LanguageMenuController`, `PercentModePreference`, `ConsolePercentModeControl`, `MenuBarVisibilityPreference`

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

Each usage card in the console carries a native mini switch at its top-right corner, on by default, to choose whether that item appears in the menu bar. Card IDs that the user turns off are stored as a string array under `UserDefaults` key `quotabar.hiddenMenuBarItems` (no credentials). When every card for the active vendor is switched off, the menu bar falls back to a single compact template gauge icon that reopens the console on click. When a menu-bar item reaches at least 99.5% used or at most 0.5% remaining (including when a longer weekly cap blocks a shorter window) and has a valid reset timestamp, its bottom line adapts to a compact reset countdown (`*d*h`, `*d`, `*h*m`, `*h`, or `*m`), picking the earliest upcoming reset when only the shorter window is depleted.

The app version and build number have `Support/Info.plist` (`CFBundleShortVersionString` and `CFBundleVersion`) as their single source of truth. `AppVersion` in Core reads `Bundle.main.infoDictionary` and `ConsoleFooterBar` displays `vX.Y.Z` on the right of the pinned console footer (with the full build number on hover). Version numbers are never hardcoded in Swift source.

A usage snapshot may keep percentages, token counts, reset times, the login source, the provider name, and a notice. It does not keep access tokens, refresh tokens, API keys, or usage scripts. The allowed local paths and request hosts are in [SECURITY.md](../SECURITY.md).
