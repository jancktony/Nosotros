import Foundation
import Combine
import AVFoundation
import FirebaseFirestore
import WebRTC
import CryptoKit

// Codec stays on a serial audio queue. A tap is installed only while the user holds the microphone.
final class NativeAMRAudio {
    private let queue=DispatchQueue(label:"nosotros.amr")
    private var input: AVAudioEngine?
    private var output: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var encoder: UnsafeMutableRawPointer?
    private var decoder: UnsafeMutableRawPointer?
    private var pcm=[Int16](), encoded=[Data]()
    private var stream=UInt32.random(in:0...UInt32.max),sequence: UInt32=0
    private var lastSequence=[UInt32:UInt32]()
    private var playingStream: UInt32?
    private var queuedFrames=0
    private var epoch=UUID()
    // El formato se crea solo al transmitir; algunos iPhone no exponen el motor
    // de audio durante el arranque y no debemos cerrar la aplicación por eso.
    private lazy var format: AVAudioFormat = AVAudioFormat(commonFormat:.pcmFormatFloat32,sampleRate:8000,channels:1,interleaved:false)!
    private static let sizes=[13,14,16,18,20,21,27,32,6,0,0,0,0,0,0,1]
    private func session() throws {let session=AVAudioSession.sharedInstance();try session.setCategory(.playAndRecord,mode:.voiceChat,options:[.defaultToSpeaker,.allowBluetooth]);try session.setActive(true)}
    func start(send: @escaping (Data)->Void,failure: @escaping ()->Void) throws {
        try session(); stop()
        let engine=AVAudioEngine(),node=engine.inputNode,source=node.outputFormat(forBus:0)
        guard source.sampleRate>0,source.channelCount>0,let converter=AVAudioConverter(from:source,to:format) else {throw NSError(domain:"audio",code:1)}
        let id=UUID()
        queue.sync {epoch=id;encoder=nos_amr_encoder_create();pcm=[];encoded=[];sequence=0;stream=UInt32.random(in:0...UInt32.max)}
        guard encoder != nil else {throw NSError(domain:"codec",code:1)}
        node.installTap(onBus:0,bufferSize:960,format:source) { [weak self] buffer,_ in
            guard let self else{return}
            let capacity=AVAudioFrameCount(ceil(Double(buffer.frameLength)*8000/source.sampleRate)+32)
            guard let converted=AVAudioPCMBuffer(pcmFormat:self.format,frameCapacity:capacity) else{return}
            var supplied=false, error: NSError?
            converter.convert(to:converted,error:&error) { _,status in
                if supplied {status.pointee = .noDataNow;return nil};supplied=true;status.pointee = .haveData;return buffer
            }
            guard error==nil,let channel=converted.floatChannelData?[0] else {failure();return}
            let samples=(0..<Int(converted.frameLength)).map {Int16(max(-32768,min(32767,Double(channel[$0])*32767)))}
            self.queue.async { [weak self] in
                guard let self,self.epoch==id,let encoder=self.encoder else{return}
                self.pcm.append(contentsOf:samples)
                while self.pcm.count>=160 {
                    let block=Array(self.pcm.prefix(160));self.pcm.removeFirst(160);var bytes=[UInt8](repeating:0,count:64)
                    let size=block.withUnsafeBufferPointer {p in nos_amr_encode(encoder,p.baseAddress,&bytes)}
                    guard size>0,size<=64 else{failure();return}
                    self.encoded.append(Data(bytes.prefix(Int(size))))
                    if self.encoded.count==6 {if let packet=NativeContract.packet(stream:self.stream,sequence:self.sequence,frames:self.encoded) {send(packet)};self.sequence &+= 1;self.encoded=[]}
                }
            }
        }
        do {try engine.start();input=engine} catch {node.removeTap(onBus:0);queue.sync {nos_amr_encoder_destroy(encoder);encoder=nil};throw error}
    }
    func stop(send: ((Data)->Void)?=nil) {
        if let input {input.inputNode.removeTap(onBus:0);input.stop();self.input=nil}
        queue.sync {
            if !encoded.isEmpty,let p=NativeContract.packet(stream:stream,sequence:sequence,frames:encoded) {send?(p)}
            epoch=UUID();nos_amr_encoder_destroy(encoder);encoder=nil;pcm=[];encoded=[]
        }
    }
    func receive(_ data: Data) {
        guard let packet=NativeContract.frames(data) else{return}
        queue.async { [weak self] in
            guard let self else{return}
            if let last=self.lastSequence[packet.0],packet.1<=last {return}
            self.lastSequence[packet.0]=packet.1;if self.lastSequence.count>16 {self.lastSequence=[packet.0:packet.1]}
            for frame in packet.2 {
                let b=Array(frame);guard let first=b.first,first & 0x83 == 0,Self.sizes[Int(first>>3 & 15)]==b.count else{return}
            }
            if self.playingStream != packet.0 {nos_amr_decoder_destroy(self.decoder);self.decoder=nos_amr_decoder_create();self.playingStream=packet.0}
            guard let decoder=self.decoder else{return}
            var samples=[Int16]()
            for frame in packet.2 {var block=[Int16](repeating:0,count:160);frame.withUnsafeBytes {p in nos_amr_decode(decoder,p.bindMemory(to:UInt8.self).baseAddress,&block)};samples+=block}
            DispatchQueue.main.async { [weak self] in self?.play(samples) }
        }
    }
    private func play(_ samples: [Int16]) {
        guard queuedFrames<6400 else{return}
        do {
            if output==nil {try session();let engine=AVAudioEngine(),node=AVAudioPlayerNode();engine.attach(node);engine.connect(node,to:engine.mainMixerNode,format:format);try engine.start();node.play();output=engine;player=node}
            guard let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(samples.count)),let channel=buffer.floatChannelData?[0] else{return}
            buffer.frameLength=AVAudioFrameCount(samples.count)
            for (i,s) in samples.enumerated() {channel[i]=Float(s)/32768}
            queuedFrames+=samples.count
            player?.scheduleBuffer(buffer,completionCallbackType:.dataPlayedBack) { [weak self] _ in DispatchQueue.main.async {self?.queuedFrames=max(0,(self?.queuedFrames ?? 0)-samples.count)} }
        } catch {close()}
    }
    func testSpeaker() {play((0..<2400).map {Int16(sin(Double($0)*2*Double.pi*880/8000)*6000)})}
    func close() {stop();player?.stop();output?.stop();player=nil;output=nil;queuedFrames=0;queue.sync {nos_amr_decoder_destroy(decoder);decoder=nil;playingStream=nil;lastSequence=[:]}}
}

