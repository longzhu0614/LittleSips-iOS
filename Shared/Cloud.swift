import Foundation
import Security

enum AccountReturn {
    static let url=URL(string:"littlesips://auth-callback")!
    static func path(_ action:String)->String {
        var c=URLComponents();c.path="/auth/v1/"+action;c.queryItems=[URLQueryItem(name:"redirect_to",value:url.absoluteString)];return c.string!
    }
    static func message(_ value:URL)->String? {
        guard value.scheme==url.scheme,value.host==url.host,value.user==nil,value.password==nil,value.port==nil,value.path.isEmpty || value.path=="/" else{return nil}
        let query=URLComponents(url:value,resolvingAgainstBaseURL:false)?.queryItems ?? []
        let fragment=URLComponents(string:"?"+(value.fragment ?? ""))?.queryItems ?? []
        if (query+fragment).contains(where:{$0.name=="error" || $0.name=="error_code"}) {return "验证链接可能已过期或未完成。请在家庭共享页面重新发送验证邮件。"}
        // A callback only opens the login page. Never trust or persist tokens
        // supplied by arbitrary custom-scheme links as an authenticated session.
        return "验证链接已返回小口记。请在家庭共享页面使用注册的邮箱和密码登录。"
    }
}

struct CloudConfiguration {
    let url:URL
    let publicKey:String
    static var current:CloudConfiguration? {
        guard let value=Bundle.main.object(forInfoDictionaryKey:"FamilyCloudURL") as? String,
              let url=URL(string:value),url.scheme=="https",url.host != nil,
              let key=Bundle.main.object(forInfoDictionaryKey:"FamilyCloudPublicKey") as? String,!key.isEmpty else{return nil}
        return CloudConfiguration(url:url,publicKey:key)
    }
}
struct CloudUser:Codable {let id:String;let email:String?}
struct CloudSession:Codable {
    let accessToken:String
    let refreshToken:String
    let expiresAt:Date
    let user:CloudUser
    enum CodingKeys:String,CodingKey{case accessToken="access_token",refreshToken="refresh_token",expiresAt="expires_at",expiresIn="expires_in",user}
    init(from decoder:Decoder)throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        accessToken=try c.decode(String.self,forKey:.accessToken);refreshToken=try c.decode(String.self,forKey:.refreshToken)
        user=try c.decode(CloudUser.self,forKey:.user)
        expiresAt=Date(timeIntervalSince1970:try c.decodeIfPresent(Double.self,forKey:.expiresAt) ?? Date().timeIntervalSince1970+(c.decodeIfPresent(Double.self,forKey:.expiresIn) ?? 3600))
    }
    func encode(to encoder:Encoder)throws {
        var c=encoder.container(keyedBy:CodingKeys.self);try c.encode(accessToken,forKey:.accessToken);try c.encode(refreshToken,forKey:.refreshToken)
        try c.encode(expiresAt.timeIntervalSince1970,forKey:.expiresAt);try c.encode(user,forKey:.user)
    }
}
enum SessionVault {
    private static var query:[String:Any] {
        var q:[String:Any]=[kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.longzhu.littlesips.family",kSecAttrAccount as String:"active-session"]
        if let group=Bundle.main.object(forInfoDictionaryKey:"LittleSipsKeychainGroup") as? String,!group.isEmpty{q[kSecAttrAccessGroup as String]=group};return q
    }
    static func read()throws->CloudSession? {
        var q=query;q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var value:CFTypeRef?;let status=SecItemCopyMatching(q as CFDictionary,&value)
        if status==errSecItemNotFound{return nil}
        guard status==errSecSuccess,let data=value as? Data else{throw DiaryError.invalid("暂时无法读取登录状态，请解锁手机后重试。")}
        return try JSONDecoder().decode(CloudSession.self,from:data)
    }
    static func save(_ session:CloudSession)throws {
        let data=try JSONEncoder().encode(session),q=query
        let values:[String:Any]=[kSecValueData as String:data,kSecAttrAccessible as String:kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status=SecItemUpdate(q as CFDictionary,values as CFDictionary)
        if status==errSecItemNotFound{var a=q;values.forEach{a[$0]=$1};guard SecItemAdd(a as CFDictionary,nil)==errSecSuccess else{throw DiaryError.invalid("登录状态保存失败，请重试。")}}
        else if status != errSecSuccess{throw DiaryError.invalid("登录状态保存失败，请重试。")}
    }
    static func clear()throws {let s=SecItemDelete(query as CFDictionary);guard s==errSecSuccess || s==errSecItemNotFound else{throw DiaryError.invalid("退出未完成，请解锁手机后重试。")}}
}
struct CloudRow:Codable {let feed:Feed;let revision:Int}
struct CloudReply:Decodable {
    let status:String
    let generation:Int?
    let records:[CloudRow]?
    let duplicate:Feed?
    var snapshot:JournalSnapshot {
        let rows=records ?? []
        return JournalSnapshot(records:rows.map(\.feed),revisions:Dictionary(uniqueKeysWithValues:rows.map{($0.feed.id,$0.revision)}),generation:generation,syncedAt:Date())
    }
}
struct CloudAPI {
    let config:CloudConfiguration
    var transport:URLSession = .shared
    func call(_ path:String,body:[String:Any]?=nil,token:String?=nil,method:String="POST")async throws->Data {
        guard let url=URL(string:path,relativeTo:config.url) else{throw DiaryError.invalid("同步服务地址无效。")}
        var request=URLRequest(url:url);request.httpMethod=method;request.timeoutInterval=18
        request.setValue(config.publicKey,forHTTPHeaderField:"apikey");request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        if let token=token{request.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")}
        if let body=body{request.httpBody=try JSONSerialization.data(withJSONObject:body)}
        let (data,res)=try await transport.data(for:request)
        guard let http=res as? HTTPURLResponse else{throw DiaryError.invalid("同步服务暂时无法连接。")}
        guard (200..<300).contains(http.statusCode) else{
            if http.statusCode==401 || http.statusCode==403{throw DiaryError.invalid("登录未通过或已过期，请核对邮箱、密码，或重新登录。")}
            if http.statusCode==429{throw DiaryError.invalid("操作频繁，请稍后再试。")}
            if http.statusCode==400 || http.statusCode==422{throw DiaryError.invalid("请求未通过，请核对账号信息、密码或记录内容；若刚注册，请先验证邮箱。")}
            throw DiaryError.invalid("同步服务暂时不可用，这次操作未保存到云端，请稍后重试。")
        }
        guard data.count<=32*1024*1024 else{throw DiaryError.invalid("云端记录超过本版容量。")};return data
    }
}
actor FamilyCloud {
    static let shared=FamilyCloud()
    private func api()throws->CloudAPI {guard let c=CloudConfiguration.current else{throw DiaryError.invalid("家庭共享服务尚未开通，当前可继续使用本机记录。")};return CloudAPI(config:c)}
    func signIn(email:String,password:String,register:Bool=false)async throws->Bool {
        let service=try api(),path=register ? AccountReturn.path("signup") : "/auth/v1/token?grant_type=password"
        let data=try await service.call(path,body:["email":email,"password":password])
        if register,(try JSONSerialization.jsonObject(with:data) as? [String:Any])?["access_token"] == nil {return false}
        let session=try JSONDecoder().decode(CloudSession.self,from:data)
        guard UUID(uuidString:session.user.id) != nil else{throw DiaryError.invalid("登录返回的账号无效。")}
        try SessionVault.save(session)
        do{try Journal.activate(FamilyIdentity(id:session.user.id,email:session.user.email ?? email))}
        catch{try? SessionVault.clear();throw error}
        return true
    }
    func resendSignup(email:String)async throws {
        _ = try await api().call(AccountReturn.path("resend"),body:["type":"signup","email":email])
    }
    private func session()async throws->CloudSession {
        guard let identity=try Journal.identity(),let saved=try SessionVault.read(),saved.user.id.lowercased()==identity.id.lowercased() else{throw DiaryError.invalid("请先登录家庭共享账号。")}
        if saved.expiresAt>Date().addingTimeInterval(60){return saved}
        let data=try await api().call("/auth/v1/token?grant_type=refresh_token",body:["refresh_token":saved.refreshToken])
        let fresh=try JSONDecoder().decode(CloudSession.self,from:data)
        guard try Journal.identity()?.id==identity.id else{throw DiaryError.invalid("账号已切换，请重试。")}
        try SessionVault.save(fresh);return fresh
    }
    private func rpc(_ name:String,_ body:[String:Any])async throws->CloudReply {
        let s=try await session(),journal=try Journal.shared()
        let data=try await api().call("/rest/v1/rpc/"+name,body:body,token:s.accessToken)
        guard try Journal.identity()?.id==s.user.id else{throw DiaryError.invalid("账号已切换，请重试。")}
        let reply=try Diary.decoder().decode(CloudReply.self,from:data)
        if reply.status=="ok"{
            guard let generation=reply.generation,generation>=0,let rows=reply.records else{throw DiaryError.invalid("云端记录返回不完整，请稍后重试。")}
            var ids=Set<String>()
            for row in rows{guard row.revision>0,ids.insert(row.feed.id).inserted else{throw DiaryError.invalid("云端记录格式无效，请重试。")}}
            _ = try journal.accept(reply.snapshot)
        }
        return reply
    }
    func refresh()async throws {let r=try await rpc("diary_snapshot",[:]);guard r.status=="ok" else{throw DiaryError.invalid("暂时无法刷新记录。")}}
    func save(_ row:Feed,isNew:Bool,revision:Int,allowDuplicate:Bool=false)async throws {
        let data=try Diary.encoder().encode(try row.checked()),record=try JSONSerialization.jsonObject(with:data)
        let r=try await rpc("diary_save",["p_record":record,"p_is_new":isNew,"p_revision":revision,"p_allow_duplicate":allowDuplicate])
        if r.status=="duplicate",let previous=r.duplicate{throw PossibleDuplicate(candidate:row,existing:previous)}
        if r.status=="conflict"{try await refresh();throw DiaryError.invalid("这条记录已被家人修改或删除。请返回记录页，查看最新内容后再编辑。")}
        guard r.status=="ok" else{throw DiaryError.invalid("记录未保存，请重试。")}
    }
    func remove(_ row:Feed,revision:Int)async throws {
        let r=try await rpc("diary_delete",["p_id":row.id,"p_revision":revision])
        if r.status=="conflict"{try await refresh();throw DiaryError.invalid("这条记录已发生变化，请刷新后再操作。")}
        guard r.status=="ok" else{throw DiaryError.invalid("删除未保存，请重试。")}
    }
    func signOut()async throws {
        // Never let an unavailable network prevent a local sign-out.
        if let s=try? SessionVault.read(){_ = try? await api().call("/auth/v1/logout?scope=local",token:s.accessToken)}
        try SessionVault.clear();try Journal.activate(nil)
    }
    func deleteAccount(password:String)async throws {
        guard let identity=try Journal.identity() else{return}
        _ = try await signIn(email:identity.email,password:password)
        let s=try await session()
        _ = try await api().call("/functions/v1/delete-family",body:[:],token:s.accessToken)
        let journal=try Journal.shared();try journal.accept(JournalSnapshot(records:[],generation:Int.max))
        try SessionVault.clear();try Journal.activate(nil)
    }
}
