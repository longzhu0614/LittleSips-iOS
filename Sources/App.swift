import SwiftUI
import UniformTypeIdentifiers

// Use the property-wrapper form of State, also supported on iOS 15.
typealias ViewState<Value> = SwiftUI.State<Value>

private let accent = SipsStyle.purple
@main struct LittleSipsApp: App {
    @StateObject private var store=Store()
    init(){SipsStyle.configureNavigation()}
    var body:some Scene { WindowGroup { DiaryHome().environmentObject(store).environment(\.locale,Locale(identifier:"zh_CN")).environment(\.timeZone,Diary.zone).tint(accent) } }
}

struct EntrySheet:Identifiable { let id=UUID(); var feed:Feed; var edit=false; var startVoice=false; var revision=0 }
struct Notice:Identifiable {let id=UUID();let text:String}
struct ExportFile:FileDocument {
    static let readableContentTypes:[UTType]=[.json,.commaSeparatedText]
    let bytes:Data
    init(_ bytes:Data){self.bytes=bytes}
    init(configuration:ReadConfiguration)throws{bytes=configuration.file.regularFileContents ?? Data()}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:bytes)}
}
struct DiaryHome:View {
    @EnvironmentObject private var store:Store
    @ViewState private var editor:EntrySheet?
    @ViewState private var message:Notice?
    @ViewState private var deleteRow:Feed?
    @ViewState private var selected=Date()
    @ViewState private var tab=0
    @ViewState private var exporting=false
    @ViewState private var importing=false
    @ViewState private var importConfirm=false
    @ViewState private var pending:[Feed]=[]
    @ViewState private var exportDoc:ExportFile?
    @ViewState private var kind:UTType = .json
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var dynamicType
    var body:some View {
        TabView(selection:$tab) {
            NavigationView { TimelineView(.periodic(from:.now,by:60)){context in dashboard(context.date)} }.tabItem{Label("今天",systemImage:"square.grid.2x2")}.tag(0)
            NavigationView { historyPage }.tabItem{Label("记录",systemImage:"clock.arrow.circlepath")}.tag(1)
            NavigationView { statsPage }.tabItem{Label("统计",systemImage:"chart.bar.xaxis")}.tag(2)
            NavigationView { myDiary.navigationTitle("我的日记").navigationBarTitleDisplayMode(.inline).toolbar{ToolbarItem(placement:.navigationBarTrailing){NavigationLink(destination:SettingsView()){Image(systemName:"gearshape").accessibilityLabel("设置")}}} }.tabItem{Label("我的",systemImage:"person.crop.circle")}.tag(3)
        }.navigationViewStyle(.stack)
        .sheet(item:$editor){item in Editor(initial:item){row,allow in try await store.save(row,isNew:!item.edit,expectedRevision:item.revision,allowDuplicate:allow)}.environment(\.timeZone,Diary.zone) }
        .alert(item:$message){n in Alert(title:Text("小口记"),message:Text(n.text),dismissButton:.default(Text("好")))}
        .confirmationDialog("删除这条记录？",isPresented:Binding(get:{deleteRow != nil},set:{if !$0{deleteRow=nil}}),titleVisibility:.visible,presenting:deleteRow){ r in
            Button("删除 " + String(r.volumeMl)+" ml 的记录",role:.destructive){Task{do{try await store.delete(r)}catch{report(error)}}}
            Button("保留",role:.cancel){}
        }
        .fileExporter(isPresented:$exporting,document:exportDoc,contentType:kind,defaultFilename:"小口记-"+Diary.label(Date(),"yyyy-MM-dd")){result in if case .failure(let e)=result{report(e)}}
        .fileImporter(isPresented:$importing,allowedContentTypes:[.json]){ result in
            do { let url=try result.get(); let access=url.startAccessingSecurityScopedResource();defer{if access{url.stopAccessingSecurityScopedResource()}}
                guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<=32*1024*1024 else{throw DiaryError.invalid("文件超过 32 MB。")}
                pending=try Diary.decode(Data(contentsOf:url));importConfirm=true
            } catch {report(error)}
        }
        .confirmationDialog("导入 "+String(pending.count)+" 条记录？已有编号将跳过。",isPresented:$importConfirm,titleVisibility:.visible){
            Button("确认导入"){let rows=pending;pending=[];Task{do{let n=try await store.merge(rows);message=Notice(text:"已新增 "+String(n)+" 条记录。")}catch{report(error)}}}
            Button("取消",role:.cancel){pending=[]}
        }
        .onOpenURL { url in
            if let text=AccountReturn.message(url) {
                store.reload();tab=3;message=Notice(text:text)
            } else if url == QuickRoute.voiceURL {
                store.reload();tab=0;editor=EntrySheet(feed:Feed(volumeMl:0),startVoice:true)
            } else if let amount=QuickRoute.amount(url) {
                store.reload();tab=0;editor=EntrySheet(feed:Feed(volumeMl:amount,source:"widget"))
            }
        }
        .onChange(of:phase){if $0 == .active {Task{await store.refresh()}}}
        .task {await store.refresh();while !Task.isCancelled {try? await Task.sleep(nanoseconds:15_000_000_000);if phase == .active {await store.refresh()}}}
    }
    private func page<Content:View>(@ViewBuilder content:()->Content)->some View {
        VStack(spacing:0){
            brandHeader
            ScrollView{content().padding(20).frame(maxWidth:680).frame(maxWidth:.infinity)}
                .safeAreaInset(edge:.bottom,spacing:0){recordBar}
        }.background(SipsStyle.background.ignoresSafeArea()).navigationBarHidden(true)
    }
    private var brandHeader:some View {
        HStack(spacing:10){
            BottleIcon().stroke(.white,style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)).frame(width:19,height:25).frame(width:35,height:37).background(SipsStyle.button).cornerRadius(12)
            Text("小口记").font(.system(.title3,design:.rounded).weight(.bold)).foregroundColor(SipsStyle.ink)
            Spacer(minLength:8)
            Button{if store.account != nil{Task{await store.refresh()}}else{store.reload()}}label:{
                HStack(spacing:5){if store.busy{ProgressView().scaleEffect(0.7)}else{Image(systemName:store.account == nil ? "iphone":"arrow.triangle.2.circlepath")};Text(syncLabel)}
                    .font(.caption).foregroundColor(SipsStyle.muted).padding(.vertical,12)
            }.buttonStyle(.plain).disabled(store.busy).accessibilityLabel(syncLabel+"，轻点刷新")
        }.padding(.horizontal,22).padding(.vertical,9).background(SipsStyle.card)
            .overlay(Divider().overlay(SipsStyle.border),alignment:.bottom)
    }
    private var syncLabel:String {
        if store.failure != nil{return "读取失败"}
        if store.account == nil{return "本机日记"}
        if store.busy{return "同步中…"}
        if store.syncError != nil{return "同步待重试"}
        return store.syncedAt == nil ? "等待同步":"云端已同步"
    }
    private var recordBar:some View {
        Group{if dynamicType.isAccessibilitySize{VStack(spacing:10){recordButtons}}else{HStack(spacing:10){recordButtons}}}
            .padding(.horizontal,20).padding(.top,10).padding(.bottom,8)
            .background(SipsStyle.background.opacity(0.97))
            .disabled(store.failure != nil)
    }
    @ViewBuilder private var recordButtons:some View {
        Button{editor=EntrySheet(feed:Feed(volumeMl:0,source:"voice"),startVoice:true)}label:{Label("语音记奶",systemImage:"mic")}.buttonStyle(SipsButtonStyle())
        Button{editor=EntrySheet(feed:Feed(volumeMl:0))}label:{Label("手动记录",systemImage:"plus")}.buttonStyle(SipsButtonStyle(primary:false))
    }
    private func heading(_ title:String,subtitle:String,date:Date?=nil)->some View {
        VStack(alignment:.leading,spacing:10){
            Text(subtitle).font(.caption).foregroundColor(SipsStyle.muted)
            Text(title).font(.system(.title2,design:.rounded).weight(.bold)).foregroundColor(SipsStyle.ink)
            if let date=date {Label(Diary.label(date,"M月d日 EEEE"),systemImage:"calendar").font(.caption).foregroundColor(SipsStyle.muted).padding(.horizontal,11).padding(.vertical,8).background(SipsStyle.card).cornerRadius(8)}
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,3)
    }
    @ViewBuilder private var statusNotices:some View {
        if let error=store.failure {notice(error,action:"重新读取"){store.reload()}}
        if store.account != nil,let error=store.syncError {notice(error,action:"重新同步"){Task{await store.refresh()}}}
    }
    private func notice(_ text:String,action:String,perform:@escaping()->Void)->some View {
        VStack(alignment:.leading,spacing:9){Label(text,systemImage:"exclamationmark.circle").font(.footnote);Button(action,action:perform).font(.footnote.weight(.semibold)).frame(minHeight:36)}
            .foregroundColor(SipsStyle.ink).frame(maxWidth:.infinity,alignment:.leading).padding(16).background(SipsStyle.peach).cornerRadius(14)
    }
    private func dashboard(_ now:Date)->some View {
        let rows=Diary.rows(store.feeds,now)
        return page{VStack(spacing:20){
            heading("每一小口，都好好记住。",subtitle:"陪伴宝宝的每一个日常",date:now)
            statusNotices
            totalCard(rows,title:"今日累计奶量")
            metricCards(rows)
            recordsPanel(Array(rows.prefix(5)),title:"今天的喂养记录",count:rows.count,showAll:true)
            undoRow
            lastFeedCard(now)
            weekChart(now)
            Label("好好记录，也别忘了照顾自己。",systemImage:"heart").font(.caption).foregroundColor(SipsStyle.muted).padding(.vertical,8)
        }}
    }
    private func totalCard(_ rows:[Feed],title:String)->some View {
        let total=rows.reduce(0){$0+$1.volumeMl}
        return HStack(spacing:0){VStack(alignment:.leading,spacing:12){
            HStack(spacing:7){BottleIcon().stroke(SipsStyle.heroInk,lineWidth:1.5).frame(width:13,height:19);Text(title).font(.subheadline)}.foregroundColor(SipsStyle.muted)
            HStack(alignment:.firstTextBaseline,spacing:7){Text(store.failure == nil ? String(total):"—").font(.system(size:58,weight:.semibold,design:.rounded)).minimumScaleFactor(0.5).lineLimit(1);Text("ml").font(.title3)}.foregroundColor(SipsStyle.heroInk)
            Text(rows.isEmpty ? "从第一小口开始记录":"来自 \(rows.count) 次用心的喂养").font(.caption).foregroundColor(SipsStyle.muted)
            Label("自动汇总 · 北京时间",systemImage:"checkmark").font(.caption).foregroundColor(SipsStyle.muted).padding(.top,3)
        }.frame(maxWidth:.infinity,alignment:.leading)
            if !dynamicType.isAccessibilitySize{BottleArt().frame(width:122).padding(.trailing,-12)}
        }.padding(22).frame(maxWidth:.infinity,minHeight:215,alignment:.leading)
            .background(LinearGradient(colors:[SipsStyle.lavender,SipsStyle.lavenderEnd],startPoint:.topLeading,endPoint:.bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius:20,style:.continuous))
    }
    private func metricCards(_ rows:[Feed])->some View {
        let m=SipsDay(rows:rows)
        return Group{if dynamicType.isAccessibilitySize{VStack(spacing:10){metrics(m)}}else{HStack(spacing:10){metrics(m)}}}
    }
    @ViewBuilder private func metrics(_ m:SipsDay)->some View {
        SipsMetric(title:"喂养次数",value:store.failure == nil ? String(m.count):"—",unit:"次")
        SipsMetric(title:"平均每次",value:store.failure == nil ? m.average:"—",unit:"ml")
        SipsMetric(title:"平均间隔",value:store.failure == nil ? m.interval:"—")
    }
    private var historyPage:some View {
        let rows=Diary.rows(store.feeds,selected)
        return page{VStack(spacing:20){
            heading("把每一份用心，留在这里。",subtitle:"喂养记录")
            statusNotices
            HStack(spacing:5){
                Button{moveDay(-1)}label:{Image(systemName:"chevron.left").frame(width:44,height:44)}.accessibilityLabel("前一天")
                DatePicker("选择记录日期",selection:$selected,in:...Date(),displayedComponents:.date).labelsHidden().frame(maxWidth:.infinity)
                Button{moveDay(1)}label:{Image(systemName:"chevron.right").frame(width:44,height:44)}.disabled(Diary.calendar.isDateInToday(selected)).accessibilityLabel("后一天")
                Button("今天"){selected=Date()}.font(.subheadline).frame(minWidth:44,minHeight:44)
            }.foregroundColor(SipsStyle.purple).padding(5).sipsCard()
            totalCard(rows,title:Diary.calendar.isDateInToday(selected) ? "今日累计奶量":Diary.label(selected,"M月d日")+"累计奶量")
            metricCards(rows)
            recordsPanel(rows,title:Diary.label(selected,"M月d日")+"的记录",count:rows.count)
            undoRow
        }}
    }
    private func moveDay(_ delta:Int){if let d=Diary.calendar.date(byAdding:.day,value:delta,to:selected){selected=min(d,Date())}}
    private func recordsPanel(_ rows:[Feed],title:String,count:Int,showAll:Bool=false)->some View {
        VStack(spacing:0){
            HStack{Text(title).font(.headline).foregroundColor(SipsStyle.ink);Text("\(count)").font(.caption).foregroundColor(SipsStyle.purple).padding(5).background(SipsStyle.lavenderEnd).cornerRadius(6);Spacer(minLength:0)
                if showAll{Button("查看全部"){selected=Date();tab=1}.font(.subheadline).foregroundColor(SipsStyle.purple).frame(minHeight:44)}
            }.padding(.horizontal,19).padding(.top,13).padding(.bottom,3)
            if rows.isEmpty {VStack(spacing:13){BottleIcon().stroke(SipsStyle.purple.opacity(0.6),lineWidth:1.7).frame(width:28,height:34).padding(16).background(SipsStyle.lavenderEnd).cornerRadius(20);Text("从第一小口开始记录").font(.subheadline.weight(.medium)).foregroundColor(SipsStyle.ink);Text("记下时间和奶量，让每一天的照顾更清楚。").font(.caption).foregroundColor(SipsStyle.muted).multilineTextAlignment(.center);Button("＋ 添加第一条记录"){editor=EntrySheet(feed:Feed(volumeMl:0))}.font(.subheadline).frame(minHeight:44)}.frame(maxWidth:.infinity).padding(24)}
            else {LazyVStack(spacing:0){ForEach(rows){r in
                FeedCardRow(feed:r,latest:r.id == rows.first?.id,edit:{editor=EntrySheet(feed:r,edit:true,revision:store.revision(r))},remove:{deleteRow=r})
                if r.id != rows.last?.id{Divider().overlay(SipsStyle.border)}
            }}.padding(.leading,19).padding(.trailing,7)}
            if showAll,count>rows.count{Button("查看今天全部 \(count) 条记录"){selected=Date();tab=1}.font(.subheadline).foregroundColor(SipsStyle.purple).frame(maxWidth:.infinity,minHeight:48).background(SipsStyle.lavenderEnd)}
        }.sipsCard()
    }
    @ViewBuilder private var undoRow:some View {
        if store.removed != nil {Button{Task{do{try await store.undo()}catch{report(error)}}}label:{Label("撤销刚才的删除",systemImage:"arrow.uturn.backward")}.buttonStyle(SipsButtonStyle(primary:false))}
    }
    private func lastFeedCard(_ now:Date)->some View {
        let latest=store.feeds.max(by:{$0.occurredAt<$1.occurredAt})
        return HStack(alignment:.top,spacing:13){Image(systemName:"clock").padding(.top,3);VStack(alignment:.leading,spacing:7){Text("距离上次喂养").font(.caption);Text(latest.map{SipsDay.elapsed(now.timeIntervalSince($0.occurredAt))} ?? "还没有记录").font(.system(.title2,design:.rounded).weight(.semibold));Text(latest.map{"上次 "+Diary.label($0.occurredAt,"M月d日 HH:mm")+" · \($0.volumeMl) ml"} ?? "添加记录后，会显示在这里").font(.caption)};Spacer(minLength:0);Image(systemName:"sparkle").font(.title2).opacity(0.35)}
            .foregroundColor(SipsStyle.mintInk).padding(21).frame(maxWidth:.infinity,alignment:.leading).background(SipsStyle.mint).cornerRadius(16)
    }
    private func weekDates(_ now:Date)->[Date]{(0..<7).compactMap{Diary.calendar.date(byAdding:.day,value:$0-6,to:now)}}
    private func weekChart(_ now:Date)->some View {
        let days=weekDates(now),totals=days.map{Diary.rows(store.feeds,$0).reduce(0){$0+$1.volumeMl}},maxTotal=max(1,totals.max() ?? 1)
        return VStack(alignment:.leading,spacing:18){
            HStack{Text("近 7 天奶量").font(.headline);Spacer();Text("ml").font(.caption).foregroundColor(SipsStyle.muted)}
            HStack(alignment:.bottom,spacing:8){ForEach(Array(days.enumerated()),id:\.offset){i,d in
                Button{selected=d;tab=1}label:{VStack(spacing:8){Text(totals[i]>0 ? String(totals[i]):"—").font(.caption2).minimumScaleFactor(0.5).lineLimit(1);VStack{Spacer(minLength:0);RoundedRectangle(cornerRadius:5).fill(i == 6 ? SipsStyle.purple.opacity(0.65):SipsStyle.purple.opacity(0.22)).frame(width:22,height:max(2,96*CGFloat(totals[i])/CGFloat(maxTotal)))}.frame(height:96);Text(i == 6 ? "今天":Diary.label(d,"M/d")).font(.caption2)}.foregroundColor(SipsStyle.muted).frame(maxWidth:.infinity).contentShape(Rectangle())}.buttonStyle(.plain).accessibilityLabel(Diary.label(d,"M月d日")+"，\(totals[i])毫升，查看记录")
            }}
            HStack(spacing:5){Circle().fill(SipsStyle.purple.opacity(0.6)).frame(width:6,height:6);Text("每日累计奶量");Spacer();Text("点击查看当日记录")}.font(.caption2).foregroundColor(SipsStyle.muted)
        }.padding(20).sipsCard()
    }
    private var statsPage:some View {
        let now=Date(),days=weekDates(now),rows=days.flatMap{Diary.rows(store.feeds,$0)},count=days.filter{!Diary.rows(store.feeds,$0).isEmpty}.count
        return page{VStack(spacing:20){
            heading("小小的记录，是满满的爱。",subtitle:"奶量统计 · 最近 7 天")
            statusNotices
            Group{if dynamicType.isAccessibilitySize{VStack(spacing:10){periodMetrics(rows,days:count)}}else{HStack(spacing:10){periodMetrics(rows,days:count)}}}
            weekChart(now)
            VStack(spacing:0){HStack{Text("每日汇总").font(.headline);Spacer();Button{export(.commaSeparatedText)}label:{Label("导出",systemImage:"square.and.arrow.up").font(.subheadline).frame(minHeight:44)}}.foregroundColor(SipsStyle.ink).padding(.horizontal,19).padding(.top,12)
                HStack{tableText("日期",leading:true);tableText("奶量 ml");tableText("次数");tableText("均量 ml")}.font(.caption).foregroundColor(SipsStyle.muted).padding(.vertical,12).padding(.horizontal,20)
                ForEach(days.reversed(),id:\.self){d in let m=SipsDay(rows:Diary.rows(store.feeds,d))
                    Divider().overlay(SipsStyle.border).padding(.horizontal,18)
                    Button{selected=d;tab=1}label:{HStack{tableText(Diary.calendar.isDateInToday(d) ? "今天":Diary.label(d,"M/d"),leading:true);tableText(m.count>0 ? String(m.total):"—");tableText(m.count>0 ? String(m.count):"—");tableText(m.average)}.font(.system(.subheadline,design:.rounded)).foregroundColor(SipsStyle.heroInk).padding(.horizontal,20).padding(.vertical,19)}.buttonStyle(.plain)
                }
                Text("未记录的日期不代表没有喂养。按北京时间汇总。").font(.caption).foregroundColor(SipsStyle.muted).frame(maxWidth:.infinity,alignment:.leading).padding(20)
            }.sipsCard()
        }}
    }
    @ViewBuilder private func periodMetrics(_ rows:[Feed],days:Int)->some View{SipsMetric(title:"7 天累计",value:String(rows.reduce(0){$0+$1.volumeMl}),unit:"ml");SipsMetric(title:"喂养次数",value:String(rows.count),unit:"次");SipsMetric(title:"记录天数",value:String(days),unit:"/ 7")}
    private func tableText(_ value:String,leading:Bool=false)->some View {Text(value).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth:.infinity,alignment:leading ? .leading:.trailing)}
    private var myDiary:some View {
        ScrollView{VStack(alignment:.leading,spacing:22){
            heading("把每一份记录，妥善保存。",subtitle:"小宝的喂养日记")
            NavigationLink(destination:FamilyAccountView()){
                HStack(spacing:13){Image(systemName:"person.2.fill").font(.title2).foregroundColor(SipsStyle.purple).frame(width:49,height:49).background(SipsStyle.lavenderEnd).cornerRadius(15);VStack(alignment:.leading,spacing:6){Text(store.account == nil ? "登录家庭共享账号":"家庭共享账号").font(.headline).foregroundColor(SipsStyle.ink);Text(store.account?.email ?? "家人一起记，共用一份日记").font(.caption).foregroundColor(SipsStyle.muted)};Spacer(minLength:0);Image(systemName:"chevron.right").font(.caption).foregroundColor(SipsStyle.muted)}.padding(20).sipsCard()
            }.buttonStyle(.plain)
            if store.account != nil {Button{Task{await store.refresh()}}label:{Label(store.busy ? "同步中…":"立即同步",systemImage:"arrow.triangle.2.circlepath")}.buttonStyle(SipsButtonStyle(primary:false)).disabled(store.busy)}
            VStack(alignment:.leading,spacing:0){Text("备份与迁移").font(.headline).foregroundColor(SipsStyle.ink).padding(20)
                backupRow("导出 JSON 备份",icon:"square.and.arrow.up"){export(.json)}
                Divider().padding(.horizontal,20)
                backupRow("导出 CSV 表格",icon:"tablecells"){export(.commaSeparatedText)}
                Divider().padding(.horizontal,20)
                backupRow("导入 JSON 备份",icon:"square.and.arrow.down"){importing=true}
            }.sipsCard().disabled(store.failure != nil || store.busy)
            HStack{Spacer();Label("为每一份用心而记录",systemImage:"heart").font(.caption).foregroundColor(SipsStyle.muted);Spacer()}.padding(.vertical,10)
        }.padding(20).frame(maxWidth:680).frame(maxWidth:.infinity)}.background(SipsStyle.background.ignoresSafeArea())
    }
    private func backupRow(_ title:String,icon:String,action:@escaping()->Void)->some View {
        Button(action:action){HStack{Label(title,systemImage:icon);Spacer();Image(systemName:"chevron.right").font(.caption)}.foregroundColor(SipsStyle.purple).padding(.horizontal,20).padding(.vertical,18).contentShape(Rectangle())}.buttonStyle(.plain)
    }
    private func report(_ e:Error){if (e as NSError).code != NSUserCancelledError{message=Notice(text:e.localizedDescription)}}
    private func export(_ t:UTType){do{kind=t;exportDoc=try ExportFile(t == .json ? Diary.encode(store.feeds) : Data(Diary.csv(store.feeds).utf8));exporting=true}catch{report(error)}}
}

