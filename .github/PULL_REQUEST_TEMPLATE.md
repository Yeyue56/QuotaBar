## 摘要

-

## 测试

- [ ] `swift test`
- [ ] 行为变化已同步到 `README.md` 与 `README.en.md`

## 账号与凭据

- [ ] 没有提交 access token、refresh token、OAuth client secret、钥匙串导出或对话数据库
- [ ] 没有新增会把令牌、口令或 CSRF 写入日志、快照或错误信息的代码
- [ ] 新增网络请求仍拒绝自动重定向，明文 HTTP 只用于本机回环地址

## 结构

- [ ] 新增逻辑没有继续写入已经超过职责上限的文件。视图文件不超过 180 行，逻辑与服务文件不超过 220 行；测试文件不计。约定见 `docs/conventions.md`
