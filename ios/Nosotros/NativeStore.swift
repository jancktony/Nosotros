import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import CoreLocation

struct NativeMember: Identifiable {
    var id: String; var name: String; var lat: Double; var lng: Double; var accuracy: Double; var at: Int64; var locationAt: Int64
    var battery: Int; var charging: Bool; var place: String; var mode: String; var speed: Double; var avatar: String; var find: Bool; var pausedUntil: Int64
    var coordinate: CLLocationCoordinate2D { .init(latitude:lat,longitude:lng) }
    var hasLocation: Bool { at > 0 && lat.isFinite && lng.isFinite && abs(lat)<=90 && abs(lng)<=180 && (lat != 0 || lng != 0) && pausedUntil < NativeStore.now }
    init(_ doc: DocumentSnapshot) {
        let d=doc.data() ?? [:]; id=doc.documentID; name=d["name"] as? String ?? ""; lat=(d["lat"] as? NSNumber)?.doubleValue ?? 0; lng=(d["lng"] as? NSNumber)?.doubleValue ?? 0; accuracy=(d["acc"] as? NSNumber)?.doubleValue ?? 0; if !accuracy.isFinite || accuracy<0 || accuracy>100000 {accuracy=0}
        at=(d["updatedAt"] as? NSNumber)?.int64Value ?? 0; locationAt=(d["locationAt"] as? NSNumber)?.int64Value ?? at
        battery=(d["battery"] as? NSNumber)?.intValue ?? -1;if !(-1...100).contains(battery) {battery = -1}; charging=d["charging"] as? Bool ?? false; place=d["placeName"] as? String ?? ""; mode=d["mode"] as? String ?? "UNKNOWN"; speed=(d["speedKmh"] as? NSNumber)?.doubleValue ?? 0;if !speed.isFinite || speed<0 || speed>500 {speed=0}; avatar=d["avatar"] as? String ?? ""; find=d["findPhoneEnabled"] as? Bool ?? false; pausedUntil=(d["pausedUntil"] as? NSNumber)?.int64Value ?? 0
    }
}
struct NativePlace: Identifiable {
    var id: String; var owner: String; var address: String; var city: String; var name: String; var lat: Double; var lng: Double; var radius: Double
    var valid:Bool {lat.isFinite && lng.isFinite && abs(lat)<=90 && abs(lng)<=180 && radius.isFinite && radius>0 && radius<=10000}
    var title: String { NativeContract.placeName(address:address,city:city,fallback:name) }
    var coordinate: CLLocationCoordinate2D { .init(latitude:lat,longitude:lng) }
    init(id:String,owner:String,address:String,city:String,name:String,lat:Double,lng:Double,radius:Double) {self.id=id;self.owner=owner;self.address=address;self.city=city;self.name=name;self.lat=lat;self.lng=lng;self.radius=radius}
    init(_ doc: DocumentSnapshot) { let d=doc.data() ?? [:];id=doc.documentID;owner=d["owner"] as? String ?? "";address=d["address"] as? String ?? "";city=d["city"] as? String ?? "";name=d["name"] as? String ?? "";lat=(d["lat"] as? NSNumber)?.doubleValue ?? 0;lng=(d["lng"] as? NSNumber)?.doubleValue ?? 0;radius=(d["radius"] as? NSNumber)?.doubleValue ?? 100 }
}
struct NativeRecord: Identifiable { let id: String; let data: [String:Any]; init(_ doc: DocumentSnapshot) {id=doc.documentID;data=doc.data() ?? [:]} }
struct NativeFeature: Identifiable {
    let id: String; let title: String
    static let all: [NativeFeature] = [("walkie","Walkie-talkie"),("voiceNotes","Notas de voz"),("walkieRelay","Voz en redes difíciles"),("map3d","Mapa 3D"),("mapTogether","Juntos"),("profilePhoto","Foto de perfil"),("placeAlerts","Llegadas y salidas"),("findPhone","Encontrar teléfono"),("sharedTrips","Viajes compartidos"),("photoFavorites","Favoritos"),("batteryAlerts","Batería"),("compactWidgets","Widgets Android"),("appPresence","Actividad Android"),("sleepStatus","Descanso Android"),("mapPlaces","Lugares del mapa"),("mapGlobe","Globo Android"),("autoUpdates","Actualizaciones Android"),("manualUpdates","Buscar actualizaciones Android"),("lockDetails","Detalles en bloqueo")].map { .init(id:$0.0,title:$0.1) }
}
@MainActor final class NativeStore: ObservableObject {
    @Published var user: User?
    @Published var ready = false
    @Published var busy = false
    @Published var error = ""
    @Published var pairID: String?
    @Published var pair: [String:Any] = [:]
    @Published var members: [NativeMember] = []
    @Published var places: [NativePlace] = []
    @Published var events: [NativeRecord] = []
    @Published var trips: [NativeRecord] = []
    @Published var visits: [NativeRecord] = []
    @Published var photos: [NativeRecord] = []
    @Published var notes: [NativeRecord] = []
    @Published var requests: [NativeRecord] = []
    @Published var journeys: [NativeRecord] = []
    @Published var releases: [NativeRecord] = []
    @Published var activity: [String:[String:Any]] = [:]
    @Published var ringing = false
    var onSessionLost: (() -> Void)?
    var onPairChanged: (() -> Void)?
    var onRemoteRing: (() -> Void)?
    var onRemoteEvent: ((NativeRecord) -> Void)?
    private var authHandle: AuthStateDidChangeListenerHandle?
    private var listeners: [ListenerRegistration] = []
    private var noteListener: ListenerRegistration?
    private var activityListener: ListenerRegistration?
    private var journeyListener: ListenerRegistration?
    private var adminListeners: [ListenerRegistration] = []
    private var featureSignature = ""
    private var generation = UUID()
    private var seenEvents = Set<String>()
    private var eventBaseline = false
    let db = Firestore.firestore()
    nonisolated static var now: Int64 { Int64(Date().timeIntervalSince1970*1000) }
    var uid: String { user?.uid ?? "" }
    var isAdmin: Bool { !uid.isEmpty && pair["admin"] as? String == uid }
    var flags: [String:String] { pair["featureFlags"] as? [String:String] ?? [:] }
    var pairMemberIDs: [String] { pair["members"] as? [String] ?? [] }
    var activeMembers: [NativeMember] {
        let ids=Set(pairMemberIDs)
        return members.filter { ids.contains($0.id) }
    }
    var me: NativeMember? { activeMembers.first { $0.id == uid } }
    var partner: NativeMember? {
        guard pairMemberIDs.contains(uid),let id=pairMemberIDs.first(where:{$0 != uid}) else{return nil}
        return members.first { $0.id == id }
    }
    var root: DocumentReference? { pairID.map {db.collection("pairs").document($0)} }
    var since: Date? { (pair["since"] as? NSNumber).map {Date(timeIntervalSince1970:$0.doubleValue/1000)} }
    func enabled(_ key: String) -> Bool { NativeContract.feature(key,flags:flags,admin:isAdmin) }
    func allowedFor(_ key: String, member: String) -> Bool { NativeContract.feature(key,flags:flags,admin:pair["admin"] as? String == member) }
    init() {
        Auth.auth().languageCode = "es"
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            Task { @MainActor in await self?.session(user) }
        }
    }
    private func clear() {
        onSessionLost?(); generation=UUID(); listeners.forEach {$0.remove()}; listeners=[]
        noteListener?.remove();noteListener=nil;activityListener?.remove();activityListener=nil;journeyListener?.remove();journeyListener=nil;journeys=[];adminListeners.forEach {$0.remove()};adminListeners=[]
        pairID=nil;pair=[:];members=[];places=[];events=[];trips=[];visits=[];photos=[];notes=[];requests=[];releases=[];activity=[:];featureSignature="";seenEvents=[];eventBaseline=false;ready=false
    }
    private func session(_ candidate: User?) async {
        clear(); user=nil
        guard let candidate, NativeContract.allowed(candidate.email) else {busy=false;return}
        let epoch=generation
        do {
            try await candidate.reload()
            guard candidate.isEmailVerified else {error="Verifica tu correo y vuelve a iniciar sesión.";busy=false;return}
            _ = try await candidate.getIDTokenResult(forcingRefresh:true)
            guard epoch==generation, Auth.auth().currentUser?.uid==candidate.uid else {return}
            user=candidate
            let result=try await db.collection("pairs").whereField("members",arrayContains:candidate.uid).limit(to:1).getDocuments()
            guard epoch==generation else {return}
            ready=true; busy=false
            if let doc=result.documents.first { attach(doc.documentID) }
        } catch { if epoch==generation {fail(error);busy=false} }
    }
    func perform(_ work: @escaping () async throws -> Void) { Task { busy=true;defer {busy=false};do {try await work()} catch {fail(error)} } }
    func fail(_ error: Error) {
        let code=(error as NSError).code
        self.error = [17009,17004,17008,17011].contains(code) ? "Correo o contraseña incorrectos." : code==17010 ? "Espera un momento antes de volver a intentarlo." : "No se pudo completar la operación. Revisa tu sesión, permisos y conexión."
    }
    func login(email: String,password: String,register: Bool=false) async throws {
        guard NativeContract.allowed(email) else {error="Esta aplicación es privada para ustedes dos.";return}
        let auth=Auth.auth();let email=email.trimmingCharacters(in:.whitespacesAndNewlines)
        let result = try await (register ? auth.createUser(withEmail:email,password:password) : auth.signIn(withEmail:email,password:password))
        if !result.user.isEmailVerified { error="Verifica tu correo antes de entrar." }
    }
    func verify() async throws { guard let u=Auth.auth().currentUser,NativeContract.allowed(u.email) else{return};try await u.sendEmailVerification();error="Revisa tu correo para verificar la cuenta." }
    func reloadVerification() async {await session(Auth.auth().currentUser)}
    func reset(_ email: String) async throws {guard NativeContract.allowed(email) else {error="Usa tu correo autorizado.";return};try await Auth.auth().sendPasswordReset(withEmail:email.trimmingCharacters(in:.whitespacesAndNewlines));error="Revisa tu correo para recuperar la contraseña."}
    func signOut() {clear();user=nil;try? Auth.auth().signOut()}
    func join(_ code: String) async throws {
        guard let user, user.isEmailVerified,code.count==6,code.allSatisfy({$0.isNumber}) else {return}
        let doc=try await db.collection("codes").document(code).getDocument()
        guard let pid=doc.get("pairId") as? String,(doc.get("expiresAt") as? NSNumber)?.int64Value ?? 0 > Self.now else {error="El código no existe o venció.";return}
        try await db.collection("pairs").document(pid).updateData(["members":FieldValue.arrayUnion([uid]),"joinCode":code]);attach(pid)
    }
    func createPair() async throws {
        guard user?.email?.lowercased()=="jancktoni@gmail.com",user?.isEmailVerified==true else{return}
        let code=String(Int.random(in:100000...999999)),ref=db.collection("pairs").document()
        try await ref.setData(["members":[uid],"admin":uid,"code":code,"createdAt":Self.now])
        try await db.collection("codes").document(code).setData(["pairId":ref.documentID,"owner":uid,"expiresAt":Self.now+86_400_000]);attach(ref.documentID)
    }
    private func attach(_ id: String) {
        let actor=uid;guard !actor.isEmpty else {return};pairID=id
        let ref=db.collection("pairs").document(id)
        listeners.append(ref.addSnapshotListener { [weak self] d,e in Task { @MainActor in
            guard let self,self.uid==actor,self.pairID==id else{return}
            guard e==nil,let d,d.exists,(d.get("members") as? [String])?.contains(actor)==true else {self.signOut();self.error="Ya no tienes acceso a esta pareja.";return}
            self.pair=d.data() ?? [:];self.syncFeatureListeners();self.onPairChanged?()
        }})
        listeners.append(ref.collection("members").addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.pairID==id else{return};if e==nil {self.members=s?.documents.map(NativeMember.init) ?? []} }})
        listeners.append(ref.collection("places").addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.pairID==id else{return};if e==nil {self.places=s?.documents.map(NativePlace.init).filter(\.valid) ?? [];self.onPairChanged?()} }})
        for (name,field,count) in [("events","at",100),("trips","start",60),("visits","start",60),("photos","at",40)] {
            listeners.append(ref.collection(name).order(by:field,descending:true).limit(to:count).addSnapshotListener { [weak self] s,e in Task { @MainActor in
                guard let self,self.uid==actor,self.pairID==id,e==nil else{return};let records=s?.documents.map(NativeRecord.init) ?? []
                switch name {
                case "events":
                    if self.eventBaseline {for r in records where !self.seenEvents.contains(r.id) && r.data["uid"] as? String != actor && (r.data["at"] as? NSNumber)?.int64Value ?? 0 > Self.now-60_000 {self.onRemoteEvent?(r)}}
                    self.seenEvents=Set(records.map(\.id));self.eventBaseline=true;self.events=records
                case "trips":self.trips=records
                case "visits":self.visits=records
                default:self.photos=records
                }
            }})
        }
        listeners.append(ref.collection("deviceCommands").document(actor).addSnapshotListener { [weak self] d,e in Task { @MainActor in
            guard let self,self.uid==actor,self.pairID==id,e==nil,let d,d.get("status") as? String=="queued",(d.get("expiresAt") as? NSNumber)?.int64Value ?? 0 > Self.now else{return}
            guard self.me?.find==true,self.enabled("findPhone") else{return}
            self.onRemoteRing?()
        }})
        // iOS must never impersonate an installed Android APK for release-review rules.
        ref.collection("members").document(actor).setData(["iosVersion":Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", "iosPlatform":"ios"],merge:true)
    }
    private func syncFeatureListeners() {
        let signature=flags.sorted {$0.key<$1.key}.map {"\($0.key):\($0.value)"}.joined()+String(isAdmin)
        guard signature != featureSignature,let root else {return};featureSignature=signature
        noteListener?.remove();noteListener=nil;notes=[];activityListener?.remove();activityListener=nil;activity=[:]
        let actor=uid, pid=pairID
        if enabled("voiceNotes") {noteListener=root.collection("voiceNotes").order(by:"createdAt",descending:true).limit(to:30).addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.pairID==pid,e==nil else{return};self.notes=s?.documents.map(NativeRecord.init) ?? [] }}}
        journeyListener?.remove();journeyListener=nil;journeys=[]
        if enabled("sharedTrips") {journeyListener=root.collection("journeys").addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.pairID==pid,self.enabled("sharedTrips"),e==nil else{return};self.journeys=s?.documents.map(NativeRecord.init) ?? [] }}}
        // Per-target flags are checked before reading activity; no request for other-app access on iOS.
        if let other=(pair["members"] as? [String])?.first(where:{$0 != actor}),allowedFor("appPresence",member:other) {
            activityListener=root.collection("appPresence").document(other).addSnapshotListener { [weak self] d,e in Task { @MainActor in guard let self,self.uid==actor,self.pairID==pid,e==nil,self.allowedFor("appPresence",member:other) else{return};self.activity[other]=d?.data() ?? [:] }}
        }
        adminListeners.forEach {$0.remove()};adminListeners=[];requests=[];releases=[]
        if isAdmin {
            adminListeners.append(root.collection("improvementRequests").order(by:"createdAt",descending:true).limit(to:30).addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.isAdmin,e==nil else{return};self.requests=s?.documents.map(NativeRecord.init) ?? [] }})
            adminListeners.append(db.collection("releases").whereField("pairId",isEqualTo:pid ?? "").addSnapshotListener { [weak self] s,e in Task { @MainActor in guard let self,self.uid==actor,self.isAdmin,e==nil else{return};self.releases=s?.documents.map(NativeRecord.init) ?? [] }})
        }
    }
    func updateMe(_ values: [String:Any]) async throws {guard let root,!uid.isEmpty,user?.isEmailVerified==true else{return};try await root.collection("members").document(uid).setData(values,merge:true)}
    func savePlace(_ place: NativePlace?, address: String, city: String, name: String, coordinate: CLLocationCoordinate2D, radius: Double) async throws {
        guard let root,!uid.isEmpty,(-90...90).contains(coordinate.latitude),(-180...180).contains(coordinate.longitude),address.count<=200,city.count<=80 else {return}
        if let place,place.owner != uid && !isAdmin {return}
        let ref=place.map {root.collection("places").document($0.id)} ?? root.collection("places").document()
        let display=NativeContract.placeName(address:address,city:city,fallback:name)
        guard !display.isEmpty else {error="Escribe una dirección y confirma el punto.";return}
        try await ref.setData(["owner":place?.owner ?? uid,"name":display,"address":address,"city":city,"lat":coordinate.latitude,"lng":coordinate.longitude,"radius":min(1000,max(50,radius)),"suggested":false],merge:true)
    }
    func deletePlace(_ place: NativePlace) async throws {guard let root,place.owner==uid || isAdmin else{return};try await root.collection("places").document(place.id).delete()}
    func addEvent(_ type: String, place: String) async throws {guard let root else{return};try await root.collection("events").document().setData(["uid":uid,"type":type,"placeName":place,"at":Self.now,"until":0])}
    func uploadPhoto(full: Data,thumb: Data,caption: String) async throws {
        guard let root,!full.isEmpty,full.count<=750_000,thumb.count<=100_000 else {return}
        let ref=root.collection("photos").document(),batch=db.batch()
        batch.setData(["uid":uid,"at":Self.now,"caption":String(caption.prefix(1000)),"lat":0.0,"lng":0.0,"thumb":thumb],forDocument:ref)
        batch.setData(["img":full],forDocument:ref.collection("full").document("img"));try await batch.commit()
    }
    func fullPhoto(_ photo: NativeRecord) async throws -> Data? {try await root?.collection("photos").document(photo.id).collection("full").document("img").getDocument().get("img") as? Data}
    func deletePhoto(_ photo: NativeRecord) async throws {guard let root,photo.data["uid"] as? String==uid || isAdmin else{return};let ref=root.collection("photos").document(photo.id),batch=db.batch();batch.deleteDocument(ref.collection("full").document("img"));batch.deleteDocument(ref);try await batch.commit()}
    func ring(_ member: NativeMember) async throws {
        guard let root,member.find,allowedFor("findPhone",member:member.id) else {error="Ese teléfono no autorizó el sonido remoto.";return}
        try await root.collection("deviceCommands").document(member.id).setData(["requestId":UUID().uuidString,"requester":uid,"type":"ring","status":"queued","createdAt":FieldValue.serverTimestamp(),"expiresAt":Self.now+59_000])
    }
    func requestLocation(_ member: NativeMember) async throws {try await root?.collection("members").document(member.id).updateData(["liveRequestedUntil":Self.now+240_000])}
    func setFlag(_ key: String,_ value: String) async throws {guard isAdmin,NativeFeature.all.contains(where:{$0.id==key}),["off","admin","all"].contains(value) else{return};try await root?.updateData(["featureFlags.\(key)":value])}
    func requestImprovement(_ text: String) async throws {guard isAdmin,!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return};try await root?.collection("improvementRequests").document().setData(["uid":uid,"text":String(text.prefix(2000)),"state":"received","version":Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "", "createdAt":FieldValue.serverTimestamp()])}
    func shareJourney(name:String,coordinate:CLLocationCoordinate2D,eta:TimeInterval) async throws {
        guard enabled("sharedTrips"),let root,eta.isFinite else{return}
        let now=Self.now,etaMs=Int64(max(0,min(eta,82_800))*1000)
        try await root.collection("journeys").document(uid).setData(["name":String(name.prefix(120)),"lat":coordinate.latitude,"lng":coordinate.longitude,"etaAt":now+etaMs,"expiresAt":now+min(86_400_000,max(3_600_000,etaMs+3_600_000)),"state":"active","updatedAt":FieldValue.serverTimestamp()])
    }
    func stopJourney() async throws {try await root?.collection("journeys").document(uid).delete()}
    func arrivedJourney() async throws {guard enabled("sharedTrips") else{return};try await root?.collection("journeys").document(uid).updateData(["state":"arrived","updatedAt":FieldValue.serverTimestamp()])}

}