struct Editor:View{
    let initial:EntrySheet; let onSave:(Feed,Bool)async throws->Void
    @ViewState private var raw:String; @ViewState private var when:Date; @ViewState private var note:String; @ViewState private var error=""
    @ViewState private var saving=false
    @ViewState private var duplicate:PossibleDuplicate?
    @ViewState private var confirmDuplicate=false
    @StateObject private var voice=Voice()
    @ViewState private var usedVoice=false
    @ViewState private var started=false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    init(initial:EntrySheet,onSave:@escaping(Feed,Bool)async throws->Void){ self.initial=initial; self.onSave=onSave;_raw=State(initialValue:initial.feed.volumeMl>0 ? String(initial.feed.volumeMl) : "");_when=State(initialValue:initial.feed.occurredAt);_note=State(initialValue:initial.feed.note) }
    var body:some View {NavigationView{
        ScrollView{VStack(alignment:.leading,spacing:20){
            VStack(alignment:.leading,spacing:7){Text(initial.edit ? "让记录更准确":"记录宝宝的一小口").font(.caption).foregroundColor(SipsStyle.muted);Text(initial.edit ? "编辑喂养记录":"记下这一顿").font(.title2.weight(.bold)).foregroundColor(SipsStyle.ink)}
            VStack(alignment:.leading,spacing:14){
                HStack{Text("本次实际喝奶量").font(.subheadline.weight(.medium));Spacer();Text("ml").font(.caption).foregroundColor(SipsStyle.muted)}
                HStack(alignment:.firstTextBaseline,spacing:10){TextField("0",text:$raw).keyboardType(.numberPad).multilineTextAlignment(.center).font(.system(size:48,weight:.semibold,design:.rounded)).foregroundColor(SipsStyle.heroInk).accessibilityLabel("实际喝下的奶量，毫升");Text("ml").font(.title3).foregroundColor(SipsStyle.muted)}.padding(16).background(SipsStyle.lavenderEnd).cornerRadius(13)
                LazyVGrid(columns:[GridItem(.adaptive(minimum:57),spacing:7)],spacing:8){ForEach([30,60,90,120,150],id:\.self){n in
                    Button{raw=String(n)}label:{Text("\(n) ml").font(.caption).frame(maxWidth:.infinity,minHeight:44).background(raw == String(n) ? SipsStyle.lavender:SipsStyle.card).cornerRadius(8).overlay(RoundedRectangle(cornerRadius:8).stroke(SipsStyle.border,lineWidth:1))}.buttonStyle(.plain).foregroundColor(SipsStyle.purple)
                }}
                Text("按实际喝下的奶量记录，核对后保存。").font(.caption).foregroundColor(SipsStyle.muted)
            }.padding(18).sipsCard()
            VStack(alignment:.leading,spacing:13){
                HStack{Text("喂奶时间").font(.subheadline.weight(.medium));Spacer();Text("北京时间").font(.caption).foregroundColor(SipsStyle.muted)}
                DatePicker("喂养时间",selection:$when,in:...Date()).labelsHidden()
                Divider().padding(.vertical,5)
                HStack{Text("备注").font(.subheadline.weight(.medium));Spacer();Text("选填").font(.caption).foregroundColor(SipsStyle.muted)}
                TextField("记录一下宝宝的状态…",text:$note).font(.body).padding(12).background(SipsStyle.background).cornerRadius(10).accessibilityLabel("备注，选填")
            }.padding(18).sipsCard()
            VStack(alignment:.leading,spacing:13){
                HStack(spacing:12){Button{if voice.listening{voice.finish()}else{voice.start()}}label:{Image(systemName:voice.listening ? "stop.fill":"mic").font(.title3).foregroundColor(.white).frame(width:48,height:48).background(SipsStyle.button).clipShape(Circle())}.accessibilityLabel(voice.listening ? "结束录音":"开始语音录入");VStack(alignment:.leading,spacing:5){Text(voice.listening ? "正在听你说…":"语音录入").font(.subheadline.weight(.semibold));Text("试着说“九十毫升”").font(.caption).foregroundColor(SipsStyle.muted)}}
                if !voice.hint.isEmpty{Text(voice.hint).font(.footnote).foregroundColor(SipsStyle.muted)}
                if !voice.words.isEmpty{Text("识别文字："+voice.words).font(.footnote);if let n=Diary.spoken(voice.words){Button("填入 \(n) ml"){voice.stop();raw=String(n);usedVoice=true}.buttonStyle(SipsButtonStyle(primary:false))}else{Text("未识别到唯一奶量，请重试或手动输入。").font(.footnote).foregroundColor(SipsStyle.muted)}}
            }.padding(18).sipsCard()
            if !error.isEmpty{Label(error,systemImage:"exclamationmark.circle").font(.footnote).foregroundColor(.red).padding(15).frame(maxWidth:.infinity,alignment:.leading).background(SipsStyle.peach).cornerRadius(12)}
        }.foregroundColor(SipsStyle.ink).padding(20).frame(maxWidth:680).frame(maxWidth:.infinity)}
            .disabled(saving).background(SipsStyle.background.ignoresSafeArea())
            .safeAreaInset(edge:.bottom){Button{save()}label:{Label(saving ? "正在保存…":"确认并保存",systemImage:saving ? "ellipsis":"checkmark")}.buttonStyle(SipsButtonStyle()).disabled(voice.listening || saving).padding(.horizontal,20).padding(.vertical,10).background(SipsStyle.background)}
            .navigationTitle(initial.edit ? "编辑喂养":"记一笔").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}.disabled(saving)}}
    }.navigationViewStyle(.stack)
    .interactiveDismissDisabled(saving)
    .alert("可能重复记录",isPresented:$confirmDuplicate){
        Button("返回检查",role:.cancel){}
        Button("仍然记录"){if let row=duplicate?.candidate{persist(row,allow:true)}}
    }message:{Text(duplicate?.errorDescription ?? "30分钟内已有记录，是否仍然保存？")}
    .onAppear{if initial.startVoice && !started{started=true;voice.start()}}
    .onDisappear{voice.stop()}.onChange(of:phase){if $0 == .background {voice.stop()}}}
    private func save(){guard let n=Diary.volume(raw) else{error="请输入 1～1000 之间的整数奶量。";return}
        var r=initial.feed;r.volumeMl=n;r.occurredAt=when;r.note=note.trimmingCharacters(in:.whitespacesAndNewlines)
        if !initial.edit{r.source=usedVoice ? "voice" : initial.feed.source=="widget" ? "widget" : "manual"}
        persist(r,allow:false)
    }
    private func persist(_ row:Feed,allow:Bool){
        saving=true;error=""
        Task{do{try await onSave(row,allow);saving=false;dismiss()}
            catch let e as PossibleDuplicate{saving=false;duplicate=e;confirmDuplicate=true}
            catch{saving=false;self.error=error.localizedDescription}}
    }
}