@MainActor final class NativeVoice: NSObject, ObservableObject, RTCPeerConnectionDelegate, RTCDataChannelDelegate {
    @Published var reception=false
    @Published var talking=false
    @Published var connected=false
    @Published var relay=false
    @Published var relayReady=false
    @Published var status="Recepción desactivada"
    @Published var recordingNote=false
    @Published var drafts: [NoteDraft]=[]
    struct NoteDraft: Identifiable {let id:String;let url:URL;let duration:Int64}
    private weak var store: NativeStore?
    private lazy var factory: RTCPeerConnectionFactory = { RTCInitializeSSL(); return RTCPeerConnectionFactory() }()
    private var pc: RTCPeerConnection?
    private var channel: RTCDataChannel?
    private var call: DocumentReference?
    private var callsListener: ListenerRegistration?
    private var callListener: ListenerRegistration?
    private var iceListener: ListenerRegistration?
    private var peerPresence: ListenerRegistration?
    private var packetListener: ListenerRegistration?
    private var localIce=[RTCIceCandidate](),remoteIce=[RTCIceCandidate](),seenIce=Set<String>()
    private var sentCandidates=[DocumentReference](),seenPackets=Set<String>()
    private var remoteSet=false,settingRemote=false,published=false,held=false,opening=false,startingAudio=false
    private var generation=UUID(),sessionID=""
    private var clockOffset: TimeInterval=0
    private var pending=[Data](),inFlight=false
    private var tick: Task<Void,Never>?
    private var negotiation: Task<Void,Never>?
    private var lastActivity=Date.distantPast,lastPresence=Date.distantPast,lastDial=Date.distantPast
    private var audio=NativeAMRAudio()
    private var recorder: AVAudioRecorder?
    private var noteFile: URL?
    private var noteStart=0.0
    private var noteLimit: Task<Void,Never>?
    private var notePlayer: AVAudioPlayer?
    private var interruption: NSObjectProtocol?
    private var active=true
    override init() {super.init();interruption=NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] _ in Task { @MainActor in self?.release();self?.cancelNote();self?.audio.close();self?.notePlayer?.stop() } }}
    private var now: Date {Date().addingTimeInterval(clockOffset)}
    private var root: DocumentReference? {store?.root}
    private var actor: String {store?.uid ?? ""}
    private var peer: String? {store?.partner?.id ?? (store?.pair["members"] as? [String])?.first {$0 != actor}}
    private var key: String {"voice-reception-\(actor)-\(store?.pairID ?? "")"}
    func configure(_ store: NativeStore) {
        self.store=store
        let identity="\(store.uid):\(store.pairID ?? "")"
        if sessionID != identity {stop();self.store=store;sessionID=identity;reloadDrafts()}
        guard store.user?.isEmailVerified==true,store.pairID != nil else {stop();return}
        if !store.enabled("voiceNotes") {cancelNote();notePlayer?.stop()}
        guard store.enabled("walkie") else {if reception {stop()};return}
        if UserDefaults.standard.bool(forKey:key),!reception,active {startReception()}
        if relay && !store.enabled("walkieRelay") {setRelay(false)}
    }
    func setReception(_ value: Bool) {
        guard let store,store.enabled("walkie") else{return}
        UserDefaults.standard.set(value,forKey:key)
        if value {startReception()} else {stop()}
    }
    private func startReception() {
        guard !reception,active,let root,!actor.isEmpty,store?.enabled("walkie")==true else{return}
        reception=true;status="Preparando canal…"
        callsListener=root.collection("walkieCalls").order(by:"createdAt",descending:true).limit(to:10).addSnapshotListener { [weak self] snapshot,error in Task { @MainActor in
            guard let self,self.reception else{return}
            if error != nil {self.status="No se pudo acceder al canal privado";return}
            guard let doc=snapshot?.documents.first(where:{$0.get("to") as? String==self.actor && $0.get("answer")==nil && self.now.timeIntervalSince(($0.get("createdAt") as? Timestamp)?.dateValue() ?? .distantPast)<45 && self.now.timeIntervalSince(($0.get("createdAt") as? Timestamp)?.dateValue() ?? .distantFuture)>=(-2)}) else{return}
            if self.call?.documentID==doc.documentID {return}
            if self.pc != nil || self.opening {guard (doc.get("uid") as? String ?? "")<self.actor else{return};self.closePeer()}
            self.accept(doc)
        }}
        let saved=UserDefaults.standard.bool(forKey:key+"-relay");if saved && store?.enabled("walkieRelay")==true {setRelay(true)}
        tick=Task {while !Task.isCancelled && reception {if Date().timeIntervalSince(lastActivity)>60 && !talking {audio.close()};if relay && Date().timeIntervalSince(lastPresence)>180 {await publishPresence()};if pc==nil && !opening && Date().timeIntervalSince(lastDial)>5 {dial()};if !pending.isEmpty {flush()};try? await Task.sleep(nanoseconds:500_000_000)}}
        dial()
    }
    func phase(_ active: Bool) {self.active=active;if !active {release();cancelNote();stop()} else if let store {configure(store)}}
    func stop() {
        release();cancelNote();tick?.cancel();tick=nil;callsListener?.remove();callsListener=nil
        peerPresence?.remove();peerPresence=nil;packetListener?.remove();packetListener=nil
        if relay {root?.collection("walkiePresence").document(actor).setData(["relay":false,"protocol":NativeContract.protocolName,"updatedAt":FieldValue.serverTimestamp()])}
        reception=false;relay=false;relayReady=false;pending=[];seenPackets=[];closePeer();audio.close();notePlayer?.stop();status="Recepción desactivada"
    }
    private func closePeer() {
        generation=UUID();negotiation?.cancel();negotiation=nil;callListener?.remove();callListener=nil;iceListener?.remove();iceListener=nil
        channel?.close();channel=nil;pc?.close();pc=nil
        call?.delete();call=nil;sentCandidates.forEach {$0.delete()};sentCandidates=[];localIce=[];remoteIce=[];seenIce=[];remoteSet=false;published=false;settingRemote=false;opening=false;connected=false
        if talking {release()}
    }
    func testSpeaker() {release();notePlayer?.stop();audio.testSpeaker()}
    func reconnect() {closePeer();lastDial = .distantPast;if reception {dial()}}
    private func begin() {
        let config=RTCConfiguration();config.sdpSemantics = .unifiedPlan
        config.iceServers=[RTCIceServer(urlStrings:["stun:stun.l.google.com:19302"]),RTCIceServer(urlStrings:["stun:stun.cloudflare.com:3478"])]
        pc=factory.peerConnection(with:config,constraints:RTCMediaConstraints(mandatoryConstraints:nil,optionalConstraints:nil),delegate:self)
        status="Conectando…";lastDial=Date()
        let epoch=generation
        negotiation=Task {try? await Task.sleep(nanoseconds:12_000_000_000);if !Task.isCancelled,generation==epoch,!connected {closePeer();status=relayReady ? "Canal alternativo listo" : "No se pudo conectar. Revisa recepción y redes difíciles en ambos.";maybeTalk()}}
    }
    private func offer(_ answer: Bool) async throws -> RTCSessionDescription {
        guard let pc else {throw CancellationError()}
        return try await withCheckedThrowingContinuation { continuation in
            let callback: (RTCSessionDescription?,Error?)->Void = {s,e in if let s {continuation.resume(returning:s)} else {continuation.resume(throwing:e ?? NSError(domain:"sdp",code:1))}}
            let constraints=RTCMediaConstraints(mandatoryConstraints:nil,optionalConstraints:nil)
            if answer {pc.answer(for:constraints,completionHandler:callback)} else {pc.offer(for:constraints,completionHandler:callback)}
        }
    }
    private func description(_ sdp: RTCSessionDescription,local: Bool) async throws {
        guard let pc else{throw CancellationError()}
        try await withCheckedThrowingContinuation { (c:CheckedContinuation<Void,Error>) in
            let done:(Error?)->Void={if let e=$0 {c.resume(throwing:e)} else {c.resume()}}
            if local {pc.setLocalDescription(sdp,completionHandler:done)} else {pc.setRemoteDescription(sdp,completionHandler:done)}
        }
    }
    private func dial() {
        guard reception,pc==nil,!opening,let root,let peer else{return}
        opening=true;begin();let epoch=generation
        let config=RTCDataChannelConfiguration();config.isOrdered=false;config.maxRetransmits=0
        if let data=pc?.dataChannel(forLabel:NativeContract.protocolName,configuration:config) {attach(data)}
        let ref=root.collection("walkieCalls").document();call=ref
        Task {do {let sdp=try await offer(false);guard epoch==generation else{return};try await description(sdp,local:true);guard epoch==generation else{return};try await ref.setData(["uid":actor,"to":peer,"offer":sdp.sdp,"createdAt":FieldValue.serverTimestamp()]);guard epoch==generation else{return};published=true;opening=false;flushLocal();listen(ref)} catch {if epoch==generation {closePeer();status="No se pudo preparar la llamada"}}}
    }
    private func accept(_ doc: DocumentSnapshot) {
        guard reception,let text=doc.get("offer") as? String,text.utf8.count<=32000 else{return}
        opening=true;call=doc.reference;begin();let epoch=generation
        Task {do {try await description(RTCSessionDescription(type:.offer,sdp:text),local:false);guard epoch==generation else{return};remoteSet=true;let sdp=try await offer(true);guard epoch==generation else{return};try await description(sdp,local:true);guard epoch==generation else{return};try await doc.reference.updateData(["answer":sdp.sdp]);guard epoch==generation else{return};published=true;opening=false;flushLocal();listen(doc.reference);flushRemote()} catch {if epoch==generation {closePeer();status="No se pudo aceptar la llamada"}}}
    }
    private func listen(_ ref: DocumentReference) {
        let epoch=generation
        callListener=ref.addSnapshotListener { [weak self] d,e in Task { @MainActor in
            guard let self,self.generation==epoch else{return}
            guard e==nil,let d,d.exists else{self.closePeer();return}
            if !self.remoteSet,!self.settingRemote,let answer=d.get("answer") as? String,answer.utf8.count<=32000 {self.settingRemote=true;do {try await self.description(RTCSessionDescription(type:.answer,sdp:answer),local:false);guard self.generation==epoch else{return};self.remoteSet=true;self.settingRemote=false;self.flushRemote()} catch {self.closePeer()}}
        }}
        iceListener=ref.collection("candidates").addSnapshotListener { [weak self] s,e in Task { @MainActor in
            guard let self,self.generation==epoch else{return};if e != nil {self.closePeer();return}
            for d in s?.documents ?? [] where d.get("uid") as? String != self.actor && !self.seenIce.contains(d.documentID) {
                self.seenIce.insert(d.documentID)
                guard let candidate=d.get("candidate") as? String,candidate.utf8.count<=4096,let mid=d.get("mid") as? String,mid.utf8.count<=128,let n=d.get("line") as? NSNumber,(0...32).contains(n.intValue) else {continue}
                self.remoteIce.append(RTCIceCandidate(sdp:candidate,sdpMLineIndex:n.int32Value,sdpMid:mid))
            };self.flushRemote()
        }}
    }
    private func flushRemote() {guard remoteSet else{return};for ice in remoteIce {pc?.add(ice)};remoteIce=[]}
    private func flushLocal() {guard published,let call else{return};for ice in localIce {let ref=call.collection("candidates").document();sentCandidates.append(ref);ref.setData(["uid":actor,"candidate":ice.sdp,"mid":ice.sdpMid ?? "","line":ice.sdpMLineIndex])};localIce=[]}
    private func attach(_ data: RTCDataChannel) {guard data.label==NativeContract.protocolName else{data.close();return};channel=data;data.delegate=self;changed()}
    private func changed() {connected=channel?.readyState == .open && [RTCIceConnectionState.connected,.completed].contains(pc?.iceConnectionState ?? .new);if connected {negotiation?.cancel();negotiation=nil;status="Canal directo listo";maybeTalk()}}
    func press() {guard reception else{status="Activa recepción primero";return};held=true;lastActivity=Date();if pc==nil {dial()};maybeTalk()}
    private func maybeTalk() {
        guard held,!talking,!startingAudio,(connected || relayReady),active else{return}
        startingAudio=true
        Task {defer {startingAudio=false};let permission=await withCheckedContinuation {c in AVAudioSession.sharedInstance().requestRecordPermission {c.resume(returning:$0)}};guard held,active,reception,(connected || relayReady) else{return};guard permission else{status="Permite el micrófono en Ajustes de iPhone.";held=false;return}
            do {try audio.start(send:{ [weak self] data in Task { @MainActor in self?.send(data) }},failure:{ [weak self] in Task { @MainActor in self?.release();self?.status="No se pudo capturar el micrófono" }});talking=true;status="Transmitiendo"} catch {held=false;talking=false;status="No se pudo abrir el micrófono"}
        }
    }
    func release() {held=false;if talking {audio.stop(send:{ [weak self] data in Task { @MainActor in self?.send(data) }});talking=false;flush()};status=connected ? "Canal directo listo" : relayReady ? "Canal alternativo listo" : reception ? "En espera" : "Recepción desactivada"}
    private func send(_ data: Data) {guard reception,NativeContract.frames(data) != nil else{return};lastActivity=Date();if connected,let channel,channel.bufferedAmount<2048,channel.sendData(RTCDataBuffer(data:data,isBinary:true)) {return};if relayReady {if pending.count>=8 {pending.removeFirst()};pending.append(data)}}
    func setRelay(_ enabled: Bool) {
        guard reception,enabled == false || store?.enabled("walkieRelay")==true else{return}
        UserDefaults.standard.set(enabled,forKey:key+"-relay");relay=enabled;peerPresence?.remove();peerPresence=nil;packetListener?.remove();packetListener=nil;relayReady=false
        guard let root else{return}
        if !enabled {root.collection("walkiePresence").document(actor).setData(["relay":false,"protocol":NativeContract.protocolName,"updatedAt":FieldValue.serverTimestamp()]);return}
        if let peer {peerPresence=root.collection("walkiePresence").document(peer).addSnapshotListener { [weak self] d,e in Task { @MainActor in guard let self,self.relay else{return};self.relayReady=e==nil && d?.metadata.isFromCache==false && d?.get("relay") as? Bool==true && d?.get("protocol") as? String==NativeContract.protocolName && self.now.timeIntervalSince((d?.get("updatedAt") as? Timestamp)?.dateValue() ?? .distantPast)<480;self.maybeTalk() }}}
        packetListener=root.collection("walkiePackets").whereField("to",isEqualTo:actor).limit(to:30).addSnapshotListener { [weak self] s,e in Task { @MainActor in
            guard let self,self.relay,self.reception,e==nil else{return}
            for doc in s?.documents ?? [] where !doc.metadata.isFromCache && !doc.metadata.hasPendingWrites && !self.seenPackets.contains(doc.documentID) {
                self.seenPackets.insert(doc.documentID);if self.seenPackets.count>500 {self.seenPackets=[doc.documentID]}
                guard doc.get("uid") as? String==self.peer,let time=(doc.get("createdAt") as? Timestamp)?.dateValue(),self.now.timeIntervalSince(time)>=(-2),self.now.timeIntervalSince(time)<14,let data=doc.get("audio") as? Data,let packets=NativeContract.unbundle(data) else {doc.reference.delete();continue}
                self.notePlayer?.stop();for p in packets {self.audio.receive(p)};self.lastActivity=Date();doc.reference.delete()
            }
        }}
        Task {await publishPresence()}
    }
    private func publishPresence() async {
        guard relay,let root else{return};lastPresence=Date()
        do {let ref=root.collection("walkiePresence").document(actor);try await ref.setData(["relay":true,"protocol":NativeContract.protocolName,"updatedAt":FieldValue.serverTimestamp()]);let doc=try await ref.getDocument(source:.server);if let time=doc.get("updatedAt") as? Timestamp {clockOffset=time.dateValue().timeIntervalSinceNow};let old=try await root.collection("walkiePackets").whereField("uid",isEqualTo:actor).limit(to:50).getDocuments(source:.server);for doc in old.documents {if let date=(doc.get("createdAt") as? Timestamp)?.dateValue(),now.timeIntervalSince(date)>15 {try? await doc.reference.delete()}}} catch {relayReady=false;status="No se pudo preparar el canal alternativo"}
    }
    private func flush() {
        guard relayReady,!inFlight,!pending.isEmpty,let root,let peer else{return};let packets=Array(pending.prefix(8));pending.removeFirst(min(8,pending.count));guard let data=NativeContract.bundle(packets) else{return};inFlight=true
        root.collection("walkiePackets").document().setData(["uid":actor,"to":peer,"audio":data,"createdAt":FieldValue.serverTimestamp(),"expiresAt":Int64(now.timeIntervalSince1970*1000)+14_000]) { [weak self] error in Task { @MainActor in self?.inFlight=false;if error != nil {self?.status="No se pudo transmitir por el canal alternativo"} }}
    }
    private var draftFolder: URL? {guard let store,let pid=store.pairID,!actor.isEmpty else{return nil};let hash=SHA256.hash(data:Data("\(pid):\(actor)".utf8)).map {String(format:"%02x",$0)}.joined();let path=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("VoiceDrafts/\(hash)");try? FileManager.default.createDirectory(at:path,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication]);return path}
    func reloadDrafts() {guard let path=draftFolder else{drafts=[];return};drafts=((try? FileManager.default.contentsOfDirectory(at:path,includingPropertiesForKeys:nil)) ?? []).compactMap {url in let p=url.deletingPathExtension().lastPathComponent.split(separator:"_");guard url.pathExtension=="m4a",p.count==2,UUID(uuidString:String(p[0])) != nil,let n=Int64(p[1]),(300...30000).contains(n) else{return nil};return NoteDraft(id:String(p[0]),url:url,duration:n)}}
    func startNote() {
        guard store?.enabled("voiceNotes")==true,!recordingNote,active else{return};release()
        Task {let granted=await withCheckedContinuation {c in AVAudioSession.sharedInstance().requestRecordPermission {c.resume(returning:$0)}};guard granted,active else{status="Permite el micrófono para grabar.";return}
            do {let session=AVAudioSession.sharedInstance();try session.setCategory(.playAndRecord,mode:.spokenAudio,options:[.defaultToSpeaker,.allowBluetooth]);try session.setActive(true)
                let url=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a");let rec=try AVAudioRecorder(url:url,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:24000,AVNumberOfChannelsKey:1,AVEncoderBitRateKey:24000]);guard rec.record(forDuration:30) else{throw NSError(domain:"audio",code:2)}
                recorder=rec;noteFile=url;noteStart=ProcessInfo.processInfo.systemUptime;recordingNote=true;noteLimit=Task {try? await Task.sleep(nanoseconds:30_000_000_000);if !Task.isCancelled {finishNote()}}
            } catch {status="No se pudo grabar la nota"}
        }
    }
    func cancelNote() {noteLimit?.cancel();noteLimit=nil;recorder?.stop();recorder=nil;if let noteFile {try? FileManager.default.removeItem(at:noteFile)};noteFile=nil;recordingNote=false}
    func finishNote() {
        guard recordingNote,let url=noteFile,let folder=draftFolder else{return};let duration=min(Int64(30_000),Int64((ProcessInfo.processInfo.systemUptime-noteStart)*1000));noteLimit?.cancel();noteLimit=nil;recorder?.stop();recorder=nil;noteFile=nil;recordingNote=false
        do {let bytes=try Data(contentsOf:url);defer {try? FileManager.default.removeItem(at:url)};guard (300...30000).contains(duration),(1...150000).contains(bytes.count) else{status="La nota debe durar entre 0,3 y 30 segundos";return};let id=UUID().uuidString,target=folder.appendingPathComponent("\(id)_\(duration).m4a");try bytes.write(to:target,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication]);reloadDrafts();if let draft=drafts.first(where:{$0.id==id}) {Task {await sendDraft(draft)}}} catch {status="No se pudo guardar el borrador"}
    }
    func sendDraft(_ draft: NoteDraft) async {
        guard let root,store?.enabled("voiceNotes")==true else{return};let id=actor,pid=store?.pairID
        do {let data=try Data(contentsOf:draft.url);guard (1...150000).contains(data.count) else{return};let ref=root.collection("voiceNotes").document(draft.id);let existing=try await ref.getDocument(source:.server)
            guard id==actor,pid==store?.pairID else{return}
            if existing.exists {guard existing.get("uid") as? String==id,existing.get("audio") as? Data==data else{return}} else {try await ref.setData(["uid":id,"audio":data,"durationMs":draft.duration,"createdAt":FieldValue.serverTimestamp()])}
            guard id==actor,pid==store?.pairID else{return};try FileManager.default.removeItem(at:draft.url);reloadDrafts();status="Nota enviada"
        } catch {status="Nota conservada: vuelve a intentar enviarla."}
    }
    func discard(_ draft: NoteDraft) {try? FileManager.default.removeItem(at:draft.url);reloadDrafts()}
    func playNote(_ note: NativeRecord) {
        guard store?.enabled("voiceNotes")==true,let root else{return}
        let expectedSession=sessionID
        Task {do {let d=try await root.collection("voiceNotes").document(note.id).getDocument();guard expectedSession==sessionID,store?.user?.isEmailVerified==true,store?.enabled("voiceNotes")==true,let data=d.get("audio") as? Data,(1...150000).contains(data.count) else{return};release();audio.close();try AVAudioSession.sharedInstance().setCategory(.playback,mode:.spokenAudio);try AVAudioSession.sharedInstance().setActive(true);notePlayer=try AVAudioPlayer(data:data);notePlayer?.play();if d.get("uid") as? String != actor {try? await d.reference.updateData(["receivedBy":actor,"receivedAt":FieldValue.serverTimestamp()])}} catch {status="No se pudo reproducir la nota"}}
    }
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didChange stateChanged: RTCSignalingState) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didAdd stream: RTCMediaStream) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didRemove stream: RTCMediaStream) {}
    nonisolated func peerConnectionShouldNegotiate(_ peerConnection: RTCPeerConnection) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didChange newState: RTCIceConnectionState) {Task { @MainActor in guard peerConnection===self.pc else{return};self.changed();if newState == .failed || newState == .closed {self.closePeer()}}}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didChange newState: RTCIceGatheringState) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didGenerate candidate: RTCIceCandidate) {Task { @MainActor in guard peerConnection===self.pc else{return};self.localIce.append(candidate);self.flushLocal()}}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didRemove candidates: [RTCIceCandidate]) {}
    nonisolated func peerConnection(_ peerConnection: RTCPeerConnection,didOpen dataChannel: RTCDataChannel) {Task { @MainActor in guard peerConnection===self.pc else{dataChannel.close();return};self.attach(dataChannel)}}
    nonisolated func dataChannelDidChangeState(_ dataChannel: RTCDataChannel) {Task { @MainActor in guard dataChannel===self.channel else{return};self.changed()}}
    nonisolated func dataChannel(_ dataChannel: RTCDataChannel,didReceiveMessageWith buffer: RTCDataBuffer) {guard buffer.isBinary,NativeContract.frames(buffer.data) != nil else{return};let data=buffer.data;Task { @MainActor in guard self.reception,self.connected,dataChannel===self.channel else{return};self.lastActivity=Date();self.notePlayer?.stop();self.audio.receive(data)}}
}
