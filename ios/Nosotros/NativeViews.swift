import SwiftUI
import MapKit
import PhotosUI
import ImageIO
import FirebaseFirestore

struct NativePalette {
    let accent: Color;let bg:Color;let surface:Color
    static func named(_ name:String)->Self {
        switch name {
        case "Rojo y negro":return .init(accent:Color(red:1,green:0.16,blue:0.26),bg:Color(red:0.04,green:0.025,blue:0.035),surface:Color(red:0.11,green:0.055,blue:0.07))
        case "Negro y rosa":return .init(accent:Color(red:1,green:0.4,blue:0.76),bg:Color(red:0.055,green:0.04,blue:0.06),surface:Color(red:0.12,green:0.08,blue:0.12))
        case "Rosa completo":return .init(accent:Color(red:1,green:0.68,blue:0.86),bg:Color(red:0.22,green:0.09,blue:0.17),surface:Color(red:0.30,green:0.14,blue:0.24))
        default:return .init(accent:Color(red:0.94,green:0.70,blue:0.84),bg:Color(red:0.055,green:0.085,blue:0.11),surface:Color(red:0.10,green:0.15,blue:0.19))
        }
    }
    static let names=["Rosa original","Rojo y negro","Negro y rosa","Rosa completo"]
}
extension View {func nativeGlass()->some View {self.padding(16).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:24)).overlay(RoundedRectangle(cornerRadius:24).stroke(Color.primary.opacity(0.10),lineWidth:1))}}
enum NativeImage {
    static func compress(_ data:Data,pixels:Int,limit:Int)->Data? {
        guard data.count<=25_000_000,let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:pixels,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else{return nil}
        let image=UIImage(cgImage:cg);var quality=0.85
        while quality>=0.15 {if let result=image.jpegData(compressionQuality:quality),result.count<=limit{return result};quality-=0.1};return nil
    }
    static func thumbnail(_ data:Data,pixels:Int)->UIImage? {
        guard data.count<=1_000_000,let source=CGImageSourceCreateWithData(data as CFData,[kCGImageSourceShouldCache:false] as CFDictionary),let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:pixels,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) else{return nil};return UIImage(cgImage:cg)
    }
    static func activityIcon(_ value:String)->UIImage? {
        guard value.count<=8192,let data=Data(base64Encoded:value),data.starts(with:[137,80,78,71,13,10,26,10]),let source=CGImageSourceCreateWithData(data as CFData,nil),let props=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],let w=props[kCGImagePropertyPixelWidth] as? NSNumber,let h=props[kCGImagePropertyPixelHeight] as? NSNumber,(1...64).contains(w.intValue),(1...64).contains(h.intValue) else{return nil};return thumbnail(data,pixels:32)
    }
    static func avatar(_ value:String)->UIImage? {guard value.count<=90000,let data=Data(base64Encoded:value.components(separatedBy:",").last ?? "") else{return nil};return thumbnail(data,pixels:160)}
}
struct NativeAvatar: View {
    let member:NativeMember?;var size:CGFloat=42
    var body:some View {Group {if let image=NativeImage.avatar(member?.avatar ?? "") {Image(uiImage:image).resizable().scaledToFill()} else {ZStack {Color.pink.opacity(0.18);Text(String((member?.name.isEmpty==false ? member?.name : "?")?.prefix(1) ?? "?")).font(.headline)}}}.frame(width:size,height:size).clipShape(Circle()).overlay(Circle().stroke(.tint,lineWidth:2)).accessibilityLabel(member?.name ?? "Perfil")}
}
struct NativeBattery: View {
    let member: NativeMember
    var body:some View {HStack(spacing:4) {ZStack(alignment:.leading) {RoundedRectangle(cornerRadius:4).stroke(Color.primary.opacity(0.5),lineWidth:1);RoundedRectangle(cornerRadius:3).fill(member.battery<=15 ? Color.red : Color.accentColor).frame(width:max(0,min(1,Double(member.battery)/100))*35);Text(member.battery>=0 ? "\(member.battery)" : "—").font(.system(size:11,weight:.bold)).foregroundStyle(.primary).frame(width:35)}.frame(width:35,height:19);if member.charging {Image(systemName:"bolt.fill").font(.caption)}}.accessibilityLabel(member.battery>=0 ? "Batería \(member.battery) por ciento\(member.charging ? ", cargando" : "")" : "Batería desconocida")}
}
struct NativeLogin: View {
    @EnvironmentObject var store:NativeStore
    @State private var email=""
    @State private var password=""
    @State private var register=false
    var body:some View {NavigationStack {ScrollView {VStack(alignment:.leading,spacing:22) {Image(systemName:"heart.fill").font(.system(size:44)).foregroundStyle(.tint);Text("Nosotros").font(.largeTitle.bold());Text("Tu espacio privado con Kelin").foregroundStyle(.secondary)
        TextField("Correo",text:$email).textContentType(.username).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().padding().background(.thinMaterial,in:RoundedRectangle(cornerRadius:16))
        SecureField("Contraseña",text:$password).textContentType(register ? .newPassword : .password).padding().background(.thinMaterial,in:RoundedRectangle(cornerRadius:16))
        Button(register ? "Crear cuenta" : "Iniciar sesión") {store.perform {try await store.login(email:email,password:password,register:register)}}.buttonStyle(.borderedProminent).disabled(store.busy || password.count<6)
        if store.busy {ProgressView()}
        Toggle("Crear mi cuenta",isOn:$register)
        Button("Recuperar contraseña") {store.perform {try await store.reset(email)}}
        Button("Enviar verificación de correo") {store.perform {try await store.verify()}}
        Button("Ya verifiqué mi correo") {Task {await store.reloadVerification()}}
        Text("Solo pueden entrar las dos cuentas autorizadas y verificadas.").font(.footnote).foregroundStyle(.secondary)
    }.padding(28)}.navigationTitle("Bienvenido")}}
}
struct NativePairing: View {
    @EnvironmentObject var store:NativeStore;@State private var code=""
    var body:some View {NavigationStack {Form {Section("Vincular con tu pareja") {TextField("Código de 6 dígitos",text:$code).keyboardType(.numberPad);Button("Vincular") {store.perform {try await store.join(code)}}.disabled(code.count != 6 || store.busy);if store.user?.email?.lowercased()=="jancktoni@gmail.com" {Button("Crear nuestra pareja") {store.perform {try await store.createPair()}}}}
        Section {Button("Cerrar sesión",role:.destructive) {store.signOut()}}
    }.navigationTitle("Nosotros")}}
}
enum NativeScreen: String {case map="Mapa",find="Encontrar",voice="Voz",history="Historial",places="Lugares",photos="Fotos";var icon:String {switch self {case .map:return "map";case .find:return "location.viewfinder";case .voice:return "mic";case .history:return "clock.arrow.circlepath";case .places:return "mappin.and.ellipse";case .photos:return "photo.on.rectangle"}}}
struct NativeShell: View {
    @EnvironmentObject var store:NativeStore
    @EnvironmentObject var location:NativeLocation
    @EnvironmentObject var voice:NativeVoice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("native-theme") private var theme="Rosa original"
    @AppStorage("native-dock-style") private var dockStyle="wave"
    @AppStorage("native-dock-motion") private var dockMotion="slide"
    @State private var screen:NativeScreen = .map
    @State private var more=false
    @State private var settings=false
    @State private var profile=false
    private var palette:NativePalette { .named(theme) }
    private var animation:Animation? {if reduceMotion || dockMotion=="none" {return nil};return dockMotion=="spring" ? .spring(response:0.45,dampingFraction:0.75) : .easeOut(duration:dockMotion=="fade" ? 0.18 : 0.3)}
    private var dockScreens:[NativeScreen] {[.map,.find,.voice].filter {$0 != .voice || store.enabled("walkie") || store.enabled("voiceNotes")}}
    private var activeIndex:Int {more ? dockScreens.count : dockScreens.firstIndex(of:screen) ?? dockScreens.count}
    private func select(_ screen:NativeScreen) {UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil);withAnimation(animation) {more=false;self.screen=screen}}
    var body:some View {
        NavigationStack {
            ZStack {palette.bg.ignoresSafeArea();content}
            .navigationTitle(screen == .map ? "Nosotros" : screen.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.navigationBarTrailing) {Button {settings=true} label: {Image(systemName:"gearshape")}.accessibilityLabel("Ajustes")}}
            .safeAreaInset(edge:.bottom,spacing:0) {dock}
            .overlay {if more {ZStack(alignment:.bottomTrailing) {Color.black.opacity(0.001).ignoresSafeArea().onTapGesture {withAnimation(animation) {more=false}};VStack(spacing:3) {ForEach([NativeScreen.history,.places,.photos],id:\.rawValue) {item in Button {select(item)} label:{Label(item.rawValue,systemImage:item.icon).frame(maxWidth:.infinity,alignment:.leading).padding(12).contentShape(Rectangle())}.foregroundStyle(screen==item ? palette.accent : .primary)};Button {more=false;profile=true} label:{Label("Perfil",systemImage:"person.crop.circle").frame(maxWidth:.infinity,alignment:.leading).padding(12)}}.padding(8).frame(width:238).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:25)).padding(.trailing,20).padding(.bottom,90).transition(.scale(scale:0.15,anchor:.bottomTrailing).combined(with:.opacity))}}}
        }.tint(palette.accent).preferredColorScheme(.dark)
        .sheet(isPresented:$settings) {NativeSettings(profile:false).presentationDetents([.large]).presentationDragIndicator(.visible)}
        .sheet(isPresented:$profile) {NativeSettings(profile:true).presentationDetents([.large]).presentationDragIndicator(.visible)}
        .alert("Nosotros",isPresented:Binding(get:{!store.error.isEmpty},set:{if !$0 {store.error=""}})) {Button("Aceptar") {store.error=""}} message:{Text(store.error)}
        .alert("Encontrar teléfono",isPresented:$store.ringing) {Button("Detener sonido") {location.stopRing()}} message:{Text("Se solicitó hacer sonar este iPhone desde una cuenta autorizada.")}
    }
    @ViewBuilder private var content:some View {switch screen {case .map:NativeMapScreen();case .find:NativeFindScreen();case .voice:NativeVoiceScreen();case .history:NativeHistoryScreen();case .places:NativePlacesScreen();case .photos:NativePhotosScreen()}}
    private var dock:some View {HStack(spacing:0) {ForEach(dockScreens,id:\.rawValue) {item in Button {select(item)} label:{VStack(spacing:3) {Image(systemName:item.icon).font(.system(size:18)).offset(y:screen==item && !more && dockStyle=="notch" ? -10 : 0);Text(item.rawValue).font(.caption2).lineLimit(1).minimumScaleFactor(0.8)}.frame(maxWidth:.infinity,minHeight:46)}.foregroundStyle(screen==item ? palette.accent : .secondary)}
        Button {UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil);withAnimation(animation) {more.toggle()}} label:{VStack(spacing:3) {Image(systemName:more ? "xmark" : "line.3.horizontal").font(.system(size:18)).offset(y:activeIndex==dockScreens.count && dockStyle=="notch" ? -10 : 0);Text(more ? "Cerrar" : [NativeScreen.history,.places,.photos].contains(screen) ? screen.rawValue : "Más").font(.caption2).lineLimit(1).minimumScaleFactor(0.8)}.frame(maxWidth:.infinity,minHeight:46)}.foregroundStyle(more || [NativeScreen.history,.places,.photos].contains(screen) ? palette.accent : .secondary).accessibilityLabel(more ? "Cerrar Más" : "Más opciones")
    }.padding(5).frame(maxWidth:320).background {NativeDockChrome(ratio:(CGFloat(activeIndex)+0.5)/CGFloat(dockScreens.count+1),style:dockStyle,accent:palette.accent).id(dockMotion=="fade" ? String(activeIndex) : "stable").transition(.opacity)}.padding(.horizontal,16).padding(.vertical,8)}
}
struct NativeMapScreen: View {
    @EnvironmentObject var store:NativeStore;@EnvironmentObject var location:NativeLocation
    @StateObject private var navigation=NativeNavigation()
    @State private var threeD=false
    @State private var satellite=false
    @State private var collapsed=false
    @State private var search=false
    var body:some View {ZStack(alignment:.bottom) {
        NativeMap(members:store.activeMembers,places:store.places,together:store.enabled("mapTogether"),threeD:threeD && store.enabled("map3d"),satellite:satellite,focus:navigation.focus,route:navigation.route?.route,onGesture:{collapsed=true}).ignoresSafeArea(edges:.top)
        VStack {HStack(spacing:8) {NativeAvatar(member:store.me);NativeAvatar(member:store.partner);Text(distance).font(.caption).padding(8).background(.ultraThinMaterial,in:Capsule());Spacer()}.padding(.horizontal,18)
            if let date=store.since {VStack(spacing:0) {Text("Juntos desde").font(.caption);Text("\(max(0,Calendar.current.dateComponents([.day],from:date,to:Date()).day ?? 0)) días").font(.title2.bold())}.padding(.horizontal,25).padding(.vertical,9).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:23)).overlay(RoundedRectangle(cornerRadius:23).stroke(.tint,lineWidth:2))}
            Spacer()
            HStack {Spacer();VStack(spacing:12) {Button {search=true} label:{Image(systemName:"arrow.triangle.turn.up.right.diamond")};Button {satellite.toggle()} label:{Image(systemName:"square.3.layers.3d")};Button {location.locateLocally();navigation.focus=location.current?.coordinate ?? store.me.flatMap {$0.hasLocation ? $0.coordinate : nil}} label:{Image(systemName:"location")};if store.enabled("map3d") {Button(threeD ? "2D" : "3D") {threeD.toggle()}}}.font(.title3).buttonStyle(.bordered).background(.ultraThinMaterial,in:Capsule())}.padding(.trailing,16)
            if let route=navigation.route {routePanel(route)} else {memberPanel}
        }.padding(.top,8)
    }.sheet(isPresented:$search) {NativeSearchSheet(navigation:navigation,origin:location.current?.coordinate ?? store.me.flatMap {$0.hasLocation ? $0.coordinate : nil})}
    .onChange(of:location.current) {navigation.follow($0)} }
    private var distance:String {
        guard let a=store.me,let b=store.partner,a.hasLocation,b.hasLocation,NativeStore.now-a.locationAt<120_000,NativeStore.now-b.locationAt<120_000,NativeStore.now-a.locationAt>=(-2000),NativeStore.now-b.locationAt>=(-2000) else{return "Ubicación por confirmar"}
        let d=CLLocation(latitude:a.lat,longitude:a.lng).distance(from:CLLocation(latitude:b.lat,longitude:b.lng))
        if d<=max(30,min(80,a.accuracy+b.accuracy)),a.accuracy>0,b.accuracy>0 {return "Juntos"}
        return d<1000 ? "\(Int(d)) m" : String(format:"%.1f km",d/1000)
    }
    private var memberPanel:some View {VStack(alignment:.leading,spacing:12) {Capsule().fill(Color.secondary.opacity(0.5)).frame(width:34,height:4).frame(maxWidth:.infinity)
        if let member=store.partner {HStack {NativeAvatar(member:member);VStack(alignment:.leading) {Text(member.name.isEmpty ? "Tu pareja" : member.name).font(.headline);Text(member.pausedUntil>NativeStore.now ? "Ubicación pausada" : member.place.isEmpty ? "Ubicación compartida" : "En \(member.place)").font(.caption).foregroundStyle(.secondary);if member.hasLocation {Text("Precisión ±\(Int(member.accuracy)) m · \(NativeDate.ago(member.locationAt))").font(.caption2).foregroundStyle(.secondary)}};Spacer();NativeBattery(member:member)}
            if let a=store.activity[member.id],a["sharing"] as? Bool==true,let at=a["updatedAt"] as? Timestamp,Date().timeIntervalSince(at.dateValue())<90,let label=a["label"] as? String {HStack(spacing:6) {if let text=a["icon"] as? String,let image=NativeImage.activityIcon(text) {Image(uiImage:image).resizable().scaledToFit().frame(width:18,height:18)};Text("Usando \(label)").font(.caption)}.padding(.horizontal,9).padding(.vertical,5).background(.thinMaterial,in:Capsule())}
            if let journey=store.journeys.first(where:{$0.id==member.id && ($0.data["expiresAt"] as? NSNumber)?.int64Value ?? 0 > NativeStore.now}) {Text("\(journey.data["state"] as? String=="arrived" ? "Llegó a" : "En camino a") \(journey.data["name"] as? String ?? "su destino")").font(.subheadline);if journey.data["state"] as? String != "arrived" {Text("Llegada estimada: \(NativeDate.text(journey.data["etaAt"]))").font(.caption).foregroundStyle(.secondary)}}
            if !collapsed {HStack {Label(String(format:"%.0f km/h",member.speed),systemImage:"speedometer");Spacer();Text(member.mode=="WALK" ? "A pie" : member.mode=="STILL" ? "Quieto" : member.mode=="UNKNOWN" ? "Sin clasificar" : "En movimiento")}.font(.subheadline).foregroundStyle(.secondary);Button("Ver su ubicación") {if member.hasLocation {navigation.focus=member.coordinate}}}
        } else {Text("Esperando a tu pareja").foregroundStyle(.secondary)}
    }.nativeGlass().padding(.horizontal,10).padding(.top,12).contentShape(Rectangle()).onTapGesture {withAnimation {collapsed.toggle()}}.gesture(DragGesture().onEnded {value in withAnimation {collapsed=value.translation.height>0}})}
    private func routePanel(_ route:NativeRoute)->some View {VStack(alignment:.leading,spacing:10) {let steps=route.route.steps.filter {!$0.instructions.isEmpty};if navigation.step<steps.count {Label(steps[navigation.step].instructions,systemImage:"arrow.triangle.turn.up.right.diamond.fill").font(.headline)};HStack {Text("\(route.minutes) min").bold();Spacer();Text(route.distance);Spacer();Text(Date().addingTimeInterval(route.route.expectedTravelTime),style:.time)};Text(route.name).font(.caption).foregroundStyle(.secondary);Button("Finalizar ruta",role:.destructive) {navigation.stop()}}.nativeGlass().padding(10)}
}
struct NativeSearchSheet:View {
    @ObservedObject var navigation:NativeNavigation;let origin:CLLocationCoordinate2D?;@Environment(\.dismiss) var dismiss
    var body:some View {NavigationStack {List {TextField("Dirección, barrio o lugar y ciudad",text:$navigation.query).onSubmit {Task {await navigation.lookup(near:origin)}};Button("Buscar") {Task {await navigation.lookup(near:origin)}};if navigation.searching {ProgressView()};if !navigation.message.isEmpty {Text(navigation.message).foregroundStyle(.secondary)};ForEach(Array(navigation.results.enumerated()),id:\.offset) {_,item in Button {Task {await navigation.navigate(to:item,from:origin);if navigation.route != nil {dismiss()}}} label:{VStack(alignment:.leading) {Text(item.name ?? "Lugar");Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)}}}.navigationTitle("Cómo llegar").toolbar {Button("Cerrar") {dismiss()}}}}
}
}
struct NativeFindScreen:View {
    @EnvironmentObject var store:NativeStore;@EnvironmentObject var location:NativeLocation
    @State private var own=false
    @State private var confirm=false
    private var member:NativeMember? {own ? store.me : store.partner}
    var body:some View {VStack {Picker("Teléfono",selection:$own) {Text("Tu pareja").tag(false);Text("Yo").tag(true)}.pickerStyle(.segmented).padding();NativeMap(members:member.map {[$0]} ?? [],places:[],together:false,threeD:false,satellite:false,focus:member.flatMap {$0.hasLocation ? $0.coordinate : nil}).clipShape(RoundedRectangle(cornerRadius:20));if let member {VStack(alignment:.leading,spacing:12) {HStack {NativeAvatar(member:member);Text(member.name).font(.headline);Spacer();NativeBattery(member:member)};Text(member.hasLocation ? "Última ubicación · \(NativeDate.ago(member.locationAt))" : "Sin ubicación disponible").font(.caption).foregroundStyle(.secondary);Button("Solicitar ubicación reciente") {store.perform {try await store.requestLocation(member)}};Button("Hacer sonar") {confirm=true}.buttonStyle(.borderedProminent).disabled(!member.find || !store.allowedFor("findPhone",member:member.id));Text("Requiere permiso previo y conexión. En iPhone, la app debe estar activa para recibir la orden; respeta el volumen del sistema.").font(.footnote).foregroundStyle(.secondary)}.nativeGlass()}}.padding(.horizontal,12).confirmationDialog("¿Hacer sonar ese teléfono?",isPresented:$confirm) {Button("Hacer sonar") {if let member {store.perform {try await store.ring(member)}}};Button("Cancelar",role:.cancel) {}}}
}
struct NativeVoiceScreen:View {
    @EnvironmentObject var store:NativeStore;@EnvironmentObject var voice:NativeVoice
    @Environment(\.scenePhase) private var phase
    @State private var mode=0
    @State private var held=false
    @State private var openMic=false
    @State private var options=false
    var body:some View {VStack(spacing:18) {Picker("Voz",selection:$mode) {Text("En directo").tag(0);Text("Notas de voz").tag(1)}.pickerStyle(.segmented)
        if mode==0 {direct} else {notes}
    }.padding(20).onDisappear {voice.release();held=false;openMic=false;voice.cancelNote()}.onChange(of:phase) {if $0 != .active {held=false;openMic=false}}.onChange(of:voice.talking) {if !$0 {openMic=false}}}
    private var direct:some View {
        GeometryReader {geometry in
            if store.enabled("walkie") {
                VStack(spacing:10) {
                    Toggle("Recepción",isOn:Binding(get:{voice.reception},set:{voice.setReception($0)})).nativeGlass()
                    Text(voice.status).font(.caption).foregroundStyle(voice.connected || voice.relayReady ? Color.accentColor : Color.secondary).lineLimit(2)
                    Spacer(minLength:0)
                    let size=max(96,min(208,geometry.size.height*0.42))
                    ZStack {
                        Circle().fill(Color.accentColor.opacity(0.08))
                        Circle().fill(Color.accentColor.opacity(voice.talking ? 1 : 0.75)).padding(14)
                        Image(systemName:voice.talking ? "waveform" : "mic.fill").font(.system(size:size*0.28)).foregroundStyle(Color.black.opacity(0.85))
                    }.frame(width:size,height:size).contentShape(Circle())
                    .gesture(DragGesture(minimumDistance:0).onChanged {_ in if !held {held=true;voice.press()}}.onEnded {_ in held=false;voice.release()})
                    .accessibilityLabel("Mantén pulsado para hablar").accessibilityAddTraits(.isButton)
                    .accessibilityAction {if voice.talking {voice.release()} else {voice.press()}}
                    Spacer(minLength:0)
                    Text("Mantén pulsado para hablar").font(.headline).minimumScaleFactor(0.8).lineLimit(1)
                    Button("Opciones de voz") {options=true}
                }
            } else {ContentUnavailableNative(icon:"mic.slash",title:"Walkie desactivado",detail:"El administrador puede habilitarlo desde Funciones.")}
        }.sheet(isPresented:$options) {
            NavigationStack {Form {
                Section("Micrófono") {Toggle("Micrófono abierto",isOn:$openMic).onChange(of:openMic) {if $0 {voice.press()} else {voice.release()}}}
                if store.enabled("walkieRelay") {Section("Conexión") {Toggle("Redes difíciles",isOn:Binding(get:{voice.relay},set:{voice.setRelay($0)}));Text("Actívalo en ambos teléfonos si la red bloquea el canal directo.").font(.footnote)}}
                Section {Button("Reconectar") {voice.reconnect()};Button("Probar altavoz") {voice.testSpeaker()}}
                Section {Text("Recepción en directo con la app abierta. Al salir se apaga el micrófono; iOS puede suspender la recepción en segundo plano.").font(.footnote).foregroundStyle(.secondary)}
            }.navigationTitle("Opciones de voz").toolbar {Button("Listo") {options=false}}}
        }
    }
    private var notes:some View {ScrollView {VStack(alignment:.leading,spacing:16) {if store.enabled("voiceNotes") {Button(voice.recordingNote ? "Enviar nota" : "Grabar nota de voz") {if voice.recordingNote {voice.finishNote()} else {voice.startNote()}}.buttonStyle(.borderedProminent);if voice.recordingNote {Label("Grabando · máximo 30 segundos",systemImage:"record.circle").foregroundStyle(.red);Button("Cancelar",role:.destructive) {voice.cancelNote()}}
        ForEach(voice.drafts) {draft in HStack {Label("Borrador · \(draft.duration/1000) s",systemImage:"clock");Spacer();Button("Reintentar") {Task {await voice.sendDraft(draft)}};Button("Descartar",role:.destructive) {voice.discard(draft)}}.nativeGlass()}
        ForEach(store.notes) {note in Button {voice.playNote(note)} label:{HStack {Image(systemName:"play.circle.fill").font(.title2);Text(note.data["uid"] as? String==store.uid ? "Tu nota de voz" : "Nota de tu pareja");Spacer();Text("\(((note.data["durationMs"] as? NSNumber)?.int64Value ?? 0)/1000) s").font(.caption)}}.nativeGlass()}
        if store.notes.isEmpty {Text("Aquí aparecerán sus notas de voz.").foregroundStyle(.secondary)}
    } else {ContentUnavailableNative(icon:"waveform.slash",title:"Notas desactivadas",detail:"Actívalas desde Administración → Funciones.")}}}}
}
struct ContentUnavailableNative:View {let icon:String;let title:String;let detail:String;var body:some View {VStack(spacing:14) {Image(systemName:icon).font(.largeTitle).foregroundStyle(.tint);Text(title).font(.headline);Text(detail).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)}.padding(28).frame(maxWidth:.infinity,maxHeight:.infinity)}}
enum NativeDate {
    static func text(_ value:Any?)->String {let n=(value as? NSNumber)?.doubleValue ?? (value as? Timestamp)?.dateValue().timeIntervalSince1970.mapMilliseconds ?? 0;guard n>0,n.isFinite,n<32_503_680_000_000 else{return "Sin fecha"};let f=DateFormatter();f.locale=Locale(identifier:"es_CO");f.dateFormat="d MMM, h:mm a";return f.string(from:Date(timeIntervalSince1970:n/1000))}
    static func ago(_ milliseconds:Int64)->String {guard milliseconds>0 else{return "sin lectura"};if milliseconds>NativeStore.now+2000 {return "hora por confirmar"};let seconds=max(0,(NativeStore.now-milliseconds)/1000);return seconds<60 ? "hace \(seconds) s" : seconds<3600 ? "hace \(seconds/60) min" : text(milliseconds)}
}
private extension Double {var mapMilliseconds:Double {self*1000}}
struct NativeHistoryScreen:View {
    @EnvironmentObject var store:NativeStore;@State private var section=0
    var body:some View {List {Picker("Historial",selection:$section) {Text("Lugares").tag(0);Text("Trayectos").tag(1);Text("Estancias").tag(2)}.pickerStyle(.segmented)
        let records=section==0 ? store.events.filter {["arrive","leave"].contains($0.data["type"] as? String ?? "")} : section==1 ? store.trips : store.visits
        if records.isEmpty {Text("Todavía no hay registros en esta sección.").foregroundStyle(.secondary)}
        ForEach(records) {r in VStack(alignment:.leading,spacing:5) {let who=store.activeMembers.first {$0.id==r.data["uid"] as? String}?.name ?? "Tu pareja"
            if section==0 {Text("\(who) \(r.data["type"] as? String=="arrive" ? "llegó a" : "salió de") \(r.data["placeName"] as? String ?? "un lugar")");Text(NativeDate.text(r.data["at"])).font(.caption).foregroundStyle(.secondary)}
            else if section==1 {NavigationLink {NativeTripDetail(record:r)} label:{Label("Ver ruta",systemImage:"map")};Text("\(who) · \(r.data["mode"] as? String ?? "Trayecto")");Text("\(r.data["from"] as? String ?? "Inicio") → \(r.data["to"] as? String ?? "Destino")").font(.subheadline);Text("\(NativeDate.text(r.data["start"])) · \(Int((r.data["distanceM"] as? NSNumber)?.doubleValue ?? 0)) m").font(.caption).foregroundStyle(.secondary)}
            else {Text(r.data["placeName"] as? String ?? "Lugar");Text("\(who) · \(NativeDate.text(r.data["start"]))").font(.caption).foregroundStyle(.secondary)}
        }}
    }.scrollContentBackground(.hidden)}
}
struct NativePlacesScreen:View {
    @EnvironmentObject var store:NativeStore;@State private var editing:NativePlace?;@State private var show=false
    @State private var destination:NativePlace?
    var body:some View {List {Button {editing=nil;show=true} label:{Label("Agregar lugar",systemImage:"plus.circle.fill")};ForEach(store.places) {place in VStack(alignment:.leading,spacing:7) {Text(place.title).font(.headline);Text("Radio \(Int(place.radius)) m").font(.caption).foregroundStyle(.secondary);HStack {Button("Cómo llegar") {destination=place};if place.owner==store.uid || store.isAdmin {Button("Editar") {editing=place;show=true}}}}.swipeActions {if place.owner==store.uid || store.isAdmin {Button("Eliminar",role:.destructive) {store.perform {try await store.deletePlace(place)}}}}}}.scrollContentBackground(.hidden).sheet(isPresented:$show) {NativePlaceEditor(place:editing)}.sheet(item:$destination) {NativeDestinationScreen(place:$0)}}
}
struct NativePlaceEditor:View {
    @EnvironmentObject var store:NativeStore;@EnvironmentObject var location:NativeLocation;@Environment(\.dismiss) var dismiss
    let place:NativePlace?
    @State private var address=""
    @State private var city=""
    @State private var name=""
    @State private var radius=100.0
    @State private var point:CLLocationCoordinate2D?
    @StateObject private var search=NativeNavigation()
    @State private var results=false
    var body:some View {NavigationStack {ScrollView {VStack(alignment:.leading,spacing:16) {TextField("Dirección exacta",text:$address).textFieldStyle(.roundedBorder).onChange(of:address) {_ in point=nil};TextField("Ciudad",text:$city).textFieldStyle(.roundedBorder).onChange(of:city) {_ in point=nil};TextField("Nombre opcional",text:$name).textFieldStyle(.roundedBorder);Button("Buscar dirección") {Task {search.query="\(address), \(city)";await search.lookup(near:location.current?.coordinate);results=true}};if search.searching {ProgressView()};if results {ForEach(Array(search.results.enumerated()),id:\.offset) {_,item in Button(item.placemark.title ?? item.name ?? "Lugar") {point=item.placemark.coordinate;results=false}};if !search.message.isEmpty {Text(search.message).font(.footnote)}}
        NativeMap(members:[],places:point.map {coordinate in [pin(coordinate)]} ?? [],together:false,threeD:false,satellite:false,focus:point ?? location.current?.coordinate,pick:true,onPick:{point=$0}).frame(height:260).clipShape(RoundedRectangle(cornerRadius:20));Text("Mantén pulsado el mapa para confirmar o ajustar el punto. Editar la dirección exige confirmarlo de nuevo.").font(.footnote).foregroundStyle(.secondary)
        Slider(value:$radius,in:50...1000,step:25);Text("Radio: \(Int(radius)) m");Button("Guardar lugar") {guard let point else{return};store.perform {try await store.savePlace(place,address:address,city:city,name:name,coordinate:point,radius:radius);dismiss()}}.buttonStyle(.borderedProminent).disabled(point==nil || (address.isEmpty && name.isEmpty) || address.count>200 || city.count>80 || store.busy)
    }.padding(20)}.navigationTitle(place==nil ? "Nuevo lugar" : "Editar lugar").toolbar {Button("Cancelar") {dismiss()}}.onAppear {address=place?.address ?? "";city=place?.city ?? "";name=place?.name ?? "";radius=place?.radius ?? 100;if let place {point=place.coordinate}}}}
    private func pin(_ coordinate:CLLocationCoordinate2D)->NativePlace {var p=place ?? NativePlaceDraft.make();p.lat=coordinate.latitude;p.lng=coordinate.longitude;p.address=address;p.city=city;p.name=name.isEmpty ? "Punto seleccionado" : name;return p}
}
// A draft marker is not a user or a stored location. It is created only after an explicit map selection.
private enum NativePlaceDraft {static func make()->NativePlace {NativePlace(id:"draft",owner:"",address:"",city:"",name:"",lat:0,lng:0,radius:100)}}
