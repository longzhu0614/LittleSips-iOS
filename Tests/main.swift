import Foundation
import Dispatch

private func require(_ value:@autoclosure ()throws->Bool,_ name:String)throws{
    guard try value() else{throw NSError(domain:name,code:1)}
}
private func fails(_ block:()throws->Void)->Bool{do{try block();return false}catch{return true}}
let folder=FileManager.default.temporaryDirectory.appendingPathComponent("sips-test-"+UUID().uuidString,isDirectory:true)
defer{try? FileManager.default.removeItem(at:folder)}
let journal=Journal(folder:folder)
let base=Date(timeIntervalSince1970:1700000000)
for (word,n) in [("六十毫升",60),("宝宝喝了９０毫升",90),("一百二十",120),("一百零六",106),("两百毫升",200)] {
    try require(Diary.spoken(word)==n,"中文奶量 "+word)
}
for word in ["60 还是 90 毫升","两勺","60.5 ml","半瓶","-90","1001毫升","一百二","2盎司","六十到九十毫升"]{
    try require(Diary.spoken(word)==nil,"含糊或非毫升表达 "+word)
}
try require(QuickRoute.amount(QuickRoute.url(90))==90,"快捷入口解析")
try require(QuickRoute.amount(URL(string:"littlesips://record?ml=-20")!)==nil,"拒绝未知快捷入口")
let web=Data(#"{"version":1,"timezone":"Asia/Shanghai","records":[{"id":"from-web","occurredAt":"2024-01-01T15:59:59.000Z","volumeMl":60,"source":"voice","note":"喂后拍嗝","createdAt":"2024-01-01T16:00:00Z","updatedAt":"2024-01-01T16:01:00Z"}]}"#.utf8)
let rows=try Diary.decode(web),first=rows[0],next=first.occurredAt.addingTimeInterval(1)
try require(Diary.rows(rows,next).isEmpty && Diary.label(next,"yyyy-MM-dd")=="2024-01-02","北京时间跨日")
try require(try Diary.decode(Diary.encode(rows))==rows && first.updatedAt != nil,"旧版 JSON 完整迁移")
try require(try journal.quickAdd(60,at:base),"小组件首次记录")
try require(fails{try journal.quickAdd(60,at:base.addingTimeInterval(0.5))},"再次点击需确认")
try require(fails{try journal.quickAdd(90,at:base.addingTimeInterval(0.7))},"不同奶量也提醒")
try require(try journal.quickAdd(90,at:base.addingTimeInterval(0.7),allowDuplicate:true),"明确确认后保存")
let near=Feed(id:"neighbor",occurredAt:base,volumeMl:30)
try require(Diary.nearby([near],to:Feed(occurredAt:base.addingTimeInterval(1800),volumeMl:120)) != nil,"30分钟整需确认")
try require(Diary.nearby([near],to:Feed(occurredAt:base.addingTimeInterval(1801),volumeMl:120)) == nil,"超30分钟不提示")
try require(Diary.nearby([near],to:near)==nil,"编辑自身不判重复")
let syncFolder=folder.appendingPathComponent("cloud"),cache=Journal(folder:syncFolder)
_ = try cache.accept(JournalSnapshot(records:[near],revisions:[near.id:2],generation:5))
_ = try cache.accept(JournalSnapshot(records:[],generation:4))
try require(try cache.read()==[near],"乱序响应不能覆盖较新缓存")
DispatchQueue.concurrentPerform(iterations:36){i in
    let a=Journal(folder:folder)
    do{_ = try a.change{r in r.append(Feed(id:"parallel-\(i)",occurredAt:base,volumeMl:30))}}
    catch{fatalError("并发写入失败：\(error)")}
}
try require(try journal.read().count==38,"并发写入不覆盖")
try require(fails{try journal.quickAdd(42,at:base)},"拒绝未配置的奶量")
let malformed=Data("invalid-json".utf8);let file=folder.appendingPathComponent("records.json")
try malformed.write(to:file)
try require(fails{try journal.quickAdd(60,at:base)},"损坏文件不会被覆盖")
try require(try Data(contentsOf:file)==malformed,"保留原始文件")
var bad=first;bad.volumeMl=0
try require(fails{_=try Diary.decode(Diary.encode([bad]))},"导入校验")
try require(fails{_=try Diary.decode(Diary.encode([first,first]))},"导入拒绝重复编号")
var cell=first;cell.note="=SUM(1,2)"
try require(Diary.csv([cell]).contains("\"'=SUM(1,2)\""),"表格字符串转义")
print("PASS: 30分钟边界、不同奶量确认、确认后保存、编辑排除、乱序缓存、 语音解析、旧版迁移、北京时间、快捷入口、重复点击、并发写入、损坏保护、导入校验和 CSV")
