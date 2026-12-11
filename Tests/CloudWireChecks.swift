import Foundation

final class CloudMock:URLProtocol {
    static var respond:((URLRequest)throws->(Int,Data))?
    override class func canInit(with request:URLRequest)->Bool{true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest{request}
    override func startLoading(){do{let(status,data)=try Self.respond!(request);let response=HTTPURLResponse(url:request.url!,statusCode:status,httpVersion:"HTTP/1.1",headerFields:["Content-Type":"application/json"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed);client?.urlProtocol(self,didLoad:data);client?.urlProtocolDidFinishLoading(self)
    }catch{client?.urlProtocol(self,didFailWithError:error)}}
    override func stopLoading(){}
}
@main struct CloudWireChecks {
    static func main()async throws {
        func check(_ ok:Bool,_ message:String)throws{if !ok{throw DiaryError.invalid(message)}}
        let callbackURL=URLComponents(string:AccountReturn.path("signup"))?.queryItems?.first(where:{$0.name=="redirect_to"})?.value
        try check(callbackURL=="littlesips://auth-callback","注册显式指定 App 回跳")
        try check(AccountReturn.message(URL(string:"littlesips://auth-callback#access_token=fake&refresh_token=fake")!) != nil,"回跳打开登录说明")
        try check(AccountReturn.message(URL(string:"https://example.invalid/auth-callback")!)==nil,"忽略其他来源回跳")
        try check(AccountReturn.message(URL(string:"littlesips://auth-callback#error=access_denied")!)?.contains("过期")==true,"过期链接明确提示")
        let cfg=URLSessionConfiguration.ephemeral;cfg.protocolClasses=[CloudMock.self]
        let api=CloudAPI(config:CloudConfiguration(url:URL(string:"https://example.invalid")!,publicKey:"test-public"),transport:URLSession(configuration:cfg))
        CloudMock.respond={request in
            try check(request.url?.path=="/rest/v1/rpc/diary_save","RPC path")
            try check(request.value(forHTTPHeaderField:"Authorization")=="Bearer test-session","带登录身份")
            try check(request.value(forHTTPHeaderField:"apikey")=="test-public","公开项目键")
            return (200,Data(#"{"status":"ok","generation":8,"records":[{"revision":2,"feed":{"id":"wire-record","occurredAt":"2024-01-01T00:00:00+00:00","volumeMl":90,"source":"manual","note":"","createdAt":"2024-01-01T00:00:00Z","updatedAt":"2024-01-01T00:00:00.100Z"}}]}"#.utf8))
        }
        let wire=try await api.call("/rest/v1/rpc/diary_save",body:["p_is_new":true],token:"test-session")
        let reply=try Diary.decoder().decode(CloudReply.self,from:wire)
        try check(reply.snapshot.records.count==1 && reply.snapshot.revisions?["wire-record"]==2,"云端快照格式")
        let account=#"{"access_token":"test-access","refresh_token":"test-refresh","expires_in":3600,"user":{"id":"db5b133b-4f94-4db1-85e9-595c1e67f007","email":"test@example.invalid"}}"#
        let session=try JSONDecoder().decode(CloudSession.self,from:Data(account.utf8))
        try check(session.expiresAt.timeIntervalSinceNow>3500,"登录过期时间")
        let again=try JSONDecoder().decode(CloudSession.self,from:JSONEncoder().encode(session))
        try check(again.refreshToken==session.refreshToken,"钥匙串会话编码兼容")
        for code in [400,401,429,503] {
            CloudMock.respond={_ in(code,Data("{}".utf8))}
            do{_ = try await api.call("/test");throw NSError(domain:"不应把失败当成功",code:999)}catch let e as NSError {if e.code==999{throw e}}
        }
        CloudMock.respond={_ in throw URLError(.notConnectedToInternet)}
        do{_=try await api.call("/offline");throw NSError(domain:"网络中断不应成功",code:999)}catch let e as NSError{if e.code==999{throw e}}
        print("PASS: 注册回跳、过期提示、拒绝外部回跳、RPC身份、快照与时区解析、会话刷新数据、400/401/429/503及断网错误")
    }
}
