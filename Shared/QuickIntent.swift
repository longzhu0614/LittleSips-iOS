import AppIntents
import WidgetKit

@available(iOS 17.0,*)
struct LogMilkIntent:AppIntent {
    static var title:LocalizedStringResource="快捷记奶"
    static var description=IntentDescription("按所选奶量和当前时间记录；30分钟内已有记录时需确认。")
    static var openAppWhenRun:Bool{false}
    static var authenticationPolicy:IntentAuthenticationPolicy{.requiresAuthentication}
    @Parameter(title:"奶量（毫升）") var amount:Int
    init(){}
    init(amount:Int){self.amount=amount}
    func perform()async throws->some IntentResult {
        guard QuickRoute.presets.contains(amount) else{throw DiaryError.invalid("无效奶量。")}
        defer{WidgetCenter.shared.reloadAllTimelines()}
        do{
            if try Journal.identity() != nil {
                try await FamilyCloud.shared.refresh()
                let row=Feed(volumeMl:amount,source:"widget")
                if let previous=try Diary.nearby(Journal.shared().read(),to:row){throw PossibleDuplicate(candidate:row,existing:previous)}
                try await FamilyCloud.shared.save(row,isNew:true,revision:0)
            }else{try Journal.shared().quickAdd(amount)}
        }catch is PossibleDuplicate{
            // Never silently write through a duplicate warning. Refreshing makes
            // the widget's same action a link to the native confirmation form.
            throw DiaryError.invalid("30分钟内已有记录，可能重复。请再次点选奶量，打开小口记核对后确认。")
        }
        return .result()
    }
}
