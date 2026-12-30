# 更新日志

[English](#english)

记录每个版本面向用户的变更。版本号遵循语义化版本（`X.Y.Z`），以 `Support/Info.plist` 为唯一来源。

## [0.6.0] - 2026-12-30

### 新增

- 跨厂商菜单栏同显（`quotabar.menuBarScope`：`singleVendor` / `allVendors`）：可选同时在状态栏固定展示 Cursor、Antigravity 与 GPT 中所有已就绪且开启显示的卡片，并在后台并发刷新活跃与可见厂商。
- 活跃应用自动跟随（`quotabar.autoFollowIDE`）：单厂商模式下可选监听 `NSWorkspace` 前台应用的 `bundleIdentifier`（无需辅助功能权限），切换到 Cursor、Antigravity 桌面端/IDE 或受支持的终端（Terminal、iTerm2、Ghostty、Warp、Alacritty、kitty、WezTerm、ChatGPT）时自动切换对应厂商。
- 菜单栏右键快捷菜单、开机自启、退出入口与主菜单快捷键：右键任意状态项弹出原生菜单，支持带行内摘要的快速厂商切换、跨厂商同显开关、已用/剩余切换、状态栏样式与刷新频率子菜单、开机自动启动（`SMAppService.mainApp`）、手动刷新、打开控制台与退出应用；同步安装原生 `NSApp.mainMenu`，控制台支持 `⌘Q`、`⌘W`、`⌘C`/`⌘A`、`⌘R`、`⌘M` 及 `⌘1`/`⌘2`/`⌘3` 快捷键。
- 菜单栏视觉样式（`quotabar.menuBarStyle`：`monochrome` / `tinted` / `microBar`）：默认保持经典单色，可选低饱和警戒着彩（≥80% 琥珀黄、≥95% 或耗尽珊瑚红、数据过期显示右上角琥珀小圆点）以及不增加槽位宽度的 1.5pt 底部微进度条。
- 模型分布「本期 / 今日」零额外请求切换与 Token 构成明细：Cursor 与 Antigravity 模型分布新增「本期 / 今日」切换，保留各模型的 `input / output / cacheWrite / cacheRead` 明细并在悬停模型行时展示输入、输出、缓存读取及缓存命中率。
- 消耗节奏刻度、速率触顶预测与近 7 天趋势（`quotabar.burnHistory`）：额度进度条叠加当前窗口时间节奏刻度线（`QuotaPacing`），节奏胶囊旁按当前百分比模式直接标明「周期已过 / 周期剩余」基准，悬停进度条与子窗口可即时查看匀速对比说明；基于本机无凭据滚动历史（`QuotaBurnTracker`）估算近 1 小时增量、按当前速率预计触顶时间或是否可撑至重置，并在 Cursor 与 Antigravity 控制台提供可折叠的「近 7 天趋势」每日柱状图卡片（`DailyTrendCard`）。
- 配额阈值预警与耗尽回血提醒（`quotabar.alertSettings`、`quotabar.recoveryWatches`）：通过 `UNUserNotificationCenter` 提供按重置窗口去重的高占用预警（关闭 / 80% / 90% / 95%）、可选耗尽后自动回血提醒与登录失效提醒引擎支持，并在已耗尽的控制台卡片和悬浮窗底栏提供一键铃铛按钮订阅单次回血通知。
- 智能电源感知刷新（`quotabar.refreshInterval`）：支持 `15 秒` / `30 秒` / `60 秒` / `5 分钟` 刷新间隔；息屏或锁屏时自动暂停后台定时轮询，唤醒或解锁后立即刷新，开启系统低电量模式时自动拉长轮询间隔。
- 控制台偏好设置浮层、脱敏 `status.json` 导出（`quotabar.statusExportEnabled`）与一键复制脱敏诊断报告：控制台顶栏新增齿轮偏好设置入口，支持可选原子写入不含凭据的 `~/.cache/quotabar/status.json`（便于 tmux、Starship 或终端脚本读取），以及一键复制脱敏 Markdown 诊断摘要用于提交缺陷报告。
- 补齐 52 条新增界面、菜单与通知文案的四语（简体中文、繁體中文、English、日本語）支持。

### 改进

- 为 Antigravity 本机对话统计新增基于主库与 `-wal` 文件指纹的内存增量缓存（`AntigravityLocalCache`），跳过未变更的对话 `.db` 文件，减少后台磁盘读取与解析开销且不写回磁盘。
- Antigravity 控制台顶部「套餐周期」卡片在 `GM` 与 `CGM` 每周重置相差 1 小时及以上时改为两行对齐展示（`AntigravityCycleTile`），避免窄窗口下被截断省略，并与相邻摘要卡保持等高。
- 统一采用基于 `activeAlways` 跟踪区的自定义悬停提示（`HoverTooltipModifier` + `NameTooltipController` 多行换行），确保节奏进度条、模型 Token 构成明细与近 7 天柱状图在控制台和非激活悬浮窗中均可即时弹出说明。
- 进一步压柔预警琥珀色与进度条渐变高光（`warningAmber`、`warningBar`、`staleDot`），提升浅/深色卡片上的阅读聚焦感。
- 将工作流状态、活跃应用匹配、电源刷新策略、节奏评估、燃尽追踪、提醒状态机、脱敏导出与新视图抽离到独立模块，新增源文件全部保持在视图 180 行 / 逻辑 220 行约定上限以内。

## [0.5.0] - 2026-12-24

### 新增

- 控制台每个厂商（Cursor、Antigravity、GPT）的每张用量卡片右上角新增系统原生样式的迷你滑动开关（默认开启），用于单独控制是否将该项显示在顶部状态栏并持久化到 `quotabar.hiddenMenuBarItems`；全部关闭时状态栏自动收敛为一枚紧凑的系统模板仪表盘图标，点击即可重新打开控制台。
- 状态栏新增耗尽自适应刷新倒计时：当某项已用达到 99.5% 或剩余不足 0.5%（含更长周期如周配额耗尽阻塞 5 小时窗口）且存在有效刷新时间时，状态栏下行自动替换为紧凑倒计时（`*d*h`、`*d`、`*h*m`、`*h` 或 `*m`）；仅短周期耗尽时取有效未来刷新中最快的一次，并支持定时自动递减与过期回退保护。
- GPT 菜单栏支持按当前供应商启用的窗口卡片（如 `5H`、`WK`、`BAL`）逐项展示，并针对 6 字符倒计时与币种余额自动放宽状态项宽度。
- 补齐上述开关提示、无障碍读数与全隐藏兜底文案的四语（简体中文、繁體中文、English、日本語）支持。

### 改进

- 抽离 `MenuBarStatusViews`，进一步精简 `MenuBarController` 与 `AppModel` 职责，并在隐藏某项时自动清理对应悬停面板相位。

## [0.4.0] - 2026-12-24

### 新增

- 控制台顶部公共区新增 Cursor、Antigravity、GPT 共用的百分比展示开关，支持在「已用百分比」（默认）与「剩余百分比」之间切换并持久化保存到 `quotabar.percentMode`。切换一次即对三端菜单栏、悬浮窗与控制台的主额度百分比、进度条、色阶和说明文案即时生效；模型用量分布与今日 Tokens 占比等消费结构比例保持不变。
- 控制台固定底栏右侧显示当前版本号（`vX.Y.Z`，悬停显示完整构建号），由运行包 `Info.plist` 动态读取。
- 补齐上述新交互与文案的四语（简体中文、繁體中文、English、日本語）支持。

### 改进

- 统一控制台顶栏按钮样式与图标占位，避免刷新旋转时按钮宽度抖动，并去除窗口打开时的初始焦点框。
- 将主额度色阶、进度条渐变、模型分布色板、状态点与异常提示卡统一调整为浅/深色自适应低饱和色系，减轻高对比度带来的视觉刺眼感。
- 为 GPT 悬浮窗的多窗口列表增加细分隔线，并在窗口详情行中强化当前展示模式对应数值的视觉层级。
- 完善 `CONTRIBUTING.md`、`docs/conventions.md` 与 `SECURITY.md` 中的版本管理、发布前同步清单与文档说明规范。

## [0.3.1] - 2026-12-22

### 修复

- 打包阶段对整个 `QuotaBar.app` 做 ad-hoc 签名并封存 `Info.plist` 与资源，修复下载发布包后被系统判为已损坏的问题，并补齐签名校验门槛。

## [0.3.0] - 2026-12-18

### 新增

- 新增 GPT 用量模式，支持 Codex 官方用量与 CC Switch 当前 Codex 供应商，并在未开启用量查询或配置自定义脚本时给出明确提示。
- 新增简体中文、繁體中文、English 与 日本語四语切换，偏好保存到 `quotabar.language`。
- 悬浮窗新增控制台设置入口图标，更新时间与重置倒计时每秒推进。
- 新增 `docs/conventions.md` 工程与模块职责约定。

## [0.2.1] - 2026-12-17

### 新增

- 新增 Antigravity 控制台的本期总 Tokens、今日总 Tokens 与每周套餐周期摘要。
- 新增 GitHub Tag Release 自动构建与校验发布流程。

### 修复

- 桌面应用运行时优先向本机语言服务器读取 Antigravity 实时配额。
- 保留 Cursor 模型用量行，避免单次聚合响应缺失覆盖已有明细。

## [0.2.0] - 2026-10-25

### 新增

- 支持解密读取 Cursor 3.27+ 加密保存的登录凭据，新增 Cursor 与 Antigravity 厂商切换及控制台界面。

## [0.1.0] - 2026-10-15

### 新增

- 首个可用版本：在 macOS 菜单栏与悬浮窗展示 Cursor（CM、OM、GB）的周期用量与重置倒计时。

## English

Notable user-facing changes by version. Versions follow Semantic Versioning (`X.Y.Z`), with `Support/Info.plist` as the single source of truth.

## [0.6.0] - 2026-12-30

### Added

- Cross-vendor menu-bar pinning (`quotabar.menuBarScope`: `singleVendor` / `allVendors`): optionally pin enabled cards across all ready vendors (Cursor, Antigravity, and GPT) in the menu bar simultaneously, refreshing active and visible vendors concurrently in the background.
- Active-app auto-follow (`quotabar.autoFollowIDE`): optional single-vendor mode enhancement observing `NSWorkspace` foreground `bundleIdentifier` (no Accessibility permission) to automatically switch to Cursor, Antigravity, or GPT when activating Cursor, Antigravity Desktop/IDE, or supported terminals (`Terminal`, `iTerm2`, `Ghostty`, `Warp`, `Alacritty`, `kitty`, `WezTerm`, `ChatGPT`).
- Right-click context menu, Launch at Login, Quit, and keyboard shortcuts: right-clicking any menu-bar item opens a native menu with quick vendor switching (including inline summaries), cross-vendor toggle, used/remaining toggle, status-bar style and refresh-interval submenus, Launch at Login (`SMAppService.mainApp`), manual refresh, open console, and Quit; native `NSApp.mainMenu` adds `⌘Q`, `⌘W`, `⌘C`/`⌘A`, `⌘R`, `⌘M`, and `⌘1`/`⌘2`/`⌘3` shortcuts.
- Menu-bar visual styles (`quotabar.menuBarStyle`: `monochrome` / `tinted` / `microBar`): keeps monochrome as default while adding optional low-glare severity tinting (amber ≥80%, coral red ≥95% or exhausted, amber top-right stale indicator dot) and a 1.5pt bottom micro-progress bar with zero slot-width increase.
- Zero-extra-request `Period / Today` model distribution toggle and token breakdown tooltips across Cursor and Antigravity, preserving per-model `input / output / cacheWrite / cacheRead` counts and displaying input, output, cache-read, and cache hit rate on hover.
- Pacing hairline marker (`QuotaPacing`) on quota bars with inline elapsed/remaining window reference text and instant hover explanations, credential-free rolling local burn-rate history (`quotabar.burnHistory` / `QuotaBurnTracker`) estimating recent 1-hour delta and cap ETA or reset survivability, and a collapsible 7-day daily tokens bar chart (`DailyTrendCard`) in the Cursor and Antigravity consoles.
- Quota threshold alerts and exhaustion recovery notifications (`quotabar.alertSettings`, `quotabar.recoveryWatches`): `UNUserNotificationCenter` alerts with per-window deduplication for usage thresholds (`off` / `80%` / `90%` / `95%`), optional automatic recovery alerts after exhaustion, login-expired alert engine support, and a one-tap recovery bell button on exhausted cards and hover panel footers.
- Power-aware refresh scheduling (`quotabar.refreshInterval`: `15s` / `30s` / `60s` / `5m`) that pauses timer polling on screen sleep or lock, refreshes immediately on wake/unlock, and automatically backs off in macOS Low Power Mode.
- Console header preferences popover (gear button) consolidating workflow, alert, login-item, and quit controls, plus optional atomic export of credential-free `~/.cache/quotabar/status.json` (`quotabar.statusExportEnabled`) for tmux/Starship/scripts and one-click copy of a redacted Markdown diagnostic report.
- Four-language localization (`zh-Hans`, `zh-Hant`, `en`, `ja`) for all 52 new UI, menu, and notification strings.

### Changed

- Added an in-memory file-fingerprint incremental cache (`AntigravityLocalCache`) keyed by `.db` and `-wal` modification times and sizes so Antigravity local conversation scans skip unchanged databases without writing to disk.
- Split the Antigravity console plan-cycle tile (`AntigravityCycleTile`) into two aligned rows whenever `GM` and `CGM` weekly resets differ by at least one hour so neither countdown truncates, keeping all three summary tiles equal height.
- Unified rich hover tooltips (`HoverTooltipModifier` + multiline `NameTooltipController`) with `activeAlways` tracking areas so pacing bars, model token breakdowns, and 7-day trend bars respond immediately in both the console and non-activating hover panels.
- Softened the warning amber hue and progress-bar gradient highlights (`warningAmber`, `warningBar`, `staleDot`) into a calmer muted ochre for easier focus in both light and dark modes.
- Extracted workflow extensions, active-app matching, power-refresh policy, pacing, burn tracking, alert evaluation, redacted export, and new UI components into focused modules kept within the 180-line view / 220-line logic guidelines.

## [0.5.0] - 2026-12-24

### Added

- Native mini switches at the top-right corner of every usage card across Cursor, Antigravity, and GPT (on by default, persisted in `quotabar.hiddenMenuBarItems`) to control which items appear in the menu bar; when every card for the active vendor is switched off, the menu bar falls back to a compact template gauge icon that reopens the console on click.
- Adaptive menu-bar reset countdowns (`*d*h`, `*d`, `*h*m`, `*h`, or `*m`) when a quota reaches at least 99.5% used or at most 0.5% remaining, including multi-window rules where an exhausted weekly cap blocks shorter windows and where only a depleted shorter window displays the earliest upcoming reset, with automatic timer updates and stale-timestamp fallback.
- Per-window GPT menu-bar items (`5H`, `WK`, `BAL`, etc.) with adaptive slot width for 6-character countdowns and currency balances.
- Four-language localization (`zh-Hans`, `zh-Hant`, `en`, `ja`) for toggle tooltips, accessibility labels, and the all-hidden fallback prompt.

### Changed

- Extracted `MenuBarStatusViews` to slim `MenuBarController` and `AppModel` and prune hover state cleanly whenever an item is hidden.

## [0.4.0] - 2026-12-24

### Added

- Shared percentage display switch in the console header for Cursor, Antigravity, and GPT to toggle between used percentage (default) and remaining percentage, persisted under `quotabar.percentMode`. Switching immediately updates main quota percentages, progress bars, color scales, and captions across the menu bar, hover panels, and console while keeping consumption breakdown ratios (model distribution and today’s token share) unchanged.
- Pinned console footer showing the app version (`vX.Y.Z`, with the full build number on hover) read directly from the bundle’s `Info.plist`.
- Four-language localization (`zh-Hans`, `zh-Hant`, `en`, `ja`) for the new controls and captions.

### Changed

- Unified console header button chrome and icon framing to eliminate refresh spinner width jitter and remove the stray initial focus ring.
- Recalibrated main quota hues, progress bar gradients, model distribution colors, status dots, and notice cards into an adaptive light/dark low-glare palette.
- Added subtle dividers between multiple GPT windows in the hover panel and emphasized the active metric on each window’s detail row.
- Expanded version management, release checklists, and documentation sync guidelines in `CONTRIBUTING.md`, `docs/conventions.md`, and `SECURITY.md`.

## [0.3.1] - 2026-12-22

### Fixed

- Ad-hoc sign the entire `QuotaBar.app` bundle so `Info.plist` and resources are sealed, fixing Gatekeeper damaged-app errors on downloaded releases, and enforce the check in bundle verification.

## [0.3.0] - 2026-12-18

### Added

- GPT quota mode covering official Codex logins and CC Switch Codex providers, with clear prompts when usage query is disabled or uses a custom script.
- Four-language interface switcher (`zh-Hans`, `zh-Hant`, `en`, `ja`) persisted in `quotabar.language`.
- Console settings icon in hover panels and live per-second countdown ticks.
- Engineering and module conventions in `docs/conventions.md`.

## [0.2.1] - 2026-12-17

### Added

- Antigravity console summary tiles for period tokens, today’s tokens, and weekly plan cycle.
- Tag-triggered GitHub Release build, checksum, and verification workflow.

### Fixed

- Prefer the running Antigravity desktop language server on loopback for live quota reads.
- Keep existing Cursor model usage rows when an aggregation call returns no breakdown.

## [0.2.0] - 2026-10-25

### Added

- Support for Cursor 3.27+ encrypted logins, vendor switching between Cursor and Antigravity, and the desktop console window.

## [0.1.0] - 2026-10-15

### Added

- Initial release showing Cursor (`CM`, `OM`, `GB`) usage and reset countdowns in the macOS menu bar and hover panels.
