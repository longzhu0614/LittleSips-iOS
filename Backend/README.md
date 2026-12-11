# 家庭共享服务开通

此项目使用 Supabase Auth 和 PostgreSQL，不需要自备服务器。原有 ChatGPT 私有网页不适合作为独立 App 的家庭登录服务；本原生版使用自己的邮箱账号。云服务未配置时，App 显示开通提示并继续使用本机日记，不会假装已同步。

## 配置步骤

1. 用运营者账号登录 https://supabase.com/dashboard ，创建项目；确认可用地区、套餐和项目数据库密码。项目、账户和数据应由实际发布者持有。
2. 在项目 SQL Editor 执行本目录 `schema.sql`。其表按 Auth 用户隔离，客户端只能查询自己的数据，写入通过专用 RPC；客户端不提供任意 owner ID。
3. 在 Authentication → URL Configuration 将 Site URL 和允许的 Redirect URLs 都设置为 `littlesips://auth-callback`（精确地址，不使用通配符），避免默认 `localhost:3000`。App 注册及重发验证邮件时也会显式传入此地址；回跳只打开登录提示，不读取或保存链接中的令牌。电脑无法打开此地址时，验证完成后仍可回到手机手动登录。
4. 在 Authentication 启用 Email / Password。家庭由一人注册，完成邮箱验证后，所有家人登录同一个邮箱和密码。请不要开启每个账号只能维持一个会话的限制。Supabase 默认邮件服务有发送与收件限制；正式开放注册时应按官方指引设置自己的 SMTP，或先由后台创建并确认家庭账号。
5. 在 Edge Functions 部署 `supabase/functions/delete-family/index.ts`，函数名 `delete-family`；`verify_jwt=false` 是因为函数内会调用 Auth 验证 Bearer Token，并检查五分钟内的密码验证记录。保留 Supabase 自动配置的服务端环境值，管理员密钥只在函数服务端使用。
5. 在项目 Connect / API 页面取得 Project URL 和 publishable key（也兼容旧 anon key）。将它们填入主 App `Resources/Info.plist` 和小组件 `Widget/Info.plist` 的 `FamilyCloudURL`、`FamilyCloudPublicKey`；两处必须一致。**不能填 secret / service_role / 数据库密码**，这些值不应出现在 App 安装包中。
6. 重建并安装后，在「我的 → 登录家庭共享账号」登录。通过「导入这台手机原有的记录」可明确选择把本机记录合并到账号；本机日记独立保留，退出账号后可以看到。

## 同步行为

- App 在前台约每15秒刷新，也可手动同步；小组件刷新频率由 iOS 管理，打开 App 可立即刷新。
- 登录后，保存、修改和删除需联网。服务器确认成功后才更新缓存；失败时编辑页保留输入并提示重试。离线可读缓存。
- 按 UUID/稳定记录编号新增，不以客户端整个列表覆盖云端；按账号事务锁串行化「查重 → 新增」，防止两个设备同时新增漏过提示。
- 新增记录相差不超过30分钟（含边界、不同奶量也算）会先返回查重结果；只有再次明确确认才保存。补记按实际喂养时间判断；编辑和明确批量导入不走新记录提醒。
- 修改、删除携带看到该记录时的 revision；冲突时不覆盖，先刷新并让用户重新查看。相同编号与相同内容的新增重试可安全重放。
- 缓存带服务器 generation；后返回的旧快照不会覆盖较新快照。不同账号采用不同文件夹，登录不会自动上传本机数据。
- 登录令牌放在共享系统钥匙串，密码不落盘。组件操作需要系统身份验证；文件与令牌使用首次解锁后的系统保护，以供锁屏组件使用。

## 开通后的验收

先在专用测试项目执行 `tests.sql`（事务最后回滚），再在两台真机测试：同账号读取、不同账号隔离、同时新增、30分钟内重复确认、同条记录同时编辑、删除后旧手机编辑、断网未保存、退出与重新登录、注销后的登录失效。邮件与注销函数也需在真实服务上验收。当前源码附带的是本地模型/HTTP模拟测试；未开通项目之前不能替代真实联调。

官方参考：[密码登录](https://supabase.com/docs/guides/auth/passwords) · [RLS](https://supabase.com/docs/guides/database/postgres/row-level-security) · [Edge Functions 身份验证](https://supabase.com/docs/guides/functions/auth)
