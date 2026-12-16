# iPhone nativo basado en Android

Autorización: «hazlo ya la app de android esta asi que basate en eso». Se reutilizan los contratos y el diseño ya aprobados; no se introduce un rediseño ni se solicita otra aprobación de trámite.

## Contrato

Sustituir WKWebView por SwiftUI, Firebase Auth/Firestore, MapKit/CoreLocation y AVFoundation/WebRTC. Misma pareja, dos correos verificados, autorización y flags del servidor. Sin cuenta de servicio en el binario. Mantener temas, navegación compacta/Más, perfiles, lugares con dirección y pin, historial, galería, ajustes y administración por rol. Consentimiento propio para ubicación, micrófono, fotos y sonido remoto.

Walkie interoperable: mismo canal `walkie-amrnb-v1`, paquetes big endian y AMR-NB a 8 kHz/MR795; señalización/ICE y relay existentes. Notas AAC de hasta 30 s/150000 bytes. No cambiar el protocolo Android ni ampliar reglas para facilitar el cliente iOS. La recepción en segundo plano no se promete sin infraestructura Apple de activación remota; la aplicación muestra este límite y respeta interrupciones/cierre de sesión.

## Implementación

1. SDK Firebase y configuración iOS legítima del proyecto, creada/obtenida en CI sin exponer credenciales de servidor.
2. Sesión verificada, recuperación de pareja y listeners acotados y retirados al salir o perder autorización.
3. Mapa, ubicación voluntaria y geocercas, rutas paso a paso, lugares/historial.
4. Fotos, perfil, administración y comandos Encontrar con consentimiento.
5. Micrófono nativo, codec AMR y WebRTC/relay compatibles y notas AAC.
6. Compilar IPA real arm64 y APK de la misma candidata; pruebas de contratos y codec y pruebas Android/reglas existentes.

## Límites reales

iOS no permite leer libremente la app que otra persona está usando, instalar actualizaciones silenciosamente ni simular permisos de Apple. No se fabrican esos datos ni se conservan botones que prometan hacerlo. El IPA seguirá necesitando firma válida para instalarse. No activar pagos, Blaze o servicios nuevos. Pruebas físicas entre ambos teléfonos separadas de compilación/pruebas automáticas. No publicar a Kelin ni aprobar por el dueño.

## Verificación

Pruebas de correos/roles, coordenadas/antigüedad GPS, nombres de lugares, paquetes/bundles AMR (incluyendo corruptos y sobredimensionados), versiones y revocación de sesión. Codec encode/decode y compilación Xcode; reglas y protocolos Android sin cambios. Eliminar WebKit del target. Registrar las capacidades y limitaciones comprobadas en la documentación y candidata.
