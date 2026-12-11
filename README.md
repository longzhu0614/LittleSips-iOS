# 小口记 · 原生 iPhone 1.3

SwiftUI 原生 App，包含主屏幕和锁屏 WidgetKit 扩展。主 App 最低 iOS 15；锁屏小组件最低 iOS 16.1，交互按钮最低 iOS 17。无需服务器即可使用本机日记；家庭共享需要先开通 Supabase 托管项目。

## 1.1 改动

- 新增记录与已有记录的喂养时间相隔不超过30分钟（含边界、不同奶量也算），先显示上次的时间与奶量，再选择「返回检查」或「仍然记录」。编辑原记录不触发；明确的批量导入不逐条弹窗。
- 主屏幕组件遇到疑似重复时打开原生核对表单。后台操作也会重新查重，禁止直接穿过提醒保存。
- 锁屏可添加「锁屏记奶」，支持圆形、矩形、单行入口。iOS 要求验证身份时需 Face ID 或密码，不绕过手机锁定；语音仍在原生表单内录入。
- 「我的」页仅保留家庭账号、同步入口和备份操作。详细的隐私、存储、小组件帮助、账号注销移至右上角齿轮设置。
- 家庭账号使用邮箱和密码；家人登录同一账号，读取同一份云端记录。密码不落盘，令牌放在系统钥匙串。本机记录不会自动上传，登录后可明确选择合并。

## 当前状态

本机功能与家庭登录接入已实现，Supabase Project URL 与 publishable key 已配置到两个 Target。2026-11-23 通过只读请求验证：邮箱登录可用、注册需要邮箱验证，记录表与 diary_snapshot 函数存在，匿名访问返回权限拒绝。尚未完成真实家庭账号登录、多设备读写与邮件投递联调。delete-family 云端函数尚未部署，因此本版暂不启用注销按钮，不能作为完成 App Store 审核准备的版本。

联网家庭模式：前台约15秒刷新，也可手动同步。保存、修改、删除需云端确认，断网不会显示为已保存。服务端按账号隔离并逐条写入；修改时检查 revision，同一条的并发修改不会静默覆盖；查重和新增由同一事务保护。收到较旧的快照不会覆盖本机较新的缓存。

## 安装与保留数据

1. Xcode 打开 `LittleSips.xcodeproj`，选 Scheme `LittleSips`。
2. 主 Target `LittleSips` 与扩展 `LittleSipsWidget` 选择同一开发团队，使用自动签名。默认 Bundle ID 为 `com.longzhu.littlesips` / `.widget`，App Group 为 `group.com.longzhu.littlesips`；共享钥匙串由同一前缀和 App ID 组成。
3. 升级已有手机时保留 Bundle ID、开发团队及 App Group；直接运行覆盖安装，**不要卸载旧版**。本机旧记录文件兼容读取。
4. 连接并解锁 iPhone，选择该设备，按 ⌘R。个人测试签名会到期，需要重新签名安装；正式分发使用 Apple Developer Program 的团队。

主屏幕：长按空白处 → 添加小组件 → 小口记 → 快捷记奶。锁屏：长按锁屏 → 自定义 → 锁定屏幕 → 时间下方添加小组件 → 小口记 → 锁屏记奶。添加后测试记录只用虚构数据，勿污染真实日记。

## 检查

在 Mac 上运行：

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun --sdk macosx swiftc -swift-version 5 Sources/Diary.swift Shared/Journal.swift Tests/main.swift -o /tmp/sips-check
/tmp/sips-check
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library Sources/Diary.swift Shared/Journal.swift Shared/Cloud.swift Tests/CloudWireChecks.swift -o /tmp/sips-cloud-check
/tmp/sips-cloud-check
```

模型/存储测试覆盖时区、旧 JSON 迁移、30分钟边界、不同奶量确认、确认后保存、并发写入、损坏保护与乱序缓存。HTTP 模拟测试覆盖身份头、快照编码、会话过期字段、服务端错误与断网。`Backend/tests.sql` 为真实测试项目准备；未开通云端前尚未执行，不能视为已完成真实云端联调。

App Store 准备见 [Release/APP-STORE.md](Release/APP-STORE.md)。

## 1.3（5）界面

按第一版 `milk-diary-mobile.jpg` 的设计恢复淡紫色奶量卡、奶瓶矢量插画、三格统计和固定记录按钮，全部由 SwiftUI 原生实现。底部为今天、记录、统计、我的；设置仍位于我的页面右上角。支持系统深色模式和大字模式，最低系统仍为 iOS 15。
