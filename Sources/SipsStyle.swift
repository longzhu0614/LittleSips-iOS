import SwiftUI
import UIKit

// The palette and illustration come from the original Little Sips design.
enum SipsStyle {
    static func ui(_ light:UInt32,_ dark:UInt32)->UIColor {
        func color(_ n:UInt32)->UIColor {UIColor(red:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)}
        return UIColor{ $0.userInterfaceStyle == .dark ? color(dark):color(light) }
    }
    static let background=Color(uiColor:ui(0xF7F8FC,0x17161E))
    static let card=Color(uiColor:ui(0xFFFFFF,0x23212D))
    static let ink=Color(uiColor:ui(0x303248,0xF1EDF8))
    static let muted=Color(uiColor:ui(0x82748F,0xB8ACC8))
    static let purple=Color(uiColor:ui(0x7865D4,0xB7A2FF))
    static let button=Color(uiColor:ui(0x7865D4,0x7961C9))
    static let lavender=Color(uiColor:ui(0xEEE9FB,0x343047))
    static let lavenderEnd=Color(uiColor:ui(0xF3EFFD,0x2D293E))
    static let heroInk=Color(uiColor:ui(0x6D59AA,0xD4C2FF))
    static let border=Color(uiColor:ui(0xEEEEF5,0x383443))
    static let mint=Color(uiColor:ui(0xEDF5F0,0x23392F))
    static let mintInk=Color(uiColor:ui(0x668474,0xB1D7C2))
    static let peach=Color(uiColor:ui(0xFCF0E9,0x413129))

    static func configureNavigation() {
        let tabs=UITabBarAppearance();tabs.configureWithOpaqueBackground();tabs.backgroundColor=ui(0xFFFFFF,0x23212D)
        tabs.shadowColor=ui(0xEEEEF5,0x383443)
        UITabBar.appearance().standardAppearance=tabs;UITabBar.appearance().scrollEdgeAppearance=tabs
        let nav=UINavigationBarAppearance();nav.configureWithOpaqueBackground();nav.backgroundColor=ui(0xFFFFFF,0x23212D)
        nav.titleTextAttributes=[.foregroundColor:ui(0x303248,0xF1EDF8)]
        UINavigationBar.appearance().standardAppearance=nav;UINavigationBar.appearance().scrollEdgeAppearance=nav
        UITableView.appearance().backgroundColor=ui(0xF7F8FC,0x17161E)
    }
}

struct SipsCard:ViewModifier {
    func body(content:Content)->some View {
        content.background(SipsStyle.card)
            .clipShape(RoundedRectangle(cornerRadius:18,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:18,style:.continuous).stroke(SipsStyle.border,lineWidth:1))
    }
}
extension View {func sipsCard()->some View{modifier(SipsCard())}}

struct SipsButtonStyle:ButtonStyle {
    var primary=true
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(.subheadline,design:.rounded).weight(.semibold))
            .frame(maxWidth:.infinity,minHeight:48)
            .foregroundColor(primary ? .white:SipsStyle.purple)
            .background(primary ? SipsStyle.button:SipsStyle.card)
            .clipShape(RoundedRectangle(cornerRadius:12,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:12,style:.continuous).stroke(primary ? Color.clear:SipsStyle.border,lineWidth:1))
            .opacity(configuration.isPressed ? 0.75:1)
    }
}

struct BottleIcon:Shape {
    func path(in r:CGRect)->Path {
        let t=CGAffineTransform(scaleX:r.width/24,y:r.height/24)
        var p=Path()
        p.move(to:CGPoint(x:10,y:2));p.addLine(to:CGPoint(x:14,y:2));p.addLine(to:CGPoint(x:14,y:5))
        p.move(to:CGPoint(x:10,y:2));p.addLine(to:CGPoint(x:10,y:5))
        p.addRoundedRect(in:CGRect(x:7,y:5,width:10,height:3),cornerSize:CGSize(width:1,height:1))
        p.move(to:CGPoint(x:8,y:8));p.addLine(to:CGPoint(x:8,y:10));p.addLine(to:CGPoint(x:6,y:13));p.addLine(to:CGPoint(x:6,y:20))
        p.addQuadCurve(to:CGPoint(x:8,y:22),control:CGPoint(x:6,y:22));p.addLine(to:CGPoint(x:16,y:22))
        p.addQuadCurve(to:CGPoint(x:18,y:20),control:CGPoint(x:18,y:22));p.addLine(to:CGPoint(x:18,y:13));p.addLine(to:CGPoint(x:16,y:10));p.addLine(to:CGPoint(x:16,y:8))
        p.move(to:CGPoint(x:7,y:15));p.addLine(to:CGPoint(x:17,y:15))
        p.move(to:CGPoint(x:14,y:18));p.addLine(to:CGPoint(x:17,y:18))
        return p.applying(t)
    }
}

