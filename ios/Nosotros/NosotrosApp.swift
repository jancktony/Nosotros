import SwiftUI
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore

@main
@MainActor
struct NosotrosApp: App {
    @StateObject private var store:NativeStore
    @StateObject private var location=NativeLocation()
    @StateObject private var voice=NativeVoice()
    @Environment(\.scenePhase) private var phase
    init() {
        FirebaseApp.configure()
        let settings=FirestoreSettings();settings.cacheSettings=MemoryCacheSettings();Firestore.firestore().settings=settings
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--native-smoke") {
            Auth.auth().useEmulator(withHost:"127.0.0.1",port:9099)
            Firestore.firestore().useEmulator(withHost:"127.0.0.1",port:8080)
            try? Auth.auth().signOut()
        }
        #endif
        _store=StateObject(wrappedValue:NativeStore())
    }
    var body:some Scene {WindowGroup {
        ZStack {
            Group {if store.user != nil {if !store.ready {ProgressView("Recuperando tu pareja…")} else if store.pairID != nil {NativeShell()} else {NativePairing()}} else {NativeLogin()}}
                .environmentObject(store).environmentObject(location).environmentObject(voice)
            if phase == .inactive {Color.black.ignoresSafeArea();Label("Tu espacio privado",systemImage:"lock.fill").foregroundStyle(.white)}
        }.preferredColorScheme(.dark).tint(NativePalette.named(UserDefaults.standard.string(forKey:"native-theme") ?? "Rosa original").accent)
        .onAppear {
            store.onSessionLost={location.stop();voice.stop()}
            store.onPairChanged={location.connect(store);voice.configure(store)}
            store.onRemoteEvent={location.notify($0)}
            store.onRemoteRing={voice.release();location.ring()}
            if store.pairID != nil {location.connect(store);voice.configure(store)}
        }
        .onChange(of:phase) {value in location.phase(value == .active);voice.phase(value == .active)}
        .alert("Nosotros",isPresented:Binding(get:{!store.error.isEmpty && store.user==nil},set:{if !$0 {store.error=""}})) {Button("Aceptar") {store.error=""}} message:{Text(store.error)}
    }}
}
