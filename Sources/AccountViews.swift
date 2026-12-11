import SwiftUI

struct FamilyAccountView:View {
    @EnvironmentObject private var store:Store
    @ViewState private var email=""
    @ViewState private var password=""
    @ViewState private var registering=false
    @ViewState private var working=false
    @ViewState private var message=""
    @ViewState private var confirmImport=false
    @ViewState private var confirmLogout=false
    var body:some View {Form {
        if let account=store.account {
            Section("家庭共享账号"){Label(account.email,systemImage:"person.2.fill");Text("家人在其他手机登录同一个邮箱和密码，即可共用喂养日记。").font(.footnote).foregroundColor(.secondary)}
            Section("同步") {
                if let date=store.syncedAt{LabeledContentCompat(title:"最近更新",value:Diary.label(date,"M月d日 HH:mm"))}
                Button(store.busy ? "同步中…" : "立即同步"){Task{await store.refresh()}}.disabled(store.busy)
                if let error=store.syncError{Text(error).font(.footnote).foregroundColor(.red)}
                Text("联网时会自动同步；离线可查看已有记录，新增、修改、删除需连接网络后再提交。").font(.footnote).foregroundColor(.secondary)
            }
            Section {Button("导入这台手机原有的记录"){confirmImport=true}}
            Section {Button("退出家庭账号",role:.destructive){confirmLogout=true}}
        } else {
            Section(header:Text("和家人一起记"),footer:Text("一位家人注册后，其他人使用同一个账号登录。也可以继续使用本机日记。")) {
                TextField("邮箱",text:$email).keyboardType(.emailAddress).textContentType(.username).autocapitalization(.none).disableAutocorrection(true)
                SecureField("密码",text:$password).textContentType(registering ? .newPassword : .password)
            }
            if CloudConfiguration.current != nil {
                Section {
                    Button(working ? "正在处理…" : registering ? "注册家庭账号" : "登录并共享"){authenticate()}.disabled(working || email.isEmpty || password.isEmpty)
                    if !registering {Button("重新发送验证邮件"){resend()}.disabled(working || email.isEmpty)}
                    Button(registering ? "已有账号，去登录" : "还没有账号？创建一个"){registering.toggle();message=""}.disabled(working)
                }
            } else {Section{Text("家庭共享服务尚未开通。当前记录仍保存在本机，服务开通后可从这里登录并导入已有记录。").foregroundColor(.secondary)}}
        }
        if !message.isEmpty{Section{Text(message).font(.footnote)}}
    }.navigationTitle("家庭共享").disabled(working)
    .confirmationDialog("把本机日记合并到家庭账号？",isPresented:$confirmImport,titleVisibility:.visible){
        Button("确认合并"){working=true;Task{do{let n=try await store.merge(Journal.guest().read());message="已合并 \(n) 条记录。"}catch{message=error.localizedDescription};working=false}}
        Button("取消",role:.cancel){}
    }message:{Text("原有本机记录会保留，云端已有编号会跳过。")}
    .confirmationDialog("退出家庭账号？",isPresented:$confirmLogout,titleVisibility:.visible){
        Button("退出账号",role:.destructive){working=true;Task{do{try await store.signOut()}catch{message=error.localizedDescription};working=false}}
        Button("取消",role:.cancel){}
    }message:{Text("退出后切回这台手机原有的本机日记，不会删除家庭云端记录。")}}
    private func resend(){
        let address=email.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard address.contains("@") else{message="请先填写注册时使用的邮箱。";return}
        working=true;message=""
        Task{do{try await FamilyCloud.shared.resendSignup(email:address);message="验证邮件已申请发送。请检查邮箱，建议在手机上打开。"}catch{message=error.localizedDescription};working=false}
    }
    private func authenticate(){
        let address=email.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard address.contains("@") else{message="请填写有效邮箱。";return}
        guard !registering || password.count>=12 else{message="注册密码请至少填写12个字符。";return}
        working=true;message=""
        Task{do{let ok=try await store.signIn(email:address,password:password,register:registering);password=""
            if ok{await store.refresh();message="已登录。若需要共享原有记录，请点选合并本机记录。"}
            else{message="注册申请已提交，请在手机上打开验证邮件。验证后回到这里登录；在电脑上打开的链接即使无法返回 App，也可回手机直接登录。";registering=false}
        }catch{message=error.localizedDescription};working=false}
    }
}
struct LabeledContentCompat:View {
    let title:String;let value:String
    var body:some View{HStack{Text(title);Spacer();Text(value).foregroundColor(.secondary)}}
}
struct SettingsView:View {
    @EnvironmentObject private var store:Store
    var body:some View{List {
        Section("账号"){NavigationLink("家庭共享",destination:FamilyAccountView())}
        Section("快捷记录") {
            NavigationLink("添加主屏幕与锁屏小组件") {HelpText(title:"快捷记录",text:"主屏幕：长按空白处，添加「小口记 · 快捷记奶」。\n\n锁屏：长按锁屏，点自定义，选择锁定屏幕，在时间下方添加「小口记 · 锁屏记奶」。需要 iOS 16.1 或以上。\n\niOS 17 起可点预设奶量快速记录；需要验证身份时，按系统提示使用 Face ID 或密码。旧系统会打开确认页。\n\n30分钟内已有记录时，会提示可能重复，确认后才保存。语音录入会打开 App，核对后保存。")}
            LabeledContentCompat(title:"重复提醒",value:"30分钟内询问")
        }
        Section("隐私与数据") {
            NavigationLink("存储与备份",destination:HelpText(title:"存储与备份",text:"本机日记与家庭账号分开保存，切换账号不会混合记录。登录家庭账号后，记录保存在家庭云端；同步完成后其他手机可查看。退出不会删除云端记录。\n\nJSON 可用于迁移，CSV 可在表格软件中查看。卸载或换机前请导出本机记录并妥善保存。"))
            NavigationLink("隐私政策",destination:HelpText(title:"隐私政策",text:"使用家庭共享需要邮箱和登录凭据。喂养时间、奶量和备注会发送到所配置的云端服务，以供同一账号的家人共享；本机模式不上传这些记录。登录令牌保存在系统钥匙串，App 不保存明文密码。\n\n语音只使用支持的设备端普通话识别，不保存录音。可在系统设置中撤销权限。\n\n导出文件由你选择保存位置。账号注销会删除该家庭账号及云端记录；其他设备上的缓存和已导出文件可能仍需自行清理。"))
            if let value=Bundle.main.object(forInfoDictionaryKey:"PrivacyPolicyURL") as? String,let url=URL(string:value),url.scheme=="https"{Link("在线隐私政策",destination:url)}
        }
        if store.account != nil {Section{
            if Bundle.main.object(forInfoDictionaryKey:"FamilyCloudDeleteEnabled") as? Bool == true {NavigationLink("注销家庭账号",destination:DeleteFamilyView()).foregroundColor(.red)}
            else {Text("账号注销服务尚在配置中，请联系应用维护者处理。").font(.footnote).foregroundColor(.secondary)}
        }}
        Section("关于"){LabeledContentCompat(title:"小口记",value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.2")}
    }.navigationTitle("设置")}
}
struct HelpText:View {
    let title:String;let text:String
    var body:some View{ScrollView{Text(text).frame(maxWidth:.infinity,alignment:.leading).padding()}.navigationTitle(title)}
}
struct DeleteFamilyView:View {
    @EnvironmentObject private var store:Store
    @Environment(\.dismiss) private var dismiss
    @ViewState private var password=""
    @ViewState private var confirm=false
    @ViewState private var busy=false
    @ViewState private var error=""
    var body:some View{Form {
        Section{Text("注销会永久删除这个家庭账号和云端喂养记录，所有家人都会失去该账号的访问权限。建议先导出 JSON 备份。")}
        Section("验证密码"){SecureField("当前家庭账号密码",text:$password)}
        if !error.isEmpty{Text(error).foregroundColor(.red)}
        Button(busy ? "正在注销…" : "注销整个家庭账号",role:.destructive){confirm=true}.disabled(password.isEmpty || busy)
    }.navigationTitle("注销家庭账号").interactiveDismissDisabled(busy)
    .confirmationDialog("永久注销整个家庭账号？",isPresented:$confirm,titleVisibility:.visible){
        Button("确认永久注销",role:.destructive){busy=true;Task{do{try await store.deleteAccount(password:password);password="";dismiss()}catch{self.error=error.localizedDescription};busy=false}}
        Button("取消",role:.cancel){}
    }}
}
