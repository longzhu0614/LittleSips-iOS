import SwiftUI
import WidgetKit

@MainActor final class Store:ObservableObject {
    @Published private(set) var feeds:[Feed]=[]
    @Published private(set) var failure:String?
    @Published private(set) var removed:Feed?
    @Published private(set) var account:FamilyIdentity?
    @Published private(set) var syncedAt:Date?
    @Published private(set) var busy=false
    @Published private(set) var syncError:String?
    private var revisions:[String:Int]=[:]
    init(){reload()}
    func revision(_ row:Feed)->Int {revisions[row.id] ?? 0}
    func reload(){
        do{
            let next=try Journal.identity();if next != account{feeds=[];removed=nil;revisions=[:]}
            account=next;let state=try Journal.shared().snapshot();feeds=state.records;revisions=state.revisions ?? [:];syncedAt=state.syncedAt;failure=nil
        }catch{failure="暂时无法读取记录，请解锁后重试。"}
    }
    func refresh()async {
        reload();guard account != nil,!busy else{return};busy=true;defer{busy=false}
        do{try await FamilyCloud.shared.refresh();reload();syncError=nil;refreshWidgets()}
        catch{syncError=error.localizedDescription}
    }
    private func refreshWidgets(){WidgetCenter.shared.reloadAllTimelines()}
    func save(_ row:Feed,isNew:Bool=true,expectedRevision:Int=0,allowDuplicate:Bool=false)async throws {
        guard !busy else{throw DiaryError.invalid("正在同步，请稍等片刻后再保存。")};busy=true;defer{busy=false}
        var r=try row.checked();let now=Date();r.createdAt=r.createdAt ?? now;r.updatedAt=now
        if account != nil {
            try await FamilyCloud.shared.save(r,isNew:isNew,revision:expectedRevision,allowDuplicate:allowDuplicate)
        }else{
            try Journal.shared().change{rows in
                if isNew,!allowDuplicate,let near=Diary.nearby(rows,to:r){throw PossibleDuplicate(candidate:r,existing:near)}
                rows.removeAll{$0.id==r.id};rows.append(r)
            }
        }
        reload();syncError=nil;refreshWidgets()
    }
    func delete(_ row:Feed)async throws {
        guard !busy else{throw DiaryError.invalid("正在同步，请稍后重试。")};busy=true;defer{busy=false}
        if account != nil{try await FamilyCloud.shared.remove(row,revision:revision(row))}
        else{try Journal.shared().change{$0.removeAll{$0.id==row.id}}}
        removed=row;reload();refreshWidgets()
    }
    func undo()async throws {
        if var r=removed {
            // A new id restores a deliberately deleted row without reviving stale edits.
            if account != nil{r.id=UUID().uuidString.lowercased()}
            try await save(r,allowDuplicate:true);removed=nil
        }
    }
    func merge(_ incoming:[Feed])async throws->Int {
        var known=Set(feeds.map{$0.id.lowercased()}),count=0
        for row in incoming where known.insert(row.id.lowercased()).inserted {
            do{try await save(row,allowDuplicate:true);count+=1}
            catch{throw DiaryError.invalid("已导入 \(count) 条，其余记录尚未导入。"+error.localizedDescription)}
        };return count
    }
    func signIn(email:String,password:String,register:Bool)async throws->Bool {
        guard !busy else{throw DiaryError.invalid("正在处理，请稍后重试。")};busy=true;defer{busy=false}
        let ok=try await FamilyCloud.shared.signIn(email:email,password:password,register:register)
        if ok{reload();refreshWidgets()};return ok
    }
    func signOut()async throws{guard !busy else{throw DiaryError.invalid("请等待当前操作完成。")};try await FamilyCloud.shared.signOut();syncError=nil;reload();refreshWidgets()}
    func deleteAccount(password:String)async throws{try await FamilyCloud.shared.deleteAccount(password:password);reload();refreshWidgets()}
}
