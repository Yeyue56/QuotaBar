# 更新日志

[English](#english)

记录每个版本面向用户的变更。版本号遵循语义化版本（`X.Y.Z`），以 `Support/Info.plist` 为唯一来源。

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
