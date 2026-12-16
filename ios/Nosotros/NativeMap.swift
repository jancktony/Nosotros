import SwiftUI
import MapKit

struct NativeRoute: Identifiable {let id=UUID();let route: MKRoute;let name: String;var distance: String {String(format:"%.1f km",route.distance/1000)};var minutes: Int {max(1,Int(ceil(route.expectedTravelTime/60)))}}
@MainActor final class NativeNavigation: ObservableObject {
    @Published var query=""
    @Published var results: [MKMapItem]=[]
    @Published var route: NativeRoute?
    @Published var step=0
    @Published var searching=false
    @Published var message=""
    @Published var focus: CLLocationCoordinate2D?
    private var search: MKLocalSearch?
    private var directions: MKDirections?
    private var epoch=UUID()
    func lookup(near: CLLocationCoordinate2D?) async {
        let text=query.trimmingCharacters(in:.whitespacesAndNewlines);guard !text.isEmpty else{return};search?.cancel();let generation=UUID();epoch=generation;searching=true;defer {if epoch==generation {searching=false}}
        let request=MKLocalSearch.Request();request.naturalLanguageQuery=text;request.resultTypes=[.address,.pointOfInterest]
        if let near {request.region=MKCoordinateRegion(center:near,latitudinalMeters:35_000,longitudinalMeters:35_000)}
        let task=MKLocalSearch(request:request);search=task
        do {let response=try await task.start();guard epoch==generation else{return};results=Array(response.mapItems.prefix(8));message=results.isEmpty ? "No se encontró. Añade barrio y ciudad o selecciona el punto en el mapa." : ""} catch {if epoch==generation {message="No se pudo buscar. Revisa internet e incluye la ciudad."}}
    }
    func navigate(to item: MKMapItem,from origin: CLLocationCoordinate2D?) async {
        guard let origin else{message="Activa tu ubicación para calcular la ruta.";return};directions?.cancel()
        let request=MKDirections.Request();request.source=MKMapItem(placemark:MKPlacemark(coordinate:origin));request.destination=item;request.transportType = .automobile;request.requestsAlternateRoutes=false
        let task=MKDirections(request:request);directions=task;searching=true;defer {searching=false}
        do {let response=try await task.calculate();guard let first=response.routes.first else{return};route=NativeRoute(route:first,name:item.name ?? "Destino");step=0;results=[];focus=nil;message=""} catch {message="No se pudo calcular la ruta. Revisa la conexión."}
    }
    func navigate(place: NativePlace,from origin: CLLocationCoordinate2D?) async {let item=MKMapItem(placemark:MKPlacemark(coordinate:place.coordinate));item.name=place.title;await navigate(to:item,from:origin)}
    func follow(_ current: CLLocation?) {guard let current,let route else{return};let steps=route.route.steps.filter {!$0.instructions.isEmpty};if step<steps.count-1,steps[step].polyline.pointCount>0 {let coordinate=steps[step].polyline.coordinate;if current.distance(from:CLLocation(latitude:coordinate.latitude,longitude:coordinate.longitude))<25 {step+=1}}}
    func stop() {directions?.cancel();route=nil;step=0}
}
private final class PersonPin: NSObject,MKAnnotation {
    let id: String;var title: String?;@objc dynamic var coordinate: CLLocationCoordinate2D;var avatar: String;var together: Bool
    init(id:String,title:String,coordinate:CLLocationCoordinate2D,avatar:String="",together:Bool=false) {self.id=id;self.title=title;self.coordinate=coordinate;self.avatar=avatar;self.together=together}
}
struct NativeMap: UIViewRepresentable {
    @AppStorage("native-theme") private var theme="Rosa original"
    let members: [NativeMember]
    let places: [NativePlace]
    let together: Bool
    let threeD: Bool
    let satellite: Bool
    var focus: CLLocationCoordinate2D?
    var route: MKRoute?
    var historyPath:String=""
    var pick: Bool=false
    var onPick: ((CLLocationCoordinate2D)->Void)?
    var onGesture: ()->Void={}
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIView(context:Context)->MKMapView {
        let map=MKMapView();map.delegate=context.coordinator;map.showsCompass=true;map.showsUserLocation=false;map.isPitchEnabled=true;map.isRotateEnabled=true;map.pointOfInterestFilter = .includingAll;map.setRegion(MKCoordinateRegion(center:CLLocationCoordinate2D(latitude:10.98,longitude:-74.8),span:MKCoordinateSpan(latitudeDelta:0.035,longitudeDelta:0.035)),animated:false)
        let tap=UILongPressGestureRecognizer(target:context.coordinator,action:#selector(Coordinator.pickPoint(_:)));map.addGestureRecognizer(tap);context.coordinator.map=map;return map
    }
    func updateUIView(_ map:MKMapView,context:Context) {
        let c=context.coordinator;c.parent=self
        let type: MKMapType=satellite ? .hybridFlyover : .standard
        if map.mapType != type {map.mapType=type}
        if c.pitch != threeD {c.pitch=threeD;let camera=map.camera.copy() as! MKMapCamera;camera.pitch=threeD ? 55 : 0;map.setCamera(camera,animated:true)}
        let valid=members.filter(\.hasLocation)
        let key=valid.map {"\($0.id):\($0.lat):\($0.lng):\($0.avatar.hashValue)"}.joined()+places.map {"\($0.id):\($0.lat):\($0.lng):\($0.title)"}.joined()+String(together)+theme
        if c.key != key {
            c.key=key;map.removeAnnotations(map.annotations)
            var joined=false
            if together,valid.count==2 {
                let a=valid[0],b=valid[1],d=CLLocation(latitude:a.lat,longitude:a.lng).distance(from:CLLocation(latitude:b.lat,longitude:b.lng))
                let fresh=valid.allSatisfy {NativeStore.now-$0.locationAt<120_000 && NativeStore.now-$0.locationAt>=(-2000) && $0.accuracy>0 && $0.accuracy<=80}
                if fresh,d<=max(30,min(80,a.accuracy+b.accuracy)) {map.addAnnotation(PersonPin(id:"together",title:"Juntos ♡",coordinate:.init(latitude:(a.lat+b.lat)/2,longitude:(a.lng+b.lng)/2),avatar:a.avatar,together:true));joined=true}
            }
            if !joined {valid.forEach {map.addAnnotation(PersonPin(id:$0.id,title:$0.name,coordinate:$0.coordinate,avatar:$0.avatar))}}
            for p in places {map.addAnnotation(PersonPin(id:"place:\(p.id)",title:p.title,coordinate:p.coordinate))}
            if !c.initialFit,!valid.isEmpty {c.initialFit=true;map.showAnnotations(map.annotations.filter {($0 as? PersonPin)?.id.hasPrefix("place:") == false},animated:false)}
        }
        if let point=focus,c.focus?.latitude != point.latitude || c.focus?.longitude != point.longitude {c.focus=point;map.setCenter(point,animated:true)}
        if historyPath != c.historyPath {
            c.historyPath=historyPath
            if route==nil {map.removeOverlays(map.overlays);let coordinates=NativeContract.decodePath(historyPath).map {CLLocationCoordinate2D(latitude:$0.0,longitude:$0.1)};if coordinates.count>1 {let line=MKPolyline(coordinates:coordinates,count:coordinates.count);map.addOverlay(line);map.setVisibleMapRect(line.boundingMapRect,edgePadding:UIEdgeInsets(top:40,left:30,bottom:50,right:30),animated:false)}}
        }
        if route !== c.route {c.route=route;map.removeOverlays(map.overlays);if let route {map.addOverlay(route.polyline);map.setVisibleMapRect(route.polyline.boundingMapRect,edgePadding:UIEdgeInsets(top:130,left:35,bottom:220,right:35),animated:true)}}
    }
    final class Coordinator:NSObject,MKMapViewDelegate {
        var parent:NativeMap;weak var map:MKMapView?;var key="";var initialFit=false;var pitch=false;var focus:CLLocationCoordinate2D?;var route:MKRoute?;var historyPath=""
        init(_ parent:NativeMap){self.parent=parent}
        @objc func pickPoint(_ gesture:UILongPressGestureRecognizer) {guard parent.pick,gesture.state == .began,let map else{return};parent.onPick?(map.convert(gesture.location(in:map),toCoordinateFrom:map))}
        func mapView(_ mapView:MKMapView,regionWillChangeAnimated animated:Bool) {if mapView.subviews.first?.gestureRecognizers?.contains(where:{$0.state == .began || $0.state == .changed})==true {parent.onGesture()}}
        func mapView(_ mapView:MKMapView,viewFor annotation:MKAnnotation)->MKAnnotationView? {
            guard let pin=annotation as? PersonPin else{return nil}
            let view=MKMarkerAnnotationView(annotation:annotation,reuseIdentifier:nil);view.canShowCallout=true;view.markerTintColor=UIColor(NativePalette.named(parent.theme).accent)
            if pin.id.hasPrefix("place:") {view.glyphImage=UIImage(systemName:"mappin");view.titleVisibility = .visible}
            else {view.glyphText=pin.together ? "♡" : String(pin.title?.prefix(1) ?? "?");view.displayPriority = .required
                if pin.avatar.count<=90000,let data=Data(base64Encoded:pin.avatar.components(separatedBy:",").last ?? ""),let image=UIImage(data:data) {let iv=UIImageView(image:image);iv.frame=CGRect(x:0,y:0,width:48,height:48);iv.contentMode = .scaleAspectFill;iv.layer.cornerRadius=24;iv.clipsToBounds=true;view.detailCalloutAccessoryView=iv}
            };return view
        }
        func mapView(_ mapView:MKMapView,rendererFor overlay:MKOverlay)->MKOverlayRenderer {if let line=overlay as? MKPolyline {let renderer=MKPolylineRenderer(polyline:line);renderer.strokeColor = .systemBlue;renderer.lineWidth=6;return renderer};return MKOverlayRenderer(overlay:overlay)}
    }
}
