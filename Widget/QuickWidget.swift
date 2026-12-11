import SwiftUI
import WidgetKit

struct QuickEntry:TimelineEntry {
    let date:Date
    let today:Int?
    let latest:Feed?
    let needsConfirmation:Bool
}
struct QuickProvider:TimelineProvider {
    func placeholder(in context:Context)->QuickEntry{QuickEntry(date:Date(),today:180,latest:Feed(volumeMl:60),needsConfirmation:true)}
    func getSnapshot(in context:Context,completion:@escaping(QuickEntry)->Void){completion(context.isPreview ? placeholder(in:context):entry())}
    func getTimeline(in context:Context,completion:@escaping(Timeline<QuickEntry>)->Void){
        Task{
            // Widget refreshes are budgeted by iOS; app foreground refresh and
            // successful writes also ask WidgetKit to reload this timeline.
            if (try? Journal.identity()) != nil {try? await FamilyCloud.shared.refresh()}
            let now=Date(),midnight=Diary.calendar.date(byAdding:.day,value:1,to:Diary.calendar.startOfDay(for:now))!
            let refresh=min(midnight,now.addingTimeInterval(15*60))
            completion(Timeline(entries:[entry()],policy:.after(refresh)))
        }
    }
    private func entry()->QuickEntry{
        let now=Date();guard let rows=try? Journal.shared().read() else{return QuickEntry(date:now,today:nil,latest:nil,needsConfirmation:true)}
        let candidate=Feed(occurredAt:now,volumeMl:60)
        return QuickEntry(date:now,today:Diary.rows(rows,now).reduce(0){$0+$1.volumeMl},latest:rows.max{$0.occurredAt<$1.occurredAt},needsConfirmation:Diary.nearby(rows,to:candidate) != nil)
    }
}
private struct QuickView:View{
    @Environment(\.widgetFamily) var family
    let entry:QuickEntry
    private let plum=Color(red:0.39,green:0.28,blue:0.58)
    var body:some View{
        if #available(iOS 17.0,*) {panel.containerBackground(for:.widget){Color(uiColor:.systemBackground)}}
        else{panel.padding().background(Color(uiColor:.systemBackground))}
    }
    var panel:some View {VStack(alignment:.leading,spacing:4){
        HStack{Label("小口记",systemImage:"drop.fill").font(.caption.bold()).foregroundColor(plum)
            if family == .systemMedium{Spacer();Link(destination:QuickRoute.voiceURL){Label("说奶量",systemImage:"mic.fill").font(.caption.bold())}.foregroundColor(plum)}}
        if let volume=entry.today{Text("今天 \(volume) ml").font(.headline).privacySensitive()}else{Text("请解锁后查看").font(.caption)}
        if let row=entry.latest{Text("上次 "+Diary.label(row.occurredAt,"M/d HH:mm")+" · \(row.volumeMl) ml").font(.caption2).lineLimit(1).minimumScaleFactor(0.8).foregroundColor(.secondary).privacySensitive()}
        Spacer(minLength:3)
        HStack(spacing:5){ForEach(family == .systemSmall ? [60,90]:QuickRoute.presets,id:\.self){ml in action(ml)}}
        Text(entry.needsConfirmation ? "30分钟内有记录 · 点开核对":"单位 ml · 点按记录").font(.caption2).foregroundColor(.secondary)
    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading).widgetURL(QuickRoute.url(60))}
    @ViewBuilder private func action(_ ml:Int)->some View{
        if #available(iOS 17.0,*),!entry.needsConfirmation{
            Button(intent:LogMilkIntent(amount:ml)){Text("记\(ml)").font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth:.infinity,minHeight:32)}.buttonStyle(.bordered).tint(plum).accessibilityLabel("记录 \(ml) 毫升")
        }else{Link(destination:QuickRoute.url(ml)){Text("记\(ml)").font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth:.infinity,minHeight:32)}.foregroundColor(plum)}
    }
}
struct QuickWidget:Widget {
    var body:some WidgetConfiguration{
        StaticConfiguration(kind:"LittleSipsQuick",provider:QuickProvider()){QuickView(entry:$0)}.configurationDisplayName("快捷记奶").description("查看今日奶量，快速记录。").supportedFamilies([.systemSmall,.systemMedium])
    }
}
@available(iOS 16.0,*)
private struct LockMilkView:View {
    @Environment(\.widgetFamily) var family
    let entry:QuickEntry
    var body:some View{
        if #available(iOS 17.0,*){content.containerBackground(for:.widget){Color.clear}}
        else{content}
    }
    @ViewBuilder private var content:some View{
        switch family {
        case .accessoryInline:Label("小口记 · 点按记奶",systemImage:"drop.fill").widgetURL(QuickRoute.url(60))
        case .accessoryCircular:
            if #available(iOS 17.0,*),!entry.needsConfirmation{
                Button(intent:LogMilkIntent(amount:60)){VStack(spacing:0){Image(systemName:"drop.fill");Text("记60").font(.caption.bold())}}.buttonStyle(.plain).accessibilityLabel("记录60毫升")
            }else{Link(destination:QuickRoute.url(60)){VStack(spacing:0){Image(systemName:"drop.fill");Text("记奶").font(.caption.bold())}}}
        default:
            VStack(alignment:.leading,spacing:1){
                HStack{Image(systemName:"drop.fill");Text("小口记").font(.caption.bold());Spacer();if let n=entry.today{Text("\(n) ml").font(.caption2).privacySensitive()}}
                HStack(spacing:5){ForEach([60,90],id:\.self){ml in
                    if #available(iOS 17.0,*),!entry.needsConfirmation{
                        Button(intent:LogMilkIntent(amount:ml)){Text("记\(ml)").font(.caption.bold()).frame(maxWidth:.infinity,minHeight:25)}.buttonStyle(.plain)
                    }else{Link(destination:QuickRoute.url(ml)){Text("记\(ml)").font(.caption.bold()).frame(maxWidth:.infinity,minHeight:25)}}
                }}
            }.widgetURL(QuickRoute.url(60))
        }
    }
}
@available(iOS 16.0,*)
struct LockMilkWidget:Widget {
    var body:some WidgetConfiguration{
        StaticConfiguration(kind:"LittleSipsLock",provider:QuickProvider()){LockMilkView(entry:$0)}
            .configurationDisplayName("锁屏记奶").description("从锁屏快速记录；30分钟内有记录时先核对。")
            .supportedFamilies([.accessoryCircular,.accessoryRectangular,.accessoryInline])
    }
}
@main struct LittleSipsWidgets:WidgetBundle {
    var body:some Widget{QuickWidget();if #available(iOS 16.1,*){LockMilkWidget()}}
}
