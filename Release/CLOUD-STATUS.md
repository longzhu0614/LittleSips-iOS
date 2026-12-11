# 云端接入状态

2026-11-23

- Project URL: https://rkdfdzjxvzgazkxbeawu.supabase.co
- 两个 Target 已配置 publishable key（公开客户端键）。
- Auth settings GET 200，Email provider 已开启、自动确认关闭。
- diary_snapshot GET 和 family_diary GET 401 / 42501，说明函数与表存在且匿名访问被禁止。
- delete-family GET 404，尚未部署；本版禁用注销入口。
- 登录后的 RLS、并发查重、修改冲突与多手机同步仍需真实账号联调。数据库测试脚本尚未在云端执行。
- 账户注销的 POST 探测被自动审核识别为潜在永久删除而拦截，已改用 GET 只读检查。没有执行账号删除。
- 上架前需部署注销函数、启用对应配置并完成测试；不应宣称已完成上架准备。

## 1.2.1（4）邮箱回跳修复

- 注册和重新发送验证邮件显式携带 `littlesips://auth-callback`。主 App 处理回跳并显示登录指引，不信任、不保存链接里的令牌。
- 新增“重新发送验证邮件”；对回跳错误提供过期提示。
- Supabase 的 Site URL 保存曾返回 Successfully updated site URL。精确 Redirect URL 已提交，但后台设置页随后刷新为空白页，仍待回读确认。
- 回跳、拒绝外部回跳和现有 CloudWireChecks 全部通过；Release archive 成功。
- 已通过 Xcode 覆盖安装 1.2.1（4）到 longzhu；Debug 产物版本已核对，Xcode 已显示 Running LittleSips on longzhu。
