# Nosotros nativo para iPhone

SwiftUI, Firebase Auth/Firestore, MapKit/CoreLocation, AVFoundation y WebRTC. No incluye WebKit ni carga el panel web como interfaz. Reutiliza los datos, reglas privadas, temas aprobados y contratos de Android.

Incluye acceso por las dos cuentas verificadas, vinculación, mapa/3D, búsqueda y rutas, lugares con dirección y confirmación de pin, historial compartido, galería y envío de fotos, perfil, fecha de pareja, ajustes, administración de flags/solicitudes, ubicación voluntaria/geocercas, comandos Encontrar con consentimiento, notas AAC y walkie AMR-NB interoperable mediante el protocolo Android existente (canal directo y relay opcional). Los permisos y flags se aplican a los servicios, además de a las pantallas.

## Permisos y límites de plataforma

La ubicación está desactivada en un iPhone nuevo hasta que su persona la active. El segundo plano sostenido requiere permiso Siempre. El micrófono se abre solo al hablar o grabar; salir de la app o una interrupción lo cierran. La recepción de voz y los comandos remotos requieren la app activa: iOS no permite prometer activación instantánea arbitraria sin infraestructura Apple de push/PTT y firma con capacidades adecuadas. No se simula el acceso a otras apps, widgets Samsung ni instalación silenciosa. Los avisos de la pareja solo se muestran cuando el sistema permite recibir y ejecutar la app.

La prueba y liberación de APK se mantienen en Android, que comprueba la APK instalada. El cliente iOS escribe `iosVersion`, nunca suplanta `appVersion` Android para aprobar pruebas. No se marca una candidata como probada ni se libera por el dueño.

## Compilación

Cada candidata Android llama al workflow iOS de la misma revisión. CI prepara la configuración cliente del proyecto Firebase autorizado (crea o recupera la app con bundle `com.jancktony.nosotros.ios`), sin incluir cuentas de servicio en el paquete. Requiere que la credencial existente de CI pueda gestionar clientes del proyecto. Solo el plist cliente ordinario entra en la app.

Dependencias fijadas: Firebase 11.6.0; WebRTC 125.0.0; opencore-amr 0.1.3, commit `958395d13773834ac044c1a707cf7d2cdc3f8dc1`, con sus licencias incluidas en recursos. Codec AMR-NB a 8 kHz/MR795 y paquetes iguales a Android; AAC para notas, 30 s/150000 bytes como máximo.

CI ejecuta pruebas Swift de contratos y prueba real de codificación/decodificación AMR, compila con Xcode para arm64 y verifica versión/ZIP. Genera un IPA real **sin firma ni perfil de aprovisionamiento**, que necesita una identidad válida para instalarse. Scarlet no sustituye esa firma ni garantiza duración indefinida. No se contrató Apple Developer ni otro servicio. Las pruebas físicas entre Android/iPhone deben distinguirse de estas verificaciones automáticas.