struct BottleArt:View {
    var body:some View {Canvas{ctx,size in
        ctx.scaleBy(x:size.width/220,y:size.height/230)
        ctx.fill(Path(ellipseIn:CGRect(x:22,y:29,width:176,height:176)),with:.color(SipsStyle.lavender))
        ctx.stroke(Path(ellipseIn:CGRect(x:43,y:50,width:134,height:134)),with:.color(.white.opacity(0.7)),style:StrokeStyle(lineWidth:1.5,dash:[4,7]))
        var bottle=ctx;bottle.translateBy(x:110,y:115);bottle.rotate(by:.degrees(15));bottle.translateBy(x:-110,y:-115)
        let outline=Color(red:0.53,green:0.42,blue:0.66)
        var nipple=Path();nipple.move(to:CGPoint(x:101,y:53));nipple.addLine(to:CGPoint(x:101,y:37));nipple.addCurve(to:CGPoint(x:121,y:37),control1:CGPoint(x:101,y:23),control2:CGPoint(x:121,y:23));nipple.addLine(to:CGPoint(x:121,y:53));nipple.closeSubpath()
        bottle.fill(nipple,with:.color(Color(red:0.89,green:0.73,blue:0.62)));bottle.stroke(nipple,with:.color(outline),lineWidth:2.5)
        var body=Path();body.move(to:CGPoint(x:89,y:69));body.addLine(to:CGPoint(x:133,y:69));body.addLine(to:CGPoint(x:133,y:82));body.addLine(to:CGPoint(x:146,y:101));body.addLine(to:CGPoint(x:146,y:173));body.addQuadCurve(to:CGPoint(x:127,y:192),control:CGPoint(x:146,y:192));body.addLine(to:CGPoint(x:95,y:192));body.addQuadCurve(to:CGPoint(x:76,y:173),control:CGPoint(x:76,y:192));body.addLine(to:CGPoint(x:76,y:101));body.addLine(to:CGPoint(x:89,y:82));body.closeSubpath()
        bottle.fill(body,with:.color(.white))
        var milk=Path();milk.move(to:CGPoint(x:78,y:125));milk.addCurve(to:CGPoint(x:144,y:124),control1:CGPoint(x:102,y:113),control2:CGPoint(x:121,y:135));milk.addLine(to:CGPoint(x:144,y:173));milk.addQuadCurve(to:CGPoint(x:127,y:190),control:CGPoint(x:144,y:190));milk.addLine(to:CGPoint(x:95,y:190));milk.addQuadCurve(to:CGPoint(x:78,y:173),control:CGPoint(x:78,y:190));milk.closeSubpath()
        bottle.fill(milk,with:.color(Color(red:0.92,green:0.83,blue:0.73)));bottle.stroke(body,with:.color(outline),lineWidth:2.5)
        let cap=Path(roundedRect:CGRect(x:86,y:48,width:50,height:22),cornerRadius:7);bottle.fill(cap,with:.color(.white));bottle.stroke(cap,with:.color(outline),lineWidth:2.5)
        var marks=Path();for (y,x) in [(113,126),(128,131),(144,126),(159,131)]{marks.move(to:CGPoint(x:x,y:y));marks.addLine(to:CGPoint(x:141,y:y))}
        bottle.stroke(marks,with:.color(Color(red:0.70,green:0.60,blue:0.60)),style:StrokeStyle(lineWidth:2.5,lineCap:.round))
        var heart=Path();heart.move(to:CGPoint(x:103,y:147));heart.addCurve(to:CGPoint(x:95,y:159),control1:CGPoint(x:94,y:135),control2:CGPoint(x:83,y:148));heart.addLine(to:CGPoint(x:103,y:166));heart.addLine(to:CGPoint(x:111,y:159));heart.addCurve(to:CGPoint(x:103,y:147),control1:CGPoint(x:123,y:148),control2:CGPoint(x:112,y:135));bottle.fill(heart,with:.color(Color(red:0.71,green:0.60,blue:0.85)))
        for (x,y) in [(41.0,65.0),(177.0,171.0)] {var star=Path();star.move(to:CGPoint(x:x,y:y-11));star.addLine(to:CGPoint(x:x+3,y:y-3));star.addLine(to:CGPoint(x:x+11,y:y));star.addLine(to:CGPoint(x:x+3,y:y+3));star.addLine(to:CGPoint(x:x,y:y+11));star.addLine(to:CGPoint(x:x-3,y:y+3));star.addLine(to:CGPoint(x:x-11,y:y));star.addLine(to:CGPoint(x:x-3,y:y-3));star.closeSubpath();ctx.fill(star,with:.color(Color(red:0.73,green:0.64,blue:0.91)))}
        ctx.fill(Path(ellipseIn:CGRect(x:175,y:61,width:10,height:10)),with:.color(.white));ctx.fill(Path(ellipseIn:CGRect(x:36,y:167,width:8,height:8)),with:.color(SipsStyle.purple.opacity(0.3)))
    }.aspectRatio(220.0/230.0,contentMode:.fit).accessibilityHidden(true)}
}

