# IPA y APK siempre juntos

Petición de Jancktony: preparar ahora el IPA y generarlo siempre junto a Android. La versión actual sigue siendo 1.17.3, código 38; este cambio afecta únicamente a la compilación y documentación.

`release.yml` llama a `ios.yml` como workflow reutilizable de la misma revisión. El trabajo Android depende de su éxito, también en ramas de candidatas y ejecuciones manuales. Se elimina el disparador iOS independiente para evitar duplicaciones; la compilación manual iOS se conserva. Ambos artefactos permanecen en el mismo borrador privado. La regla queda en AGENTS.md y no modifica pruebas o liberaciones del dueño a Kelin.

Validación de `5bbf36b659d70ec0d2d842cb88c4394e8d64bb98`:

- Ejecución conjunta `49211987847`: correctos «Preparar IPA de la misma revisión / ios» y «android». La APK existente se conserva.
- Seguridad, Android y reglas/web `49212018114`: correcto.
- IPA descargado de la candidata: SHA-256, ZIP, versión 1.17.3 y código 38 verificados; sin perfil ni firma de distribución. El workflow comprueba el binario arm64 con Xcode en macOS.
- PR 32 integrada mediante `15f54b55b8eda217b6433f8e2de4bd14342c8ef9`.

Candidata: https://github.com/jancktony/Nosotros/releases/tag/untagged-e17b65946b947b57ec8f

El IPA sigue siendo el compañero del panel web privado y necesita firma válida para instalarse; no supone paridad con las funciones nativas Android. No se compraron servicios ni se liberó a Kelin.
