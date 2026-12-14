import SwiftUI
import PhotosUI
import FirebaseFirestore
import MapKit

struct NativePhotosScreen:View {
    @EnvironmentObject var store:NativeStore
    @State private var selection:PhotosPickerItem?
    @State private var caption=""
    @State private var photo:NativeRecord?
    @State private var favorites=Set<String>()
    @State private var favoritesOnly=false
    private var favoriteKey:String {"photo-favorites-\(store.uid)-\(store.pairID ?? "")"}
    private var visible:[NativeRecord] {store.photos.filter {!store.enabled("photoFavorites") || !favoritesOnly || favorites.contains($0.id)}}
    private func favorite(_ photo:NativeRecord) {if favorites.contains(photo.id) {favorites.remove(photo.id)} else {favorites.insert(photo.id)};UserDefaults.standard.set(Array(favorites),forKey:favoriteKey)}
    var body:some View {
        ScrollView {VStack(alignment:.leading,spacing:18) {
            TextField("Texto para el recuerdo",text:$caption).textFieldStyle(.roundedBorder)
            PhotosPicker(selection:$selection,matching:.images) {Label("Agregar foto",systemImage:"photo.badge.plus")}.buttonStyle(.borderedProminent).disabled(store.busy)
            if store.enabled("photoFavorites") {Toggle("Solo favoritos",isOn:$favoritesOnly)}
            if visible.isEmpty {ContentUnavailableNative(icon:"photo.on.rectangle",title:favoritesOnly ? "Tus favoritos" : "Sus recuerdos",detail:"Las fotos compartidas aparecerán aquí.")}
            LazyVGrid(columns:[GridItem(.adaptive(minimum:130),spacing:10)],spacing:10) {ForEach(visible) {tile($0)}}
        }.padding(18)}
        .sheet(item:$photo) {NativePhotoViewer(photo:$0)}
        .onAppear {favorites=Set(UserDefaults.standard.stringArray(forKey:favoriteKey) ?? [])}
        .onChange(of:selection) {value in guard let value else{return};store.perform {defer {selection=nil};guard let data=try await value.loadTransferable(type:Data.self),let full=NativeImage.compress(data,pixels:1600,limit:750000),let thumb=NativeImage.compress(data,pixels:240,limit:70000) else{store.error="La imagen es demasiado grande o no es compatible.";return};try await store.uploadPhoto(full:full,thumb:thumb,caption:caption);caption=""}}
    }
    private func tile(_ record:NativeRecord)->some View {
        VStack(alignment:.leading,spacing:6) {
            Button {photo=record} label:{VStack(alignment:.leading) {
                if let data=record.data["thumb"] as? Data,let image=NativeImage.thumbnail(data,pixels:300) {Image(uiImage:image).resizable().scaledToFill().frame(height:150).clipped().clipShape(RoundedRectangle(cornerRadius:16))}
                Text(record.data["caption"] as? String ?? "Foto").font(.caption).lineLimit(2)
                Text(NativeDate.text(record.data["at"])).font(.caption2).foregroundStyle(.secondary)
            }}
            if store.enabled("photoFavorites") {Button {favorite(record)} label:{Label(favorites.contains(record.id) ? "Favorito" : "Guardar",systemImage:favorites.contains(record.id) ? "heart.fill" : "heart").font(.caption)}}
        }
    }
}
struct NativePhotoViewer:View {
    @EnvironmentObject var store:NativeStore;@Environment(\.dismiss) var dismiss;let photo:NativeRecord
    @State private var image:UIImage?;@State private var loading=true;@State private var confirm=false
    var body:some View {NavigationStack {VStack {if let image {Image(uiImage:image).resizable().scaledToFit()} else if loading {ProgressView()} else {Text("No se pudo cargar la foto.")};Text(photo.data["caption"] as? String ?? "").padding()}.navigationTitle("Recuerdo").toolbar {ToolbarItem(placement:.cancellationAction) {Button("Cerrar") {dismiss()}};if store.isAdmin || photo.data["uid"] as? String==store.uid {ToolbarItem(placement:.destructiveAction) {Button(role:.destructive) {confirm=true} label:{Image(systemName:"trash")}}}}.task {do {if let data=try await store.fullPhoto(photo),data.count<=1_000_000 {image=NativeImage.thumbnail(data,pixels:1600)}} catch {store.fail(error)};loading=false}.confirmationDialog("¿Eliminar esta foto?",isPresented:$confirm) {Button("Eliminar",role:.destructive) {store.perform {try await store.deletePhoto(photo);dismiss()}}}}
}
}
struct NativeSettings:View {
    @EnvironmentObject var store:NativeStore
    @EnvironmentObject var location:NativeLocation
    @Environment(\.dismiss) private var dismiss
    @AppStorage("native-theme") private var theme="Rosa original"
    @AppStorage("native-dock-style") private var dockStyle="wave"
    @AppStorage("native-dock-motion") private var dockMotion="slide"
    let profile:Bool
    @State private var name=""
    @State private var photo:PhotosPickerItem?
    @State private var confirm=false
    @State private var since=Date()
    @State private var vehicle="VEHICLE"
    var body:some View {
        NavigationStack {
            Form {
                if profile {profileSection}
                else {generalSection;relationshipSection;locationSection;notificationSection;capabilitySection;adminSection;accountSection}
            }
            .scrollContentBackground(.hidden)
            .background(NativePalette.named(theme).bg)
            .navigationTitle(profile ? "Perfil" : "Ajustes")
            .toolbar {Button("Listo") {dismiss()}}
            .onAppear {name=store.me?.name ?? "";since=store.since ?? Date();vehicle=UserDefaults.standard.string(forKey:"vehicle-\(store.uid)") ?? "VEHICLE"}
            .confirmationDialog("¿Cerrar tu sesión?",isPresented:$confirm) {Button("Cerrar sesión",role:.destructive) {store.signOut();dismiss()}}
        }
    }
    private var generalSection:some View {
        Section("General") {
            Picker("Tema",selection:$theme) {ForEach(NativePalette.names,id:\.self) {Text($0).tag($0)}}
            Picker("Barra de navegación",selection:$dockStyle) {Text("Onda").tag("wave");Text("Foco").tag("spotlight");Text("Muesca").tag("notch")}
            Picker("Movimiento",selection:$dockMotion) {Text("Deslizamiento").tag("slide");Text("Resorte").tag("spring");Text("Fundido").tag("fade");Text("Sin animación").tag("none")}
            Text("Versión \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") · iPhone nativo").font(.footnote)
            Link("Buscar actualizaciones de iPhone",destination:URL(string:"https://github.com/jancktony/Nosotros/releases")!)
            Text("Instalar una actualización de iPhone requiere una firma válida. iOS no permite instalarla silenciosamente.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private var relationshipSection:some View {
        Section("Perfil") {
            NavigationLink("Tu foto y nombre") {Form {profileSection}.navigationTitle("Perfil")}
            if let since=store.since {Text("Juntos desde \(since.formatted(date:.long,time:.omitted))")}
            DatePicker("Nuestra fecha",selection:$since,in:...Date(),displayedComponents:.date)
            Button("Guardar fecha") {store.perform {try await store.root?.updateData(["since":Int64(since.timeIntervalSince1970*1000)])}}
        }
    }
    private var locationSection:some View {
        Section("Ubicación") {
            Toggle("Compartir mi ubicación",isOn:Binding(get:{location.sharing},set:{location.setSharing($0)}))
            Text(location.status).font(.footnote).foregroundStyle(.secondary)
            Button("Permitir ubicación en segundo plano") {location.requestBackground()}
            Text("iPhone requiere permiso Siempre para compartir de forma sostenida en segundo plano. Puedes retirarlo desde Ajustes del sistema.").font(.footnote).foregroundStyle(.secondary)
            Button("Abrir ajustes del iPhone") {UIApplication.shared.open(URL(string:UIApplication.openSettingsURLString)!)}
        }
    }
    private var notificationSection:some View {
        Section("Notificaciones y Encontrar") {
            Button("Permitir avisos de llegadas y salidas") {location.requestNotifications()}
            if store.enabled("findPhone") {Toggle("Permitir hacer sonar este iPhone",isOn:Binding(get:{location.canRing},set:{location.setRingConsent($0)}))}
            Text("Los avisos de tu pareja y las órdenes remotas necesitan que iOS permita ejecutar la app. No hay notificaciones persistentes de servicio.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private var capabilitySection:some View {
        Section("Actividad y widgets") {
            Text("iOS no permite a esta app leer libremente qué aplicación estás usando. La actividad Android que tu pareja decidió compartir sí puede aparecer en el mapa.").font(.footnote)
            Text("Los widgets de iPhone todavía no están incluidos en esta candidata. Los widgets Samsung continúan en Android.").font(.footnote)
        }
    }
    @ViewBuilder private var adminSection:some View {
        if store.isAdmin {Section("Administración") {
            NavigationLink("Funciones y solicitudes") {NativeAdminScreen()}
            Text("\(store.pair["creatorBrand"] as? String ?? "Jancktony Murgas") · Creador de Nosotros").font(.footnote)
        }}
    }
    private var accountSection:some View {
        Section("Cuenta") {Text(store.user?.email ?? "");Text("Código de vinculación: \(store.pair["code"] as? String ?? "—")");Button("Cerrar sesión",role:.destructive) {confirm=true}}
    }
    private var profileSection:some View {
        Section("Tu perfil") {
            HStack {NativeAvatar(member:store.me,size:70);if store.enabled("profilePhoto") {PhotosPicker(selection:$photo,matching:.images) {Text("Cambiar foto")}}}
            TextField("Tu nombre",text:$name)
            Picker("Vehículo habitual",selection:$vehicle) {Text("Sin especificar").tag("VEHICLE");Text("Carro").tag("CAR");Text("Moto").tag("MOTO");Text("Bus").tag("BUS")}.onChange(of:vehicle) {UserDefaults.standard.set($0,forKey:"vehicle-\(store.uid)")}
            Button("Guardar nombre") {let value=name.trimmingCharacters(in:.whitespacesAndNewlines);guard !value.isEmpty,value.count<=60 else{store.error="Escribe un nombre de hasta 60 caracteres.";return};store.perform {try await store.updateMe(["name":value])}}
        }.onChange(of:photo) {value in guard let value else{return};store.perform {defer {photo=nil};guard let bytes=try await value.loadTransferable(type:Data.self),let image=NativeImage.compress(bytes,pixels:160,limit:65000) else{store.error="No se pudo preparar la foto.";return};try await store.updateMe(["avatar":image.base64EncodedString()])}}
    }
}
struct NativeAdminScreen:View {
    @EnvironmentObject var store:NativeStore;@State private var request=""
    var body:some View {Form {if store.isAdmin {Section("Activar, probar y liberar funciones") {ForEach(NativeFeature.all) {feature in Picker(feature.title,selection:Binding(get:{store.flags[feature.id] ?? defaultMode(feature.id)},set:{value in store.perform {try await store.setFlag(feature.id,value)}})) {Text("Apagada").tag("off");Text("Solo yo").tag("admin");Text("Ambos").tag("all")}}}
        Section("Versiones") {Text("Liberada para tu pareja: \(store.pair["relVersion"] as? String ?? "Sin versión")");Text("En prueba: \(store.pair["testVersion"] as? String ?? "Sin versión")");ForEach(store.releases.sorted {($0.data["publishedAt"] as? NSNumber)?.int64Value ?? 0 > ($1.data["publishedAt"] as? NSNumber)?.int64Value ?? 0}) {release in HStack {Text(release.id);Spacer();Text(release.data["ready"] as? Bool==true ? "Preparada" : "Pendiente").font(.caption).foregroundStyle(.secondary)}};Text("La prueba y liberación de APK se hacen desde Administración en Android, donde se comprueba qué APK instalaste. Un iPhone no puede aprobar una prueba de Android por ti.").font(.footnote).foregroundStyle(.secondary)}
        Section("Pedir una mejora") {TextEditor(text:$request).frame(minHeight:90);Button("Guardar solicitud") {store.perform {try await store.requestImprovement(request);request=""}}.disabled(request.isEmpty || request.count>2000)}
        Section("Solicitudes") {ForEach(store.requests) {item in VStack(alignment:.leading) {Text(item.data["text"] as? String ?? "");Text(item.data["state"] as? String ?? "received").font(.caption).foregroundStyle(.secondary)}}}
    } else {Text("Este panel es exclusivo del dueño.")}}.navigationTitle("Administración")}
    private func defaultMode(_ key:String)->String {if ["walkie","voiceNotes","walkieRelay","findPhone","appPresence","sleepStatus","mapPlaces","mapGlobe"].contains(key) {return "off"};return ["sharedTrips","batteryAlerts","photoFavorites","mapTogether"].contains(key) ? "admin" : "all"}
}
