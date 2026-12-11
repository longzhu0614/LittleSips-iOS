import Foundation

enum DiaryError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case let .invalid(reason) = self { return reason }; return nil }
}

struct Feed: Codable, Identifiable, Equatable {
    var id: String = UUID().uuidString.lowercased()
    var occurredAt = Date()
    var volumeMl: Int
    var source = "manual"
    var note = ""
    var createdAt: Date? = nil
    var updatedAt: Date? = nil
    func checked() throws -> Feed {
        guard !id.isEmpty, id.utf8.count <= 80, (1...1000).contains(volumeMl),
              ["manual","voice","device","simulator","widget"].contains(source), note.utf16.count <= 200,
              occurredAt.timeIntervalSince1970 >= 946684800, occurredAt <= Date().addingTimeInterval(60)
        else { throw DiaryError.invalid("记录的时间、奶量、备注或来源无效。") }
        return self
    }
}

struct PossibleDuplicate: LocalizedError {
    let candidate: Feed
    let existing: Feed
    var errorDescription:String? { "已有 "+Diary.label(existing.occurredAt,"M月d日 HH:mm")+" · \(existing.volumeMl) ml 的记录，与这次相隔不超过30分钟。是否重复记录？" }
}

enum Diary {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }
    static func label(_ date: Date, _ format: String) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.calendar = calendar
        f.timeZone = zone; f.dateFormat = format; return f.string(from: date)
    }
    static func rows(_ feeds: [Feed], _ day: Date) -> [Feed] {
        feeds.filter { calendar.isDate($0.occurredAt, inSameDayAs: day) }.sorted { $0.occurredAt > $1.occurredAt }
    }
    static func nearby(_ rows:[Feed], to candidate:Feed)->Feed? {
        rows.filter { $0.id != candidate.id && abs($0.occurredAt.timeIntervalSince(candidate.occurredAt)) <= 30*60 }
            .min { abs($0.occurredAt.timeIntervalSince(candidate.occurredAt)) < abs($1.occurredAt.timeIntervalSince(candidate.occurredAt)) }
    }
    static func encoder()->JSONEncoder {
        let e=JSONEncoder(),f=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        e.dateEncodingStrategy = .custom {date,enc in var c=enc.singleValueContainer();try c.encode(f.string(from:date))};return e
    }
    static func decoder()->JSONDecoder {
        let d=JSONDecoder(),f=ISO8601DateFormatter(),g=ISO8601DateFormatter();f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        d.dateDecodingStrategy = .custom {dec in let s=try dec.singleValueContainer().decode(String.self)
            guard let date=f.date(from:s) ?? g.date(from:s) else{throw DiaryError.invalid("记录时间格式无效。")};return date};return d
    }
    static func volume(_ s: String) -> Int? {
        let raw = s.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCompatibilityMapping
        guard raw.range(of: #"^[0-9]{1,4}$"#, options: .regularExpression) != nil,
              let n = Int(raw), (1...1000).contains(n) else { return nil }; return n
    }
    static func spoken(_ s: String) -> Int? {
        // Only accept one complete amount; never silently choose among several numbers.
        let p = #"^(?:宝宝)?(?:这次|这顿|本次)?(?:实际)?(?:喝了|喝奶|喝|吃了|吃)?\s*([0-9]{1,4}|[零〇一二两三四五六七八九十百千]+)\s*(?:毫升|ml)?[。！!，,]?$"#
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCompatibilityMapping.lowercased()
        guard let re = try? NSRegularExpression(pattern: p), let m = re.firstMatch(in:t,range:NSRange(t.startIndex...,in:t)), let r = Range(m.range(at:1),in:t) else {return nil}
        let text = String(t[r]).replacingOccurrences(of:"两",with:"二").replacingOccurrences(of:"〇",with:"零")
        if let n = volume(text) {return n}
        if text == "一千" {return 1000}
        let ds = Array("零一二三四五六七八九")
        if text.allSatisfy({ ds.contains($0) }) {return volume(text.compactMap {ds.firstIndex(of:$0).map(String.init)}.joined())}
        guard text.range(of:#"^(?:[一二三四五六七八九]百(?:零[一二三四五六七八九]|[一二三四五六七八九]十[一二三四五六七八九]?)?|[一二三四五六七八九]?十[一二三四五六七八九]?)$"#,options:.regularExpression) != nil else {return nil}
        var total=0, digit=0
        for ch in text { if ch == "百" {total += digit*100; digit=0} else if ch == "十" {total += max(1,digit)*10; digit=0} else {digit = ds.firstIndex(of:ch) ?? 0} }; return total+digit
    }
    struct Backup: Codable { var version = 1; var timezone = "Asia/Shanghai"; var records: [Feed] }
    static func encode(_ rows:[Feed]) throws -> Data {
        let e=JSONEncoder(); let fmt=ISO8601DateFormatter(); fmt.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        e.dateEncodingStrategy = .custom { date, enc in var c=enc.singleValueContainer(); try c.encode(fmt.string(from:date)) }
        e.outputFormatting=[.prettyPrinted,.sortedKeys]; return try e.encode(Backup(records:rows))
    }
    static func decode(_ data:Data) throws -> [Feed] {
        guard data.count <= 32*1024*1024 else { throw DiaryError.invalid("备份文件超过 32 MB。") }
        let d=JSONDecoder(), f=ISO8601DateFormatter(), g=ISO8601DateFormatter()
        f.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        d.dateDecodingStrategy = .custom { dec in let raw=try dec.singleValueContainer().decode(String.self)
            guard let date=f.date(from:raw) ?? g.date(from:raw) else { throw DiaryError.invalid("备份中的时间无效。") }; return date }
        let b=try d.decode(Backup.self,from:data)
        guard b.version == 1 else { throw DiaryError.invalid("暂不支持这个备份版本。") }
        var ids=Set<String>(); return try b.records.map { row in
            guard ids.insert(row.id.lowercased()).inserted else {throw DiaryError.invalid("备份中存在重复编号。")}; return try row.checked() }
    }
    static func csv(_ rows:[Feed]) -> String {
        func cell(_ s:String)->String {
            let dangerous = s.first.map{"=+-@\t\r\n".contains($0)} ?? false
            return "\"" + (dangerous ? "'" : "") + s.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }
        let data = rows.sorted{$0.occurredAt>$1.occurredAt}.map{[label($0.occurredAt,"yyyy-MM-dd HH:mm"),String($0.volumeMl),$0.note]}
        return "\u{FEFF}" + ([["喂奶时间（北京时间）","奶量（毫升）","备注"]]+data).map{$0.map(cell).joined(separator:",")}.joined(separator:"\r\n")
    }
}
