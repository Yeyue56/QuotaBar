# QuotaBar

[English](README.en.md)

macOS 菜单栏应用。菜单栏只显示当前厂商的用量项。悬停某一项打开预览。有更新状态时，设置图标在该行右侧；没有更新状态时，设置图标在卡片右上角。点按它打开控制台。控制台顶部公共区提供 Cursor、Antigravity 与 GPT 切换、语言按钮、“刷新登录”按钮，以及三端共用的百分比展示开关。语言按钮与“刷新登录”同一行，点开后在按钮下方选择简体中文、繁體中文、English 或 日本語，选择会记住；没有保存过选择时，跟随系统语言，繁体地区使用繁体中文，其他中文使用简体中文，日文和英文使用对应语言，其余情况使用简体中文。百分比展示开关用于在“已用百分比”（默认）与“剩余百分比”之间切换并持久化保存；切换一次即对所有厂商的菜单栏、悬浮窗和控制台主额度百分比及进度条、色阶和说明文案即时生效，模型用量分布与今日 Tokens 占比等消费结构占比保持不变。“刷新登录”立即重新检测当前模式的本机登录状态与用量。菜单栏上的用量项跟随当前厂商。默认是 Cursor。菜单栏简拼、产品名和用量数字不随语言改变。下文引用的界面句子是简体中文。每一项上行是简拼，下行是主额度百分比。百分比绝对值达到 10 时保留 1 位小数，不足 10 时保留 2 位小数。

## GPT 与 Claude

维护者目前没有开通 GPT 与 Claude 的套餐，这两处适配还没有用真实订阅验证。欢迎持有这两项订阅的开发者参与修改，把对应功能补完整。

GPT 在控制台的 GPT 一项，包括 Codex 官方用量和 CC Switch 里的 Codex 供应商。Claude 在 Antigravity 的 Claude 与 GPT。参与方式见 [CONTRIBUTING.md](CONTRIBUTING.md)。

## 下载

