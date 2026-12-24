# 参与 QuotaBar

[English](#english)

QuotaBar 是 macOS 菜单栏应用，读取本机 Cursor、Antigravity 与 GPT 的登录状态和用量。贡献代码前请先读 [SECURITY.md](SECURITY.md)。

## 分支

`main` 受保护：

- 不能直接推送，也不能强制推送或删除
- 合并前必须通过 CI 的 `security`、`test`
- 开发分支每次推送都运行这两项。合并到 `main` 之后才自动打包
- 协作者的拉取请求需要至少一名审查者通过。仓库管理员可以绕过审查，用于合并自己的修复

从最新的 `main` 建立分支。分支名使用 `feat/`、`fix/`、`docs/` 或 `chore/` 加简短英文说明。

## 本地检查

需要 Swift 6 工具链。

```bash
python3 scripts/check-security.py
python3 scripts/publish-release.py --self-test
swift test
scripts/package-app.sh
scripts/verify-app-bundle.sh QuotaBar.app
```

`scripts/package-app.sh` 在仓库根目录生成 `QuotaBar.app`，并对整个应用包做 ad-hoc 签名。这个签名封存 `Info.plist` 和资源，不是 Developer ID 签名，也没有公证。`scripts/verify-app-bundle.sh` 复核版本格式、架构与整包签名。应用包和 zip 不进入版本库。

## 版本管理与发布

版本号遵循语义化版本 `X.Y.Z`（不附加预发布后缀），`Support/Info.plist` 是版本号与构建号的唯一来源：

- `CFBundleShortVersionString`：破坏性或不兼容变更升 `X`；新增用户可见功能升 `Y` 并归零 `Z`；仅缺陷修复、构建或签名修正升 `Z`
- `CFBundleVersion`：每次升版严格递增正整数（`1`、`2`、`3`…）
- 应用界面（控制台底栏版本号）直接读取运行包 `Bundle.main` 的 `Info.plist`，不在 Swift 源码中硬编码版本号

正式安装包只从已经进入 `main` 的提交发布。Release 工作流不是拉取请求的必过检查。发布前按以下清单同步：

1. 更新 `Support/Info.plist`：`CFBundleShortVersionString` 写成 `X.Y.Z`，并递增 `CFBundleVersion`。
2. 更新 [CHANGELOG.md](CHANGELOG.md)：记录该版本的「新增 / 改进 / 修复」；尚未打标签前标明「未发布」，发布提交中改为实际日期。
3. 同步更新 [README.md](README.md)、[README.en.md](README.en.md) 与 `.github/ISSUE_TEMPLATE/bug.yml` 的版本号说明。在标签尚未推送并完成发布前，下载链接继续指向最近一次已公开的 Release，不指向尚未存在的标签页。
4. 在本地全部通过上述五项本地检查，确认 `QuotaBar.app/Contents/Info.plist` 与目标版本一致。
5. 合并到 `main`。
6. 在该 `main` 提交上创建标签并推送，例如 `git tag v0.4.0 && git push origin v0.4.0`。只使用 `v` 加三位版本号，不附加预发布后缀。
7. 只读作业先确认标签在 `main` 的历史上，再执行凭据扫描、测试、打包与整包校验。写权限只用于随后的发布作业，上传 zip 与 SHA-256。标签不在 `main` 的历史上、版本号与标签不一致、应用包带有 Developer ID 签名、应用包没有整包 ad-hoc 签名或资源未封存、压缩包路径异常，或上传后的哈希不一致时，发布失败，并且不会覆盖已经公开的附件。低于当前 Latest 的版本不会改写默认下载。
8. 校验失败时工作流删除草稿、保留标签。修正后在 Actions 里手动运行 Release，输入同一个标签。已经公开的版本不会被替换。

## 提交内容与说明规范

不要提交 access token、refresh token、OAuth client secret、CSRF 令牌、钥匙串导出、`state.vscdb` 或 `~/.gemini` 下的对话数据库。测试只使用明显的假值。

所有用户可见变动必须同步更新对应说明文档，保持中英文严格对等：

- 行为、交互、命令或配置变化：同时更新 `README.md` 与 `README.en.md`，不遗留旧版描述
- 新增、删除或移动源文件，或新增偏好键：同步更新 [docs/conventions.md](docs/conventions.md) 的目录与偏好说明
- 新增本机持久化偏好键、本地读取路径或网络请求主机：同步更新 [SECURITY.md](SECURITY.md)
- 面向用户的版本变更：同步更新 [CHANGELOG.md](CHANGELOG.md)，升版时同步更新 `.github/ISSUE_TEMPLATE/bug.yml`
- 超限文件行数有变化时：同步更新下方「文件职责」表中的行数

## 文件职责

完整约定见 [docs/conventions.md](docs/conventions.md)。一个文件承担一类职责。新增代码遵守：

- 视图文件不超过 180 行
- 逻辑、服务和工具文件不超过 220 行
- 测试文件不计入上述上限
- 文件已经超过上限时，新逻辑写入新文件，原文件只保留调用

下列文件目前超过上限。修改时不要继续把新界面或新请求堆进去：

| 文件 | 行数 | 职责 |
| --- | ---: | --- |
| `Sources/QuotaBarCore/AntigravityUsageClient.swift` | 612 | Antigravity 配额请求、OAuth 发现与响应解析 |
| `Sources/QuotaBarApp/ConsoleWindow.swift` | 533 | 控制台与 Antigravity 悬浮内容 |
| `Sources/QuotaBarApp/UsagePanelView.swift` | 531 | 菜单栏悬浮窗 |
| `Sources/QuotaBarCore/AntigravityQuota.swift` | 444 | 配额归类与面板文案 |
| `Sources/QuotaBarCore/PeriodUsageClient.swift` | 419 | Cursor 用量请求 |
| `Sources/QuotaBarCore/AntigravityLocalUsage.swift` | 351 | 本地对话记录统计 |
| `Sources/QuotaBarCore/AntigravitySession.swift` | 325 | Antigravity 登录读取 |
| `Sources/QuotaBarApp/MenuBarController.swift` | 301 | 菜单栏状态项 |
| `Sources/QuotaBarCore/MenuBarLabel.swift` | 287 | 百分比、Tokens 与倒计时文案 |
| `Sources/QuotaBarApp/AppModel.swift` | 274 | 刷新调度 |
| `Sources/QuotaBarApp/QuotaTheme.swift` | 262 | 颜色、卡片和摘要组件 |

应用入口在 `Sources/QuotaBarApp/QuotaBarMain.swift`。不要把这个文件改名为 `main.swift`：Swift 6.3 会把该文件名当成顶层代码，编译器因此拒绝 `@main`。

## 界面截图

`docs/screenshots/` 收录菜单栏、控制台和悬浮窗。更换截图时使用真实界面，不要把账号标识留在图中。

## English

QuotaBar is a macOS menu-bar app. It reads the local Cursor, Antigravity, and GPT login state and quota. Read [SECURITY.md](SECURITY.md) before changing login or network code.

`main` rejects direct pushes, force pushes, and deletion. A pull request must pass the `security` and `test` checks. Every push to a development branch runs those checks. The unsigned app package is built after the merge reaches `main`. Collaborator pull requests need one approving review. Repository administrators can bypass that review when merging their own fixes.

Start from current `main`. Name the branch `feat/`, `fix/`, `docs/`, or `chore/` plus a short English description.

```bash
python3 scripts/check-security.py
python3 scripts/publish-release.py --self-test
swift test
scripts/package-app.sh
scripts/verify-app-bundle.sh QuotaBar.app
```

`scripts/package-app.sh` writes `QuotaBar.app` and ad-hoc signs the whole bundle. That signature seals `Info.plist` and resources. It is not a Developer ID signature, and the app is not notarized. `scripts/verify-app-bundle.sh` checks version syntax, architecture, and the bundle signature. The bundle and zip are not committed.

Versions follow Semantic Versioning (`X.Y.Z`, with no prerelease suffix), and `Support/Info.plist` is the single source of truth: bump `X` for incompatible changes, `Y` (resetting `Z` to `0`) for user-facing features, and `Z` for bug or packaging fixes, while strictly increasing the integer `CFBundleVersion`. The UI reads the version directly from `Bundle.main`’s `Info.plist` and never hardcodes it in Swift source.

A Release is published only from a commit that is already on `main`. The Release workflow is not a required pull request check. Before merging a release, update `Support/Info.plist` (`CFBundleShortVersionString` and `CFBundleVersion`), [CHANGELOG.md](CHANGELOG.md), `README.md`, `README.en.md`, and `.github/ISSUE_TEMPLATE/bug.yml`, keeping the download link pointed at the latest already-published Release until the new tag is live. Pass all five local checks above, merge to `main`, then tag that commit and push the tag, for example `git tag v0.4.0 && git push origin v0.4.0`. The tag is `v` plus the three-part version, with no prerelease suffix. A read-only job first requires the tag to be in `main`'s history, then runs the credential scan, tests, packaging, and bundle verification. Write permission is limited to the following publish job, which uploads the zip and its SHA-256. It fails without replacing a published release when the tag is not in `main`'s history, the version does not match the tag, the bundle has a Developer ID signature, the bundle is not ad-hoc signed as a whole or its resources are not sealed, the zip contains an unexpected path, or the uploaded checksum does not match. A version older than the current Latest does not become the default download. A failed check deletes the draft and keeps the tag. Run the Release workflow manually with the same tag to retry. A published version is not replaced.

Do not commit access tokens, refresh tokens, OAuth client secrets, CSRF tokens, keychain exports, `state.vscdb`, or conversation databases under `~/.gemini`. Tests use obvious placeholders. Keep documentation synchronized in both languages: update both `README.md` and `README.en.md` when behavior, UI, commands, or configuration change; update [docs/conventions.md](docs/conventions.md) when source files or preferences change; update [SECURITY.md](SECURITY.md) when local preference keys, local paths, or network hosts change; update [CHANGELOG.md](CHANGELOG.md) for user-facing changes and `.github/ISSUE_TEMPLATE/bug.yml` on version bumps; and keep the over-limit line-count table above current.

The full rules are in [docs/conventions.md](docs/conventions.md). Keep one responsibility in each file. New view files stay within 180 lines. New logic and service files stay within 220 lines. Tests are exempt. When a file is already over its limit, put the new code in a new file and leave a call site in the old one. The table above lists the files that are already over the limit.

Screenshots under `docs/screenshots/` show the menu bar, the console, and the hover panels. Remove account identifiers from any replacement image.

The app entry point is `Sources/QuotaBarApp/QuotaBarMain.swift`. Do not rename that file to `main.swift`. Swift 6.3 treats that filename as top-level code and rejects `@main`.
