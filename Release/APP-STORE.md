# 小口记 1.0 · 上架准备

## 先做一次真机验收

| 测试 | 预期 |
| --- | --- |
| 新安装、首次打开、主屏幕搜索「小口记」 | 日记为空；能添加小号和中号组件 |
| iOS 17+，退出 App 后点「记 60」 | 不打开 App；返回日记多一条当前时间 60 ml 记录，今日总量增加 60 |
| 两秒内再连点同一预设；稍后再记一笔 | 同一奶量快速连点只落一笔；两秒后可独立新增 |
| iOS 15/16，点预设再取消 | 跳转到表单；取消不落库；再次打开确认后只新增一条 |
| 中号组件点「说奶量」，普通话说「九十毫升」 | 进入原生表单，核对并填入、确认后保存；拒绝权限或不可用时可手填 |
| 手动输入非预设值；补记前一天；修改、左滑删除、撤销 | 时间、奶量和对应日期统计均正确 |
| 从旧版导入同一份 JSON 两次，导出文件、重启 | 原数据保留；第二次跳过已有编号，数据重启仍在 |
| 离线、深色模式、大字号、午夜前后 | 手动和快捷记录不需要网络；快捷按钮可读；日期按北京时间划分 |

签名后的 TestFlight 测试尤其要核实：主 App 和组件有同一 App Group，且安装包内包含扩展；如果开发构建正常而 TestFlight 不见组件，核查两个分发描述文件中的组授权。不使用真实宝宝记录做公开截图。

## App Store Connect

1. 使用加入 Apple Developer Program 的团队。确认该团队的 App ID、扩展 ID 与共享组；在 App Store Connect 新建 iOS App，选择与主 App 完全一致的 Bundle ID。主语言可用简体中文，SKU 可用内部自定值。
2. 关联真实支持联系方式，准备公开可访问的技术支持 URL 和隐私政策 URL；核对本目录的政策草稿后发布到自己控制的地址，并填写 App Store Connect。将同一隐私政策地址填写到工程 **Resources/Info.plist → PrivacyPolicyURL**（字符串），App 的「备份 → 隐私与存储」会显示在线链接。上架时补齐支持信息、年龄分级、隐私问卷、类别、分发地区与审核联系资料。若选择中国大陆等市场，以该地区在 App Store Connect 中显示的额外材料要求为准。
3. 用最终配置在真机验证，拍摄实际 App 和组件截图；截图只使用虚构喂养记录。确保版本号和构建号正确，重复上传时递增构建号，并保持主 App 与扩展一致。
4. Xcode 选择 **LittleSips → Any iOS Device (arm64) → Product → Archive**。Organizer 中选择 **Distribute App → App Store Connect**，验证并上传签名构建。先通过 TestFlight 验收，再将选中的构建和商店资料提交 App Review。可选择审核通过后手动发布。

## 商店文案草稿

- 名称：小口记（以 App Store Connect 名称可用性为准）
- 副标题：主屏幕一键记奶量
- 描述：小口记帮助家长记录宝宝实际喝下的奶量。把「快捷记奶」放在 iPhone 主屏幕，在支持的系统上，轻点一次就记下本次奶量和时间。随时查看今天喝了多少、最近一次是什么时候，也可以补记、编辑或导出记录。不用注册，数据保存在本机。语音填写需设备支持离线普通话识别。
- 审核备注：无需测试账号。首次打开主 App 后添加中号「快捷记奶」组件。在 iOS 17 或以上点「记 60」后回到 App，今天页会有一条 60 ml 记录；在 iOS 15、16 上会先打开确认表单。语音权限只在使用语音时请求，可始终使用手动录入。

官方指引：[分发与 TestFlight](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases) · [App Store 提交](https://developer.apple.com/app-store/submitting/) · [审核要求](https://developer.apple.com/app-store/review/) · [隐私资料](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)

## 1.1 增量验收与发布门禁

- 先完成 Backend/README.md 的真实云端开通；配置两端相同的 Project URL / publishable key，执行 SQL 测试并在两台手机联调后才能对外宣称家庭同步可用。
- 审核需提供可登录的专用测试账号与喂养示例。邮箱验证、邮件发送和账号注销必须实际可用；测试注销应使用可丢弃账号，不能使用真实家庭账号。
- 在真实锁屏添加圆形、矩形、单行组件；分别验证身份认证、30分钟内重复转核对、超过30分钟的快捷记录和旧系统打开表单。
- 切换到无记录的另一个账号时不能看到前一个账号记录；返回本机模式后原有本机记录应仍在。
- 隐私政策和商店隐私问卷应体现家庭账号邮箱、喂养记录的云端处理与账号删除；更新截图与支持页面。
