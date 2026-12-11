import Speech
import AVFoundation
import Combine

// On-device recognition only. Unsupported devices keep the manual form.
final class Voice: ObservableObject {
    @Published var listening=false
    @Published var hint=""
    @Published var words=""
    private let engine=AVAudioEngine()
    private var task:SFSpeechRecognitionTask?, request:SFSpeechAudioBufferRecognitionRequest?
    private var token=UUID(), tapped=false, active=false
    func start(){
        stop(); let key=UUID(); token=key; words=""
        guard let rec=SFSpeechRecognizer(locale:Locale(identifier:"zh-CN")), rec.isAvailable, rec.supportsOnDeviceRecognition else {hint="这台设备暂不能离线识别普通话，请手动填写。";return}
        hint="请允许语音识别与麦克风访问。"
        SFSpeechRecognizer.requestAuthorization { s in DispatchQueue.main.async {
            guard self.token==key else{return}
            guard s == .authorized else {self.hint="未获语音识别权限，可继续手动填写。";return}
            AVAudioSession.sharedInstance().requestRecordPermission { ok in DispatchQueue.main.async {
                guard self.token==key else{return}
                guard ok else {self.hint="麦克风未获授权，可继续手动填写。";return}
                self.listen(rec,key)
            }}
        }}
    }
    private func listen(_ rec:SFSpeechRecognizer,_ key:UUID){
        do {
            let session=AVAudioSession.sharedInstance()
            try session.setCategory(.record,mode:.measurement);try session.setActive(true);active=true
            let node=engine.inputNode, format=node.outputFormat(forBus:0)
            guard format.channelCount>0 && format.sampleRate>0 else {throw DiaryError.invalid("没有可用麦克风。")}
            let r=SFSpeechAudioBufferRecognitionRequest();r.requiresOnDeviceRecognition=true;r.shouldReportPartialResults=true;request=r
            node.installTap(onBus:0,bufferSize:1024,format:format){b,_ in r.append(b)};tapped=true
            engine.prepare();try engine.start();listening=true;hint="请说出实际奶量，例如「六十毫升」。"
            task=rec.recognitionTask(with:r){res,err in DispatchQueue.main.async {
                guard self.token==key else{return}
                if let res=res {self.words=res.bestTranscription.formattedString}
                if res?.isFinal == true || err != nil {self.stop(); self.hint=self.words.isEmpty ? "没有听清，可以重试或手动填写。" : "请核对识别结果和奶量。"}
            }}
            DispatchQueue.main.asyncAfter(deadline:.now()+8){[weak self] in guard let self=self,self.token==key else{return};self.finish()}
        } catch {stop();hint="麦克风暂不可用，请手动填写。"}
    }
    func finish(){ let key=token;engine.stop();request?.endAudio();listening=false;hint="请核对奶量。";DispatchQueue.main.asyncAfter(deadline:.now()+1.5){[weak self] in if self?.token==key {self?.stop()} } }
    func stop(){token=UUID();engine.stop();if tapped{engine.inputNode.removeTap(onBus:0);tapped=false};request?.endAudio();task?.cancel();task=nil;request=nil;listening=false;if active{try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation);active=false}}
}