安装包在 [Releases](https://github.com/Yeyue56/QuotaBar/releases)，不需要克隆仓库。推送与 `Support/Info.plist` 中 `CFBundleShortVersionString` 一致的标签 `vX.Y.Z` 后，发布流程在该提交上构建应用，并上传 `QuotaBar-X.Y.Z-<架构>.zip` 和同名的 `.sha256` 文件。这个提交必须已经在 `main` 上。

当前源码版本是 0.5.0（变更记录见 [CHANGELOG.md](CHANGELOG.md)）。可以直接下载的是 [v0.5.0](https://github.com/Yeyue56/QuotaBar/releases/tag/v0.5.0)，附件名为 `QuotaBar-0.5.0-arm64.zip`。

下载后解压得到应用包（从源码构建为 `QuotaBar.app`）。发布的包没有 Developer ID 签名，也没有 Apple 公证。首次打开时，在 Finder 里按住 Control 点按应用，再选择“打开”。macOS 26 及更新版本要在“系统设置 → 菜单栏”中允许 QuotaBar 显示状态项。应用不出现在 Dock。查看 Cursor 用量前，本机需已安装并登录 Cursor。查看 Antigravity 用量前，本机需已登录 Antigravity 桌面应用；桌面应用没有登录时，改用 Antigravity IDE 的登录。查看 GPT 用量前，本机需已登录 Codex，或在 CC Switch 里启用一个 Codex 供应商。

## 界面

选择 Cursor 时，从左到右是 CM、OM、GB。菜单栏下行是本期主额度百分比（默认已用百分比，可在控制台顶部切为剩余百分比）。

![菜单栏中的 CM、OM、GB](docs/screenshots/menu-bar.png)

控制台顶部公共区依次是同步时间、语言按钮、“刷新登录”，以及切换 Cursor、Antigravity 与 GPT 的分段控件和三端共用的百分比展示开关（“已用百分比”/“剩余百分比”）。每个厂商内的每张用量卡片右上角都带有一个系统样式的迷你滑动开关（默认开启），可分别控制是否把该项显示到顶部状态栏，关闭后卡片在控制台仍完整保留；如果当前厂商的全部卡片都已关闭，状态栏会收敛为一枚轻巧的仪表盘图标，点按即可重新打开控制台。Cursor 模式先排三项：本期总 Tokens、今日总 Tokens、套餐周期。套餐周期达到一天时为天和小时，不足一天时为小时和分钟，后面加上“后过期”。已经到期时显示“套餐已过期”。没有周期结束时间时这一项为“—”。

![Cursor 控制台](docs/screenshots/cursor-console.png)

每张模型池卡片左侧按当前百分比模式显示本期主额度（“本期已用额度”或如图切换后的“本期剩余额度”）与进度条，右侧是本期 Tokens。进度条下面，左侧是今日 Tokens 占本期 Tokens 的比例，右侧是今日 Tokens。再下面是“模型用量分布”和模型个数。每一行是色点、模型名、占比条、占比和 Tokens。模型名超出宽度时尾部省略，悬停显示完整名称。占比和 Tokens 分列，占比包含 `100.0%` 时仍在同一行。

![控制台中悬停被省略的模型名](docs/screenshots/model-name-tooltip.png)

悬停 CM 打开同一份 Cursor Models。套餐到期时间在标题右侧，计时规则与控制台的“套餐周期”相同。卡片内容与控制台里的 CM 卡片相同，底部是上次更新时间。

![Cursor Models 悬浮窗](docs/screenshots/cursor-models.png)

悬停 OM 打开 Other Models，版式与 CM 相同。模型名在忽略大小写后包含 `composer`、`grok` 或 `cursor`，或者等于 `auto`、以 `auto-` 开头时归入 CM，其余归入 OM。图中的 Claude 与 Gemini 模型因此显示在 OM。

![Other Models 悬浮窗](docs/screenshots/other-models.png)

悬停 GB 打开 Grok Bot。标题右侧是下次重置时间：达到一天时为天和小时，不足一天时为小时和分钟，后面加上“后重置”。卡片内是主额度百分比（已用或剩余）和进度条，没有模型行。

![Grok Bot 悬浮窗](docs/screenshots/grok-bot.png)

选择 Antigravity 时，从左到右是 GM、CGM。菜单栏下行是 5 小时窗口的主额度百分比（默认已用百分比，切为剩余模式后显示 5 小时剩余百分比）。

![菜单栏中的 GM、CGM](docs/screenshots/menu-bar-antigravity.png)

控制台同样先排三项。本期总 Tokens 是 GM 与 CGM 当前每周窗口内的本地对话 Tokens 之和。今日总 Tokens 是其中不早于本地日历零点的部分。套餐周期是每周配额重置倒计时，后面加上“后重置”。两个池的每周重置相差不足 1 小时时显示较早的一次，相差更大时分列 GM 与 CGM。状态胶囊写明登录来自桌面应用还是 IDE，并带上更新时间。

![Antigravity 控制台](docs/screenshots/antigravity-console.png)

GM 与 CGM 卡片先按当前百分比模式显示 5 小时主额度百分比（“5 小时已用”或如图切换后的“5 小时剩余”）和本周 Tokens，然后是 5 小时剩余与重置时间、每周剩余与重置时间。5 小时窗口仍是满额且没有重置时间时，重置位置显示“未开始计时”。再下面是“本周模型用量”：已有用量的模型、占本池本周 Tokens 的比例，以及 Tokens。没有用量的模型不列出。模型名包含 `gemini`（忽略大小写）时归入 GM，其余归入 CGM。窗口只按响应里的时长或名称区分，不用剩余时间猜测。

悬停 GM、CGM 与控制台对应卡片使用同一份数据。标题右侧是登录来源，底部是更新时间与右侧的控制台设置图标。应用只读取登录，不把令牌写回桌面应用或 IDE。控制台固定底栏左侧提示可悬停菜单栏各项预览模型池，右侧显示当前应用版本号（`vX.Y.Z`，悬停可查看完整构建号）。

![Gemini Models 悬浮窗](docs/screenshots/antigravity-gm.png)

![Claude 与 GPT 悬浮窗](docs/screenshots/antigravity-cgm.png)

选择 GPT 时，菜单栏按当前供应商启用的窗口卡片依次显示（官方窗口如 `5H`、`WK`，可在控制台对应卡片右上角单独开关）；窗口有比例时下行按当前百分比模式显示主额度百分比（默认已用百分比，切为剩余模式后显示剩余百分比），悬浮窗和控制台窗口卡片的主额度百分比、进度条与色阶同步切换；只有余额时下行继续显示余额，第三方余额固定保留两位小数。CC Switch 的当前 Codex 供应商没有打开用量查询时，菜单栏显示“—”，控制台说明打开“配置用量查询”后才会显示余量和用量。换成另一张供应商后，菜单栏和控制台都改显示新供应商。

## 环境

- macOS 14 或更新版本
- Apple 芯片
- 查看 Cursor 时，本机已安装并登录 Cursor
- 查看 Antigravity 时，本机已登录 Antigravity 桌面应用或 Antigravity IDE
- 查看 GPT 时，本机已登录 Codex，或已在 CC Switch 里启用一个 Codex 供应商

## 构建与运行

从源码构建需要 Swift 6 工具链。

```bash
python3 scripts/check-security.py
swift test
scripts/package-app.sh
open QuotaBar.app
```

`scripts/package-app.sh` 在项目根目录生成 `QuotaBar.app`，并对整个应用包做 ad-hoc 签名。可执行文件是 `QuotaBar.app/Contents/MacOS/QuotaBarApp`。应用包按当前机器的架构编译。仓库不收录应用包和 zip。

每个分支的每次推送，以及每个拉取请求，都会运行凭据扫描和 `swift test`。这些检查没有钥匙串或真实登录。安装包只在合并进 `main` 并且这两项通过之后构建。应用包带有整包 ad-hoc 签名，没有 Developer ID 签名，作为 Actions 工件保留 90 天，不会出现在 Releases。单次作业最长 6 小时，这是 GitHub 托管运行器的上限。正式安装包由标签 `vX.Y.Z` 触发的发布流程上传。贡献与发布规范见 [CONTRIBUTING.md](CONTRIBUTING.md)，版本记录见 [CHANGELOG.md](CHANGELOG.md)，模块划分见 [docs/conventions.md](docs/conventions.md)，安全边界见 [SECURITY.md](SECURITY.md)。

## 数据来源

应用用只读方式打开：

`~/Library/Application Support/Cursor/User/globalStorage/state.vscdb`

从 `ItemTable` 读取 `cursorAuth/accessToken`、`cursorAuth/refreshToken`，以及套餐用户标识 `cursorAuth/stripeMembershipAuthId`。Cursor 3.27 起，access token 和 refresh token 会以 `cursor-safe-storage:v1:` 前缀加密保存。应用用登录钥匙串中的 `Cursor Safe Storage` / `Cursor Key` 在内存中解密。系统弹出的密码是“登录”钥匙串的密码，即这台 Mac 的登录密码。登录密码若曾更改，钥匙串可能仍使用更改前的密码。口令只保存在本次运行的内存中，因此同一次打开只询问一次。选择“始终允许”后，以后打开也不再询问。本地解开的明文留在内存中，数据库、快照、日志和仓库都不保存这份明文。只有服务器换发新令牌时，才把新值写回原来的两个键。

`api2.cursor.sh` 拒绝这个 access token 时，先用套餐用户标识和 access token 组成 `WorkosCursorSessionToken`，请求 `https://cursor.com/api/dashboard/get-current-period-usage`。仪表盘也拒绝时，再用 refresh token 向 `https://api2.cursor.sh/oauth/token` 换发，并写回上述两个键。用量请求只发往 `api2.cursor.sh`、`cursor.com` 和 `www.cursor.com`。自动重定向一律拒绝；只有这三台主机上的 HTTPS 重定向会再请求一次。

用量来自 `api2.cursor.sh` 上的：

- `DashboardService/GetCurrentPeriodUsage`：`autoPercentUsed`、`apiPercentUsed`，以及 `billingCycleEnd`
- `DashboardService/GetPlanInfo`：用量接口拒绝时读取 `planInfo.billingCycleEnd`
- `DashboardService/GetAggregatedUsageEvents`：本期与今日的模型 Tokens
- `DashboardService/GetSandUsageStatus`：Grok Bot 的 `usagePercent` 与 `nextResetTimestampUtc`

`api2.cursor.sh` 拒绝 access token 时，同一份周期用量改从 `cursor.com` 的 `api/dashboard/get-current-period-usage` 读取。字段与上面的周期用量相同。

这些接口没有公开兼容保证。没有重置时间戳时，界面显示“重置时间未知”，不用周期起点推算 7 天。

Antigravity 桌面应用正在运行时，先向本机回环地址上的语言服务器读取 `RetrieveUserQuotaSummary`，与桌面应用使用同一份配额。语言服务器没有响应时，再读登录钥匙串中的 `gemini` / `antigravity`。没有这一项时，再读 Antigravity IDE 的 `state.vscdb`。令牌只留在内存中。access token 临近到期或被拒绝时，用同一份登录里的 refresh token 向 `oauth2.googleapis.com` 换一次新的 access token，不写回桌面应用或 IDE。用量请求使用 `antigravity/hub` 客户端标识，否则汇总会缺少 Gemini Models。请求先发往 `daily-cloudcode-pa.googleapis.com` 的 `retrieveUserQuotaSummary`。这台主机没有可归类窗口或请求失败时，再问 `cloudcode-pa.googleapis.com`。响应里没有可归类的 5 小时或每周窗口时，对同一主机再请求一次 `fetchQuotaStatus`。拿到汇总后还会请求一次 `fetchAvailableModels`，并在只读扫描本机 `~/.gemini/antigravity*/conversations/*.db` 里的对话记录后，按 GM 与 CGM 各自的每周周期补齐各模型的 Tokens 与占比。自动重定向一律拒绝，只有当前这台主机上的 HTTPS 重定向会再请求一次。两台主机都拒绝后，才提示在 Antigravity 中重新登录。

GPT 每次刷新都只读打开 `~/.cc-switch/cc-switch.db`，读取 `app_type` 为 `codex` 且 `is_current` 为 1 的那一行。类别是 `official`，或既没有 API Key 也没有 HTTPS 地址时，按顺序读取 `~/.codex/auth.json`、`~/.cc-switch/codex_oauth_auth.json`、`~/.cc-switch/codex-login-stash.json`。官方用量只请求 `https://chatgpt.com/backend-api/wham/usage`。这一版不向登录服务换发令牌；服务器拒绝保存的登录时，提示在 Codex 里重新登录。第三方供应商没有打开用量查询时不发请求，菜单栏显示“—”，控制台说明要在供应商卡片里打开“配置用量查询”。查询地址必须是该供应商自己的 HTTPS 主机上的固定路径，应用才带上这张卡的密钥去请求。自定义脚本不执行，只说明 QuotaBar 不执行脚本。在 CC Switch 里换成另一张供应商后，下一次刷新改读新的当前行，不保留上一张卡的余量。API Key、access token 和脚本都不写入快照。Cursor 与 Antigravity 的读取和请求不经过这条路径。

## 状态栏与悬浮窗

Cursor 的用量项按 GB、OM、CM 的顺序创建，视觉顺序从左到右为 CM、OM、GB。Antigravity 按 CGM、GM 的顺序创建，视觉顺序为 GM、CGM。GPT 按当前供应商启用的窗口卡片依次显示；只有余额时下行显示余额，第三方余额固定保留两位小数。当某一项已用达到 99.5% 或剩余不足 0.5%（含周配额耗尽阻塞短周期窗口，如周配额用完时即便 5 小时仍有余量）且存在有效刷新时间时，状态栏下行自适应替换为紧凑倒计时（`*d*h`、`*d`、`*h*m`、`*h` 或 `*m`）；若仅短周期耗尽且更长周期刷新更早，则取最快到达的刷新时间；没有有效刷新时间或过期超过 60 秒时自动回退显示百分比，悬浮窗和控制台仍保留完整百分比与窗口明细。版式见上文界面一节。不足一天时重置时间是小时和分钟，达到一天时是天和小时。没有重置时间戳时显示“重置时间未知”。CM 和 OM 悬浮窗在标题右侧用同一套计时显示套餐到期时间，已经到期时显示“套餐已过期”。本机没有 Cursor 登录时，悬浮窗显示“未检测到本机 Cursor 登录”。令牌已加密但钥匙串尚未允许读取时，显示“本机 Cursor 登录已加密。请允许 QuotaBar 读取钥匙串项 “Cursor Safe Storage”，允许后会自动刷新。”。保存的 access token 和 refresh token 都被拒绝时，显示“本机保存的登录仍被服务器拒绝。请完全退出 Cursor，再从账号菜单退出并重新登录。”，不再把上一份用量标成“数据已过期”。已经登录但这次没有拿到用量时，保留上一份数据并标明“数据已过期”；没有上一份数据时显示“用量暂时无法更新”。

## 刷新

应用启动、系统唤醒时刷新。Cursor、Antigravity 与 GPT 每 15 秒刷新。钥匙串尚未允许读取时仍按 300 秒刷新，以免反复弹出系统询问。保存的登录被服务器拒绝时改为每 15 秒重试，Cursor 重新登录写入新令牌后不必退出本应用。面板从隐藏变为显示时，若距离上次成功超过 15 秒，再刷新一次。悬窗打开后，更新时间和重置倒计时每秒推进。CC Switch 的当前供应商变了就立刻改读新供应商，不等这个间隔。

## 社区

[LINUX DO](https://linux.do)

## 许可证

本仓库使用 [MIT 许可证](LICENSE)。保留版权声明和许可证文本即可使用、修改和再分发，包括用于闭源软件。软件按原样提供，作者不承担担保责任。
