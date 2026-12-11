import Foundation
import Darwin

enum QuickRoute {
    static let voiceURL = URL(string:"littlesips://voice")!
    static var group:String? {Bundle.main.object(forInfoDictionaryKey:"LittleSipsAppGroup") as? String}
    static let presets = [60,90,120]
    static func url(_ ml:Int)->URL { URL(string:"littlesips://record?ml=\(ml)")! }
    static func amount(_ url:URL)->Int? {
        guard url.scheme=="littlesips",url.host=="record",
              let items=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems,items.count==1,items[0].name=="ml",
              let raw=items[0].value, let ml=Int(raw),presets.contains(ml) else{return nil}
        return ml
    }
}
struct FamilyIdentity:Codable,Equatable { let id:String; let email:String }
struct JournalSnapshot:Codable {
    var version=1
    var timezone="Asia/Shanghai"
    var records:[Feed]
    var revisions:[String:Int]?
    var generation:Int?
    var syncedAt:Date?
}
struct Journal {
    let folder:URL
    static func root()throws->URL {
        guard let name=QuickRoute.group,!name.isEmpty,let root=FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:name) else{
            throw DiaryError.invalid("无法读取记录，请稍后重试。")
        }
        return root.appendingPathComponent("Library/Application Support/LittleSips",isDirectory:true)
    }
    static func identity()throws->FamilyIdentity? {
        let file=try root().appendingPathComponent("active-account.json")
        do{
            let value=try JSONDecoder().decode(FamilyIdentity.self,from:Data(contentsOf:file))
            guard UUID(uuidString:value.id) != nil else{throw DiaryError.invalid("账号资料无效，请重新登录。")};return value
        }catch let e as NSError where e.domain==NSCocoaErrorDomain && e.code==NSFileReadNoSuchFileError{return nil}
    }
    static func activate(_ value:FamilyIdentity?)throws {
        let root=try root();try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        let file=root.appendingPathComponent("active-account.json")
        if let value=value {try JSONEncoder().encode(value).write(to:file,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])}
        else if FileManager.default.fileExists(atPath:file.path){try FileManager.default.removeItem(at:file)}
    }
    static func guest()throws->Journal {Journal(folder:try root())}
    static func shared()throws->Journal {
        let root=try root()
        if let identity=try identity(){return Journal(folder:root.appendingPathComponent("account-"+identity.id.lowercased(),isDirectory:true))}
        return Journal(folder:root)
    }
    private var file:URL {folder.appendingPathComponent("records.json")}
    private func locked<T>(_ block:()throws->T)throws->T {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        let fd=open(folder.appendingPathComponent("records.lock").path,O_CREAT|O_RDWR,0o600)
        guard fd>=0 else{throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))};defer{close(fd)}
        while flock(fd,LOCK_EX) != 0 {if errno != EINTR {throw NSError(domain:NSPOSIXErrorDomain,code:Int(errno))}}
        defer{flock(fd,LOCK_UN)};return try block()
    }
    private func readUnlocked()throws->JournalSnapshot {
        do{
            let data=try Data(contentsOf:file);_ = try Diary.decode(data)
            return try Diary.decoder().decode(JournalSnapshot.self,from:data)
        }catch let e as NSError where e.domain==NSCocoaErrorDomain && e.code==NSFileReadNoSuchFileError{return JournalSnapshot(records:[])}
    }
    private func write(_ value:JournalSnapshot)throws {
        let data=try Diary.encoder().encode(value)
        guard data.count<=32*1024*1024 else{throw DiaryError.invalid("记录已达容量上限，请先导出备份。")}
        try data.write(to:file,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
    }
    func snapshot()throws->JournalSnapshot {try locked{try readUnlocked()}}
    func read()throws->[Feed]{try snapshot().records}
    @discardableResult func accept(_ incoming:JournalSnapshot)throws->JournalSnapshot {
        try locked{
            let old=try readUnlocked()
            guard (incoming.generation ?? 0)>=(old.generation ?? 0) else{return old}
            for row in incoming.records{_ = try row.checked()}
            try write(incoming);return incoming
        }
    }
    @discardableResult func change<T>(_ body:(inout [Feed])throws->T)throws->([Feed],T){
        try locked{var state=try readUnlocked();let old=state.records;let value=try body(&state.records)
            if old != state.records{try write(state)};return(state.records,value)}
    }
    @discardableResult func quickAdd(_ ml:Int,at now:Date=Date(),allowDuplicate:Bool=false)throws->Bool {
        guard QuickRoute.presets.contains(ml) else{throw DiaryError.invalid("无效的快捷奶量。")}
        let row=try Feed(occurredAt:now,volumeMl:ml,source:"widget",createdAt:now,updatedAt:now).checked()
        return try change{rows in
            if !allowDuplicate,let existing=Diary.nearby(rows,to:row){throw PossibleDuplicate(candidate:row,existing:existing)}
            rows.append(row);return true
        }.1
    }
}