struct SipsMetric:View {
    let title:String;let value:String;var unit=""
    var body:some View {VStack(alignment:.leading,spacing:9){
        Text(title).font(.caption).foregroundColor(SipsStyle.muted)
        HStack(alignment:.firstTextBaseline,spacing:3){Text(value).font(.system(.title2,design:.rounded).weight(.semibold)).minimumScaleFactor(0.6);if !unit.isEmpty{Text(unit).font(.caption).foregroundColor(SipsStyle.muted)}}.lineLimit(1).foregroundColor(SipsStyle.ink)
    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,13).padding(.vertical,17).sipsCard()}
}

struct FeedCardRow:View {
    let feed:Feed;var latest=false;let edit:()->Void;let remove:()->Void
    private var source:String {switch feed.source{case "voice":return "语音记录";case "widget":return "小组件记录";case "device":return "设备记录";case "simulator":return "模拟记录";default:return "手动记录"}}
    var body:some View {HStack(spacing:3){
        Button(action:edit){HStack(spacing:12){
            BottleIcon().stroke(SipsStyle.purple,style:StrokeStyle(lineWidth:1.5,lineCap:.round,lineJoin:.round)).frame(width:21,height:24).padding(9).background(feed.source == "manual" ? SipsStyle.mint:SipsStyle.lavenderEnd).cornerRadius(12)
            VStack(alignment:.leading,spacing:5){HStack(spacing:8){Text(Diary.label(feed.occurredAt,"HH:mm")).font(.system(.body,design:.rounded).weight(.semibold)).foregroundColor(SipsStyle.ink);if latest{Text("最近一次").font(.caption2).foregroundColor(SipsStyle.purple)}};Text(feed.note.isEmpty ? source:source+" · "+feed.note).font(.caption).foregroundColor(SipsStyle.muted).lineLimit(2)}
            Spacer(minLength:4)
            HStack(alignment:.firstTextBaseline,spacing:4){Text("\(feed.volumeMl)").font(.system(.title2,design:.rounded).weight(.medium));Text("ml").font(.caption)}.foregroundColor(SipsStyle.heroInk).lineLimit(1)
        }.padding(.vertical,17).contentShape(Rectangle())}.buttonStyle(.plain)
        Menu{Button("编辑记录",action:edit);Button("删除记录",role:.destructive,action:remove)}label:{Image(systemName:"ellipsis").foregroundColor(SipsStyle.muted).frame(width:44,height:44)}.accessibilityLabel("\(Diary.label(feed.occurredAt,"HH:mm"))记录的更多操作")
    }.accessibilityElement(children:.contain)}
}

struct SipsDay {
    let rows:[Feed]
    var count:Int{rows.count}
    var total:Int{rows.reduce(0){$0+$1.volumeMl}}
    var average:String{count>0 ? String(Int((Double(total)/Double(count)).rounded())):"—"}
    var interval:String {
        guard count>1,let first=rows.map(\.occurredAt).min(),let last=rows.map(\.occurredAt).max() else{return "—"}
        return Self.elapsed(last.timeIntervalSince(first)/Double(count-1))
    }
    static func elapsed(_ seconds:TimeInterval)->String {
        let minutes=max(0,Int(seconds/60))
        if minutes<1{return "不足1分"}
        if minutes<60{return "\(minutes)分钟"}
        if minutes<24*60{return "\(minutes/60)小时"+(minutes%60>0 ? "\(minutes%60)分":"")}
        return "\(minutes/1440)天"+(minutes%1440/60>0 ? "\(minutes%1440/60)小时":"")
    }
}
