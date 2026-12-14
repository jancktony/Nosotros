import Foundation
import CoreLocation
import CoreMotion
import UIKit
import UserNotifications
import FirebaseFirestore
import AVFoundation

@MainActor final class NativeLocation: NSObject, ObservableObject, CLLocationManagerDelegate, UNUserNotificationCenterDelegate {
    @Published var sharing = false
    @Published var status = "Ubicación pausada"
    @Published var authorization: CLAuthorizationStatus = .notDetermined
    @Published var current: CLLocation?
    private let manager = CLLocationManager()
    private let motion = CMMotionActivityManager()
    private weak var store: NativeStore?
    private var placeID: String?
    private var candidateID = "", candidateCount = 0
    private var baseline = false
    private var uploadedAt = Date.distantPast
    private var mode = "UNKNOWN"
    private var visit: DocumentReference?
    private var inBackground = false
    private var localWanted = false
    private var tripPoints = [CLLocation]()
    private var tripStart: Date?
    private var lastMoving = Date.distantPast
    private var tripDistance = 0.0
    private var tripFrom = ""
    private var tripModes = [String:Int]()
    private var soundPlayer: AVAudioPlayer?
    private var ringTask: Task<Void,Never>?
    override init() {super.init();manager.delegate=self;manager.desiredAccuracy=kCLLocationAccuracyBest;manager.distanceFilter=15;manager.pausesLocationUpdatesAutomatically=true;manager.activityType = .otherNavigation;UIDevice.current.isBatteryMonitoringEnabled=true;UNUserNotificationCenter.current().delegate=self}
    var canRing: Bool {UserDefaults.standard.bool(forKey:"find-ios-\(store?.uid ?? "")-\(store?.pairID ?? "")")}
    func setRingConsent(_ value:Bool) {
        guard let store else{return};UserDefaults.standard.set(value,forKey:"find-ios-\(store.uid)-\(store.pairID ?? "")")
        if !value {stopRing()};store.perform {try await store.updateMe(["findPhoneEnabled":value])}
        objectWillChange.send()
    }
    private var preference: String { "location-sharing-\(store?.uid ?? "")-\(store?.pairID ?? "")" }
    func connect(_ store: NativeStore) {
        if self.store !== store {self.store=store}
        guard store.pairID != nil,store.user?.isEmailVerified==true else {stop();return}
        sharing=UserDefaults.standard.bool(forKey:preference)
        authorization=manager.authorizationStatus
        if sharing {start()};registerPlaces()
    }
    func setSharing(_ enabled: Bool) {
        guard let store,store.user != nil else {return}
        UserDefaults.standard.set(enabled,forKey:preference);sharing=enabled
        if enabled {baseline=false;if manager.authorizationStatus == .notDetermined {manager.requestWhenInUseAuthorization()} else {start()}}
        else {finishTrip(to:store.me?.place ?? "");stopHardware();status="Ubicación pausada";store.perform {try await store.updateMe(["pausedUntil":Int64.max])}}
    }
    func locateLocally() {
        localWanted=true
        if manager.authorizationStatus == .notDetermined {manager.requestWhenInUseAuthorization()} else {start()}
    }
    func requestBackground() {if manager.authorizationStatus == .authorizedWhenInUse {manager.requestAlwaysAuthorization()} else if manager.authorizationStatus == .notDetermined {manager.requestWhenInUseAuthorization()}}
    func requestNotifications() {UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound,.badge]) {_ ,_ in}}
    func phase(_ active: Bool) {
        inBackground = !active
        if active,sharing || localWanted {start()}
        if !active,(!sharing || manager.authorizationStatus != .authorizedAlways) {stopHardware()}
    }
    private func start() {
        guard sharing || localWanted,store?.user?.isEmailVerified==true,store?.pairID != nil else {return}
        let auth=manager.authorizationStatus;authorization=auth
        guard auth == .authorizedAlways || auth == .authorizedWhenInUse else {status="Permite ubicación en los ajustes de iPhone.";return}
        guard !inBackground || (sharing && auth == .authorizedAlways) else {return}
        manager.allowsBackgroundLocationUpdates = sharing && auth == .authorizedAlways
        manager.showsBackgroundLocationIndicator=true;manager.startUpdatingLocation()
        if sharing && auth == .authorizedAlways {manager.startMonitoringSignificantLocationChanges()}
        status="Buscando una ubicación precisa…"
        if sharing && CMMotionActivityManager.isActivityAvailable() {motion.startActivityUpdates(to:.main) { [weak self] a in Task { @MainActor in
            guard let self,let a else{return};self.mode=a.walking || a.running ? "WALK" : a.cycling ? "BIKE" : a.automotive ? "VEHICLE" : a.stationary ? "STILL" : "UNKNOWN"
        }}}
        registerPlaces()
    }
    private func stopHardware() {manager.stopUpdatingLocation();manager.stopMonitoringSignificantLocationChanges();motion.stopActivityUpdates();manager.monitoredRegions.forEach {manager.stopMonitoring(for:$0)}}
    func stop() {stopHardware();sharing=false;localWanted=false;tripPoints=[];tripStart=nil;tripDistance=0;tripModes=[:];baseline=false;placeID=nil;visit=nil;current=nil;stopRing();status="Ubicación pausada"}
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {authorization=manager.authorizationStatus;if authorization == .denied || authorization == .restricted {stopHardware();status="Ubicación sin permiso"} else if sharing || localWanted {start()}}
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {status="No se pudo obtener GPS. Esperando una lectura nueva."}
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard sharing || localWanted,let store,store.pairID != nil else{return}
        for fix in locations.sorted(by:{$0.timestamp<$1.timestamp}) {
            guard NativeContract.validFix(lat:fix.coordinate.latitude,lng:fix.coordinate.longitude,accuracy:fix.horizontalAccuracy,at:fix.timestamp) else{continue}
            if let previous=current {
                guard fix.timestamp>previous.timestamp else{continue}
                if previous.horizontalAccuracy<=35,Date().timeIntervalSince(previous.timestamp)<60,fix.horizontalAccuracy>max(previous.horizontalAccuracy*1.5,previous.horizontalAccuracy+5),fix.distance(from:previous)<=previous.horizontalAccuracy+fix.horizontalAccuracy {continue}
            }
            current=fix;status="Precisión ±\(Int(fix.horizontalAccuracy.rounded())) m"
            guard sharing else{continue}
            let now=Date();guard now.timeIntervalSince(uploadedAt)>=10 else{continue};uploadedAt=now
            classify(fix)
            let place=store.places.first {$0.id==placeID}?.title ?? ""
            let battery=UIDevice.current.batteryLevel
            let velocity=max(0,fix.speed)*3.6
            let rawMode=mode == "UNKNOWN" ? (velocity<2 ? "STILL" : velocity<8 ? "WALK" : "VEHICLE") : mode
            let selected=UserDefaults.standard.string(forKey:"vehicle-\(store.uid)") ?? "VEHICLE"
            let movement=rawMode=="VEHICLE" && ["CAR","MOTO","BUS"].contains(selected) ? selected : rawMode
            recordTrip(fix,mode:movement)
            let tail=NativeContract.encodePath(tripPoints.suffix(300).map {($0.coordinate.latitude,$0.coordinate.longitude)})
            store.perform {try await store.updateMe(["lat":fix.coordinate.latitude,"lng":fix.coordinate.longitude,"acc":fix.horizontalAccuracy,"locationAt":Int64(fix.timestamp.timeIntervalSince1970*1000),"updatedAt":NativeStore.now,"pausedUntil":0,"speedKmh":velocity,"mode":movement,"route":tail,"placeName":place,"battery":battery<0 ? -1 : Int(battery*100),"charging":UIDevice.current.batteryState == .charging || UIDevice.current.batteryState == .full])}
        }
    }
    private func classify(_ fix: CLLocation) {
        guard fix.horizontalAccuracy<=35,let store else{return}
        let match=store.places.filter {p in CLLocation(latitude:p.lat,longitude:p.lng).distance(from:fix)+fix.horizontalAccuracy<=p.radius}.min {a,b in CLLocation(latitude:a.lat,longitude:a.lng).distance(from:fix)<CLLocation(latitude:b.lat,longitude:b.lng).distance(from:fix)}
        if !baseline {baseline=true;placeID=match?.id;return}
        // Uncertain readings near an edge cannot manufacture a departure.
        if match==nil,let previous=store.places.first(where:{$0.id==placeID}),CLLocation(latitude:previous.lat,longitude:previous.lng).distance(from:fix)-fix.horizontalAccuracy<=previous.radius {return}
        let candidate=match?.id ?? "outside"
        if candidateID==candidate {candidateCount+=1} else {candidateID=candidate;candidateCount=1}
        guard candidateCount>=2,match?.id != placeID else{return}
        let previous=store.places.first {$0.id==placeID};placeID=match?.id
        let oldVisit=visit;visit=nil
        if let match {finishTrip(to:match.title)}
        store.perform {if let previous {try await store.addEvent("leave",place:previous.title)};if let oldVisit {try await oldVisit.updateData(["end":NativeStore.now])};if let match,let root=store.root {try await store.addEvent("arrive",place:match.title);let ref=root.collection("visits").document();try await ref.setData(["uid":store.uid,"placeId":match.id,"placeName":match.title,"start":NativeStore.now,"lat":match.lat,"lng":match.lng]);self.visit=ref}}
    }
    private func recordTrip(_ fix:CLLocation,mode:String) {
        guard fix.horizontalAccuracy<=60 else{return}
        if let last=tripPoints.last,fix.timestamp.timeIntervalSince(last.timestamp)>120 {finishTrip(to:"")}
        let moving=mode != "STILL" && mode != "UNKNOWN"
        if moving {lastMoving=fix.timestamp;if tripStart==nil {tripStart=fix.timestamp;tripFrom=store?.me?.place ?? "";tripPoints=[];tripDistance=0;tripModes=[:]};tripModes[mode,default:0]+=1}
        guard tripStart != nil else{return}
        if let last=tripPoints.last {let d=fix.distance(from:last);if d>=max(10,fix.horizontalAccuracy)/2 {tripDistance+=d;tripPoints.append(fix)}} else {tripPoints.append(fix)}
        if tripPoints.count>800 {tripPoints=tripPoints.enumerated().filter {$0.offset%2==0}.map(\.element)}
        if !moving,fix.timestamp.timeIntervalSince(lastMoving)>180 {finishTrip(to:store?.me?.place ?? "")}
    }
    private func finishTrip(to:String) {
        guard let store,let root=store.root,let start=tripStart else{return}
        let points=tripPoints,distance=tripDistance,mode=tripModes.max(by:{$0.value<$1.value})?.key ?? "UNKNOWN",from=tripFrom
        tripStart=nil;tripPoints=[];tripDistance=0;tripModes=[:]
        guard distance>=300,points.count>=3,mode != "UNKNOWN",let end=points.last?.timestamp else{return}
        let path=NativeContract.encodePath(points.map {($0.coordinate.latitude,$0.coordinate.longitude)}),actor=store.uid
        store.perform {try await root.collection("trips").document().setData(["uid":actor,"mode":mode,"start":Int64(start.timeIntervalSince1970*1000),"end":Int64(end.timeIntervalSince1970*1000),"distanceM":distance,"from":from,"to":to,"path":path])}
    }
    func registerPlaces() {
        guard sharing,authorization == .authorizedAlways,let store,CLLocationManager.isMonitoringAvailable(for:CLCircularRegion.self) else{return}
        manager.monitoredRegions.forEach {manager.stopMonitoring(for:$0)}
        let places=store.places.sorted {a,b in guard let current else{return a.id<b.id};return CLLocation(latitude:a.lat,longitude:a.lng).distance(from:current)<CLLocation(latitude:b.lat,longitude:b.lng).distance(from:current)}
        for p in places.prefix(20) {let region=CLCircularRegion(center:p.coordinate,radius:min(p.radius,manager.maximumRegionMonitoringDistance),identifier:"nosotros:\(p.id)");region.notifyOnEntry=true;region.notifyOnExit=true;manager.startMonitoring(for:region)}
    }
    func locationManager(_ manager: CLLocationManager,didEnterRegion region: CLRegion) {if sharing {manager.requestLocation()}}
    func locationManager(_ manager: CLLocationManager,didExitRegion region: CLRegion) {if sharing {manager.requestLocation()}}
    func notify(_ record: NativeRecord) {
        guard store?.enabled("placeAlerts")==true,let type=record.data["type"] as? String,["arrive","leave"].contains(type),let place=record.data["placeName"] as? String,!place.isEmpty else{return}
        let content=UNMutableNotificationContent();content.body="\(type=="arrive" ? "Llegó a" : "Salió de") \(place)";content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:record.id,content:content,trigger:nil))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,willPresent notification: UNNotification,withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions)->Void) {completionHandler([.banner,.sound])}
    func ring() {
        guard let store,canRing,store.me?.find==true,store.enabled("findPhone"),!store.ringing else{return}
        store.ringing=true
        Task {try? await store.root?.collection("deviceCommands").document(store.uid).updateData(["status":"ringing","handledAt":FieldValue.serverTimestamp()])}
        // A generated tone avoids bundling media or pretending to bypass iPhone volume/silent policies.
        var wav=Data();func u16(_ x: UInt16){wav.append(UInt8(x&255));wav.append(UInt8(x>>8))};func u32(_ x: UInt32){u16(UInt16(x&65535));u16(UInt16(x>>16))}
        let count=16000;wav.append(contentsOf:Array("RIFF".utf8));u32(UInt32(36+count*2));wav.append(contentsOf:Array("WAVEfmt ".utf8));u32(16);u16(1);u16(1);u32(16000);u32(32000);u16(2);u16(16);wav.append(contentsOf:Array("data".utf8));u32(UInt32(count*2))
        for i in 0..<count {let v=Int16(sin(Double(i)*2*Double.pi*880/16000)*9000);u16(UInt16(bitPattern:v))}
        do {try AVAudioSession.sharedInstance().setCategory(.playback,mode:.default);try AVAudioSession.sharedInstance().setActive(true);soundPlayer=try AVAudioPlayer(data:wav);soundPlayer?.numberOfLoops = -1;soundPlayer?.play()} catch {store.error="No se pudo reproducir el sonido. Revisa el volumen.";stopRing()}
        ringTask?.cancel();ringTask=Task {try? await Task.sleep(nanoseconds:30_000_000_000);guard !Task.isCancelled else{return};stopRing()}
    }
    func stopRing() {ringTask?.cancel();ringTask=nil;soundPlayer?.stop();soundPlayer=nil;guard let store,store.ringing else{return};store.ringing=false;Task {try? await store.root?.collection("deviceCommands").document(store.uid).updateData(["status":"stopped","handledAt":FieldValue.serverTimestamp()])}}
}
