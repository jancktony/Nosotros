import SwiftUI
import MapKit

struct NativeDestinationScreen:View {
    let place:NativePlace
    @EnvironmentObject var store:NativeStore
    @EnvironmentObject var location:NativeLocation
    @Environment(\.dismiss) var dismiss
    @StateObject private var navigation=NativeNavigation()
    @State private var shared=false
    @State private var arrived=false
    private var origin:CLLocationCoordinate2D? {location.current?.coordinate ?? store.me.flatMap {$0.hasLocation ? $0.coordinate : nil}}
    var body:some View {NavigationStack {VStack(spacing:12) {
        NativeMap(members:store.activeMembers,places:[place],together:false,threeD:true,satellite:false,route:navigation.route?.route).frame(minHeight:220)
        if let route=navigation.route {HStack {Text("\(route.minutes) min").bold();Spacer();Text(route.distance);Spacer();Text(Date().addingTimeInterval(route.route.expectedTravelTime),style:.time)}.padding(.horizontal)
            if store.enabled("sharedTrips") {Button(shared ? "Dejar de compartir llegada" : "Compartir llegada") {store.perform {if shared {try await store.stopJourney()} else {try await store.shareJourney(name:place.title,coordinate:place.coordinate,eta:route.route.expectedTravelTime)};shared.toggle()}}}
            List {ForEach(Array(route.route.steps.filter {!$0.instructions.isEmpty}.enumerated()),id:\.offset) {index,step in Label(step.instructions,systemImage:index==navigation.step ? "arrow.triangle.turn.up.right.diamond.fill" : "arrow.turn.up.right").foregroundStyle(index==navigation.step ? Color.accentColor : Color.primary)}}
        } else {if navigation.searching {ProgressView()};if !navigation.message.isEmpty {Text(navigation.message).font(.footnote).padding()};Button("Calcular ruta") {Task {await navigation.navigate(place:place,from:origin)}};Spacer()}
    }.navigationTitle(place.title).navigationBarTitleDisplayMode(.inline).toolbar {Button("Cerrar") {if shared {store.perform {try await store.stopJourney()}};navigation.stop();dismiss()}}
    .task {location.locateLocally();await navigation.navigate(place:place,from:origin)}
    .onChange(of:location.current) {value in navigation.follow(value);if navigation.route==nil,!navigation.searching,origin != nil {Task {await navigation.navigate(place:place,from:origin)}};if shared,!arrived,let value,value.distance(from:CLLocation(latitude:place.lat,longitude:place.lng))<40 {arrived=true;store.perform {try await store.arrivedJourney()}}}
    }}
}
struct NativeTripDetail:View {
    let record:NativeRecord
    var body:some View {VStack(alignment:.leading,spacing:14) {
        NativeMap(members:[],places:[],together:false,threeD:false,satellite:false,historyPath:record.data["path"] as? String ?? "")
        Text("\(record.data["from"] as? String ?? "Inicio") → \(record.data["to"] as? String ?? "Destino")").font(.headline).padding(.horizontal)
        Text("\(NativeDate.text(record.data["start"])) · \(Int((record.data["distanceM"] as? NSNumber)?.doubleValue ?? 0)) m").font(.subheadline).foregroundStyle(.secondary).padding()
    }.navigationTitle("Trayecto").navigationBarTitleDisplayMode(.inline)}
}
