# Plan de corrección — Play.py

Plan de trabajo posterior a la ejecución y documentación de los Labs 1–4
(`lab/HALLAZGOS-Y-REPLICACION.md`, `lab/out/evidence/RESUMEN.md`).

- Commit base analizado: `38bd2e33aadbabc49a0ea9c507f2b6bef2f23b0e`
- Entorno de referencia validado: Flutter **3.50.4** (Dart 3.14.4), AGP **9.3.1**,
  Gradle 9.5.0, JDK 17+, Android SDK Platforms 35/36/37, Build-Tools 36.0.0.
- Estado tras Fases 1–2 (2026-12-25): Fase 1 aplicada en la rama `fix/build-flutter-3.50.4`
  con el commit `dcc12b3` (`fix(android): compilar con Flutter 3.50.4`); Fase 2
  (revalidación de Labs 1–4 desde la build del repo) y documentación del laboratorio
  completadas, incluido `README.md` raíz.
- Estado tras Fase 3.4 (2026-12-25): mejoras de scripts del laboratorio aplicadas y
  probadas (`inject-queue.ps1` crea `<map />` y `files/` si faltan; `cleanup.ps1`
  `-PreserveEvidence`). Firma release diferida por decisión del usuario: la app sigue
  en pruebas y no se ha publicado.
- Estado tras Fase 3.1 (2026-12-25): `AudioService` restringido con
  `android:exported="false"` en el commit `2b1eb0b`; Lab 1b OK (el PoC recibe
  `onConnectionFailed`, sin regresión de reproducción, notificación ni controles del
  sistema). `MediaButtonReceiver` se dejó `exported="true"` según `audio_service
  0.18.19` (luego endurecido en Fase 3.6).
- Estado tras Fase 3.2 (2026-12-25): portada gigante acotada con
  `artDownscaleWidth/Height = 512` en `JustAudioBackground.init`; el perfilado en
  emulador confirmó que el pico venía de `audio_service` al decodificar el APIC
  6000×6000 completo (no de `Image.file`/`cacheWidth`). §6.2 completado; quedan §6.3
  (keystore antes de distribuir) y §6.5 (deuda técnica).
- Estado tras Fase 3.5 (2026-12-26): §6.5 verificado sin advertencia de KGP en
  `flutter build apk --debug`. Validación iOS: solo revisión estática (sin
  macOS/Xcode). `_elegirCarpetaInteligente` ya no usa `getDirectoryPath()`
  (deprecado): en iOS usa `pickDirectory()` → `file://` y conserva escaneo +
  respaldo; en Android se sustituyó el tree URI SAF por el canal nativo
  `musica_app/dir` (`MainActivity.kt`) que abre `ACTION_OPEN_DOCUMENT_TREE`, resuelve
  la carpeta a ruta local y escanea con `Directory.list(recursive)` +
  `READ_MEDIA_AUDIO`, con respaldo a `_seleccionarArchivos()`. Validado en emulador
  API 35 (carpeta local con 2 MP3: cola, caché, reproducción y restauración OK).
- Estado tras Fase 3.6 (2026-12-26): `MediaButtonReceiver` pasa a
  `android:exported="false"` (Lab 1c). Emulador API 35 con PoC extendido (UID 10209):
  línea base temporal `exported="true"` pausaba la reproducción (`MEDIA_BUTTON(PAUSE)`)
  y detenía/eliminaba notificación (`ACTION_NOTIFICATION_DELETE`); con `exported="false"`
  ambos broadcasts quedan `SKIPPED ... exported=false` / `Permission Denial ... not
  exported`, reproducción y notificación intactas. Regresión OK (teclas, `cmd
  media_session dispatch`, acciones Pausa/Play de notificación, Lab 1b). Pendiente:
  `deleteIntent` desde UI y audífonos/Bluetooth en dispositivo físico.

---

## 1. Objetivo y criterios de éxito

**Objetivo principal:** que el repositorio compile `debug` y `release` sin copias
temporales, sin parches a plugins y sin `dependency_overrides`, y que los Labs 1–4
se puedan repetir desde esa build oficial del repo.

**Criterios de éxito (Definition of Done)**

1. `flutter analyze` sin errores ni advertencias nuevas.
2. `flutter pub get` resuelve con el `pubspec.yaml`/`pubspec.lock` actualizados.
3. `flutter build apk --debug` y `flutter build apk --release` terminan OK desde el repo.
4. Prueba manual en emulador/dispositivo propio:
   - abrir la app, elegir carpeta y seleccionar archivos con el selector nativo;
   - reproducir/pausar, persistir cola y reabrir la app.
5. Labs 1–4 repetidos con la build del repo (no con la copia temporal) y con
   evidencia actualizada.
6. `git status` solo con los archivos previstos; sin artefactos ni secretos versionados.
7. Las correcciones de seguridad/rendimiento de la Fase 3 acordadas y validas
   (o explícitamente pospuestas).

**Fuera de alcance de la Fase 1:** cambiar `targetSdk`, cambiar la firma de release,
tocar datos persistidos/formatos de caché, reescribir la UI o el flujo de
selección de carpetas.

---

## 2. Hallazgos a corregir y prioridad

| # | Hallazgo | Severidad | Fase | Corrección propuesta |
|---|---|---|---|---|
| 1 | El repo no compila con Flutter 3.50.4: `compileSdk` 36 < 37 que exige `permission_handler_android 14.2.1` | **Alto** (bloquea todo) | 1 | `compileSdk = 37` explícito en `android/app/build.gradle.kts` |
| 2 | `file_picker 8.3.7` compila contra SDK 34; su dependencia `flutter_plugin_android_lifecycle 2.0.35` exige 36+ | **Alto** (bloquea build) | 1 | Actualizar `file_picker` a `13.6.3` y adaptar las 2 llamadas en `lib/main.dart` |
| 3 | `audio_session 0.2.4` no aplica KGP con AGP ≥ 9 porque asume Kotlin integrado, pero `gradle.properties` tiene `android.builtInKotlin=false` | **Alto** (bloquea build) | 1 | Workaround Gradle puntual para `:audio_session` (ver §4.3) |
| 4 | `AudioService` y `MediaButtonReceiver` exportados (`android:exported="true"`) permiten que otra app controle la reproducción | **Medio** | 3 | Mitigado en Fase 3.1: `AudioService` a `exported="false"` (Lab 1b OK); Fase 3.6: `MediaButtonReceiver` también a `exported="false"` (Lab 1c preliminar, ver §6.1) |
| 5 | Portada 6000×6000 sube ~+222 MiB de PSS en la lista | **Medio** (crash en equipos con poca RAM) | 3 | Mitigado en Fase 3.2: `artDownscaleWidth/Height = 512` en `JustAudioBackground.init` (el pico era `audio_service` decodificando el APIC completo); validar/guardar miniatura queda como deuda residual |
| 6 | El build release se firma con la clave debug (`signingConfig = debug`) | **Alto** (distribución) | 3 | Keystore propio fuera del repo + configuración por propiedades/CI |
| 7 | Herramientas del laboratorio: bootstrap de prefs, `-CleanLocal` borra evidencia, falta de fallback documentado sin `ffmpeg` | **Bajo** | 3 | Mejoras a scripts y README del lab |
| 8 | Deuda futura: plugins que aún aplican KGP (`jni`, `jni_flutter`, `flutter_plugin_android_lifecycle`) | **Bajo/Medio** | 3 | No activar `android.builtInKotlin=true` hasta que migren; seguimiento |

> Nota de causa raíz (verificada en el código de Flutter 3.50.4 y de los plugins):
> con `android.builtInKotlin=false`, Flutter intenta aplicar KGP automáticamente a
> los subproyectos que no declaran KGP. `audio_session 0.2.4` **menciona** KGP en su
> `build.gradle.kts` dentro de una condición que solo se cumple si AGP < 9; Flutter
> asume que ya está aplicado y no lo aplica, y con AGP 9.3.1 la condición tampoco se
> cumple. Por eso no hay compilación Kotlin en ese módulo.

---

## 3. Decisiones a confirmar antes de implementar

1. **Actualizar `file_picker` a `13.6.3`** (recomendado) implica aceptar el salto de
   major 8 → 13 y adaptar `_seleccionarArchivos` / `_elegirCarpetaInteligente`.
   Alternativa: forzar `flutter_plugin_android_lifecycle` a una versión anterior con
   `dependency_overrides` para no tocar Dart; **no recomendada** (deuda y riesgo de
   incompatibilidad).
2. **`audio_session`**: usar workaround Gradle para `:audio_session` (recomendado)
   frente a pinear `0.2.3` (aplica KGP 2.1.10 sin condición; riesgo con Gradle 9.5)
   o mantener un fork local (último recurso).
3. **Alcance/orden**: recomiendo entregar Fase 1 + Fase 2 en un cambio enfocado y
   luego las correcciones de Fase 3 en commits/PRs separados. La firma de release
   necesita decisión de keystore y manejo de secretos antes de tocarla.
4. **Versión de Flutter de referencia**: fijar Flutter 3.50.4 + SDK Platform 37 en
   documentación/CI (el `environment.sdk: ^3.14.3` del `pubspec.yaml` puede quedarse
   como está si se documenta la versión probada).

---

## 4. Fase 1 — Desbloquear la compilación (bloqueante) — COMPLETADA (`dcc12b3`)

### 4.1 `compileSdk = 37`

**Archivo:** `android/app/build.gradle.kts:9`

Antes:

```kotlin
compileSdk = flutter.compileSdkVersion
```

Después:

```kotlin
// permission_handler_android 14.2.1 exige compileSdk 37; Flutter 3.50.4 usa 36.
compileSdk = 37
```

- No cambiar `targetSdk` (se queda en `flutter.targetSdkVersion` = 36).
- Verificar que el SDK Platform 37 esté instalado en el entorno/CI.
- No tocar `signingConfig` de release en esta fase (ver §6.3).

### 4.2 Actualizar `file_picker` y adaptar las llamadas

**Causa confirmada:** `file_picker 8.3.7` (`android/build.gradle`) declara
`compileSdk 34` y depende de `flutter_plugin_android_lifecycle ^2.0.22`; el lock
resolvió `2.0.35`, que declara `compileSdk = flutter.compileSdkVersion` (36) y exige
que sus consumidores compilen contra 36+. Por eso falla `:file_picker:checkDebugAarMetadata`.

Desde `file_picker 12.0.0` el plugin es federado y la implementación Android es
`android_file_picker` (en `13.6.3` es `android_file_picker 2.4.1`, que compila con
`flutter.compileSdkVersion` y ya no depende de `flutter_plugin_android_lifecycle`).
Requisitos de `13.6.3`: Dart `>=3.11`, Flutter `>=3.41`; compatibles con el entorno
de referencia.

**Cambios:**

1. `pubspec.yaml:16`: `file_picker: ^13.6.3` (hoy `^8.1.2`).
2. `flutter pub get` para actualizar `pubspec.lock`.
   - Confirmar en el lock: `file_picker 13.6.3`, `android_file_picker 2.4.1`,
     `file_picker_platform_interface 4.5.x`; revisar si
     `flutter_plugin_android_lifecycle` desaparece.
   - **Ojo:** en la corrida del laboratorio `flutter pub get` con 3.50.4 regeneró
     archivos en `linux/`, `macos/` y `windows/`; revisar `git status` y no mezclar
     esos cambios si no son parte de la corrección.
3. `lib/main.dart` — adaptar las dos llamadas al API de `file_picker >= 12`:

   **`_seleccionarArchivos` (`lib/main.dart:936-957`).**
   En 13.x `pickFiles()` devuelve `Future<List<PlatformFile>>` (ya no
   `FilePickerResult?`) y el parámetro `allowMultiple` fue eliminado (la selección
   múltiple es el comportamiento por defecto; para uno solo existe `pickFile()`):

   ```dart
   final archivos = await FilePicker.platform.pickFiles(
     type: FileType.custom,
     allowedExtensions: _extensiones.map((e) => e.substring(1)).toList(),
   );
   if (archivos.isEmpty || !mounted) return;

   final seleccionadas = archivos
       .map((archivo) => archivo.path)
       .whereType<String>()
       .where(
         (ruta) =>
             _extensiones.contains(p.extension(ruta).toLowerCase()) &&
             File(ruta).existsSync(),
       )
       .toList();
   ```

   (El `if (seleccionadas.isEmpty)` y el resto del flujo no cambian. Cancelar el
   diálogo ahora devuelve lista vacía en lugar de `null`.)

   **`_elegirCarpetaInteligente` (`lib/main.dart:886`).**
   `FilePicker.platform.getDirectoryPath()` **sigue existiendo en 13.6.3**, pero
   está marcado `@Deprecated` a favor de `pickDirectory()` (que devuelve `Uri`, y en
   Android un `content://` tree de SAF que la app puede leer con la API SAF, no un
   path directo). Para no mezclar en esta fase un rediseño del escaneo de carpetas:
   - mantener `getDirectoryPath()` con un comentario/`// ignore: deprecated_member_use`
     si `flutter analyze` se queja;
   - probar en emulador que la elección y el escaneo de carpeta siguen funcionando
     como antes;
   - dejar como tarea posterior (§6.2/§6.5) la migración a `pickDirectory()` + SAF.

### 4.3 `audio_session 0.2.4` sin Kotlin bajo AGP 9

**Opción recomendada (workaround Gradle en el repo):** en
`android/build.gradle.kts` agregar, con comentario explicando motivo y condición de
remoción:

```kotlin
subprojects {
    if (name == "audio_session") {
        plugins.withId("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
        }
    }
}
```

- Se aplica **solo** a `:audio_session`, después de que su build aplica
  `com.android.library` (orden seguro Android → KGP).
- Se mantiene `android.builtInKotlin=false` en `android/gradle.properties` y no se
  toca la versión de AGP/KGP/Kotlin.
- Validar que el build no muestra el error `cannot find symbol: AudioSessionPlugin`
  y que no aparece una queja nueva por KGP.
- Alternativa de respaldo si el workaround no funciona:
  - pinear `audio_session: 0.2.3` (aplica `kotlin-android` sin condición, KGP
    2.1.10) y comprobar que Gradle 9.5 la acepta;
  - o copia parcheada local con `dependency_overrides` (último recurso).
- **No activar `android.builtInKotlin=true` ahora:** `jni 1.3.0`,
  `jni_flutter 1.1.1` y `flutter_plugin_android_lifecycle 2.0.35` siguen aplicando
  KGP explícitamente; la guía de Flutter indica migrar todos los plugins antes de
  habilitar Kotlin integrado.

### 4.4 Archivos que NO se tocan en Fase 1

- `android/gradle.properties` (`android.newDsl=false`, `android.builtInKotlin=false`).
- `android/settings.gradle.kts` (AGP 9.3.1 / KGP 2.4.20).
- `android/app/build.gradle.kts` en su bloque `buildTypes.release` (sigue firma debug).
- `pubspec.yaml` de otros plugins; no subir `compileSdk` de plugins a 37 ni cambiar
  `jni`/`just_audio`/`audio_service` (no hay versiones nuevas que lo resuelvan y
  subirlos puede romper a sus consumidores).
- No crear `test/` ni tocar persistencia/caché.

### 4.5 Validación de Fase 1

Ejecutar desde la raíz del repo (con Flutter 3.50.4 y `android/local.properties`
apuntando al SDK/Flutter correctos):

```powershell
flutter pub get
flutter analyze
flutter build apk --debug
flutter build apk --release
```

Criterios:
- `flutter analyze`: sin errores (y sin advertencias nuevas; documentar cualquier
  `deprecated_member_use` aceptado temporalmente).
- Ambos builds terminan con `✓ Built build\app\outputs\flutter-apk\...apk`.
- `git status --short`: solo `pubspec.yaml`, `pubspec.lock`, `lib/main.dart`,
  `android/app/build.gradle.kts`, `android/build.gradle.kts` (y los archivos de
  documentación que correspondan).
- Smoke test manual en emulador/dispositivo propio:
  - instalación fresh de la build debug;
  - «Seleccionar archivos» con un MP3 propio → la cola se crea y reproduce;
  - «Elegir carpeta» con una carpeta propia → escaneo/selección responde como antes
    (si no funciona, no cerrar la fase sin evaluar `pickDirectory`/SAF);
  - pausa/play, cierre y reapertura → cola restaurada.

**Riesgos de Fase 1 y reversión**
- Salto de major de `file_picker` (cambio de API y de arquitectura federada; revisar
  changelog y confianza del paquete en pub.dev antes de actualizar). Mitigación:
  pruebas manuales de los dos flujos y rollback con `git revert` (no hay cambios de
  formato de datos, así que revertir es seguro).
- El workaround de `audio_session` es temporal; anotar condición de salida
  (actualización del plugin o de Flutter) y valorar reportarlo aguas arriba.
- `compileSdk 37` exige Platform 37 en cada máquina/CI; documentarlo.

---

## 5. Fase 2 — Revalidar Labs 1–4 desde la build del repo — COMPLETADA

1. Instalar la build **debug** ya generada desde el repo (sin copia temporal).
2. Repetir los Labs 1–4 siguiendo `lab/HALLAZGOS-Y-REPLICACION.md` §4:
   - Lab 1: PoC `lab.playpy.poc` → conectar, estado/metadatos, pausar.
   - Lab 2: `FlutterSharedPreferences.xml` con bootstrap `<map />` si está limpio,
     `inject-queue.ps1` con un MP3 propio, verificar UI/cache, restaurar backup inicial.
   - Lab 3: `big_cover.mp3` / fallback o `make-big-cover.ps1` con `ffmpeg`, medición
     base vs con portada; anotar valores como build debug en emulador.
   - Lab 4: `flutter build apk --release` del repo y verificación con `apksigner`
     (en esta fase se espera que **siga** dando `CN=Android Debug`; no es un fallo de
     la Fase 1).
3. Guardar evidencia nueva en `lab/out/evidence/` (ignorado por git) y conservarla
   fuera de `lab/out` antes de cualquier `cleanup.ps1 -CleanLocal`.
4. Actualizar documentación:
   - `lab/HALLAZGOS-Y-REPLICACION.md`: quitar la advertencia de que el repo no compila
     y actualizar la ruta de compilación directa del repo; dejar la copia temporal
     solo como referencia histórica si se desea.
   - `lab/README.md`: ajustar prerrequisitos (Platform 37) y cualquier comando que
     cambie por `file_picker`.
5. Limpieza final y verificación de estado limpio (prefs `<map />`, sin PoC, sin
   `metadatos_cache_v1.json` ni `files/portadas`).

---

## 6. Fase 3 — Correcciones de seguridad, rendimiento y calidad (§6.1, §6.2, §6.4 y §6.5 hechos; §6.3 diferida)

> Ordenadas por riesgo/impacto. Cada una debe ir en cambio separado y con su propia
> validación; no mezclarlas con la Fase 1.

### 6.1 Servicio exportado (Lab 1 / Lab 1b / Lab 1c) — **Hecho (Fases 3.1 y 3.6)**

- **Problema:** `android/app/src/main/AndroidManifest.xml:37-54` declaraba
  `AudioService` y `MediaButtonReceiver` con `android:exported="true"`; cualquier app
  instalada podía conectar al `MediaBrowser` y controlar/leer la sesión.
- **Decisión:** la app es un reproductor local sin Android Auto ni asistentes; se
  restringió el servicio. `audio_service 0.18.19` documenta `exported="true"` para
  ambos componentes: en Fase 3.1 se dejó el `MediaButtonReceiver` como estaba y en
  Fase 3.6 se endureció a `exported="false"` (el sistema y el `PendingIntent` de la
  notificación siguen pudiendo entregar eventos; otras apps ya no pueden enviarle
  broadcasts explícitos).
- **Cambio aplicado:** `AudioService` con `android:exported="false"`
  (`android/app/src/main/AndroidManifest.xml`, comentario en español) desde Fase 3.1;
  `MediaButtonReceiver` con `android:exported="false"` desde Fase 3.6.
- **Validación (Lab 1b, build debug recompilada, APK 167,404,204 B):**
  - El PoC `lab.playpy.poc` recibió
    `onConnectionFailed: el servicio rechazo la conexion (esperado si exported=false)` y
    mostró `Conexion fallida (servicio no exportado o ausente)`, sin metadatos ni
    `PlaybackState`.
  - Regresión OK: `cmd media_session dispatch play|pause` y
    `KEYCODE_MEDIA_PLAY_PAUSE` alternaron `PLAYING`/`PAUSED`; notificación presente
    (`com.ivan.musica.channel.audio`, `FOREGROUND_SERVICE`); la app mostró reproducción
    al 67%.
- **Evidencia:** `lab/out/evidence/lab1b-01-poc-rechazo.png`, `lab1b-02-logcat-poc.txt`,
  `lab1b-03-regresion-controles.txt`, `lab1b-04-app-controles.png`,
  `lab1b-05-manifest-merged.txt`; nota en `lab/HALLAZGOS-Y-REPLICACION.md` §3.1.
- **Fase 3.6 — Lab 1c (2026-12-26, emulador):** `MediaButtonReceiver` a
  `exported="false"`. Replicado en emulador API 35 con PoC extendido (UID 10209):
  - Línea base temporal `exported="true"`: `MEDIA_BUTTON(PAUSE)` desde el PoC cambió
    `PLAYING` → `PAUSED` (18:46:27.656) y `ACTION_NOTIFICATION_DELETE` dejó la sesión
    `NONE` sin notificación (18:46:57).
  - Estado actual: ambos broadcasts quedan `SKIPPED terminal ... exported=false` /
    `Permission Denial: ... is not exported from uid 10210`; reproducción `PLAYING` y
    notificación presente (también rechazado desde shell UID 2000).
  - Regresión: `KEYCODE_MEDIA_PAUSE`/`PLAY`, `cmd media_session dispatch pause|play`,
    acciones Pausa/Play de la notificación y Lab 1b (`onConnectionFailed`) OK.
  - Evidencia: `lab/out/evidence/lab1c-01-baseline-manifest-y-broadcast.txt`,
    `lab1c-02-hardened-broadcast-bloqueado.txt`, `lab1c-03-regresion-controles.txt`.
  - Pendiente: descarte de notificación desde la UI (`deleteIntent`) y audífonos/Bluetooth
    en dispositivo físico. Pasos en `lab/README.md` (Lab 1c).
- **Si se requiere Android Auto/asistentes en el futuro:** reabrir el export con
  permisos/firma o un servicio separado y repetir Lab 1/1b; si se revierte el
  endurecimiento del `MediaButtonReceiver`, repetir Lab 1c.

### 6.2 Portada gigante (Lab 3) — **Completado (2026-12-25)**

- **Problema observado:** con `big_cover.mp3` (PNG 6000×6000), PSS subió de
  341,572 KB a 569,311 KB (+~222 MiB). El widget ya usaba
  `Image.file(..., cacheWidth: (tam * 3).round())` (`lib/main.dart:1453-1457` en
  la línea base).
- **Paso 0 — perfilado (build debug `2b1eb0b`, emulador Pixel_9 API 35):** se
  midió `dumpsys meminfo -d` y `/proc/<pid>/maps` con el mismo `big_cover.mp3`
  (SHA-256
  `3e0277ba5d84820c3c2898a15baa97ee2e6971a90e5822f41577cd3566a4b11b`):

  | Estado | Native Heap Alloc (KB) | Ashmem PSS (KB) | TOTAL PSS (KB) | SwapPss (KB) |
  |---|---:|---:|---:|---:|
  | Línea base sin portada (`tone60-fixed.mp3`) | 31,751 | 20 | 319,371 | 0 |
  | `big_cover.mp3` visible en la lista (pausa) | 196,147 | 176,151 | 534,532 | 195,314 |
  | `big_cover.mp3` con la portada oculta en la UI (diagnóstico) | 194,803 | 194,501 | 590,540 | 22,051 |
  | `big_cover.mp3` con la corrección 512 (al cargar, pausa) | 51,834 | 93 | 325,472 | 457 |
  | `big_cover.mp3` con la corrección 512 (tras reproducir y pausar) | 51,205 | 223 | 242,974 | 64,391 |

  - La prueba de aislamiento fue una build temporal que hacía que `_caratula`
    mostrara la portada por defecto (captura sin píxeles rojos de la portada); el
    pico se mantuvo, así que no lo causaba `Image.file` de la UI.
  - En esa build de diagnóstico `/proc/<pid>/maps` mostró **dos** mapeos
    `/dev/ashmem/bitmap` de 140,628 KB (~281,256 KB), compatibles con dos bitmaps
    de 6000×6000 ARGB_8888 (144,000,000 B ≈ 140,625 KiB cada uno).
  - **Causa raíz:** `audio_service 0.18.19` (`AudioService.java:175-243`,
    `loadArtBitmap`) usa `BitmapFactory.decodeFile` a resolución completa porque
    `artDownscaleWidth`/`artDownscaleHeight` quedan en `-1` por defecto; al fijar
    metadatos (`setMetadata`, `AudioService.java:786-807`) decodifica la carátula
    aunque la reproducción esté en pausa, la guarda en `artBitmapCache` y la
    incrusta en `MediaMetadataCompat` y en la notificación (`putArtToMetadata`
    `:809-814`, `setLargeIcon` ~`:629-630`).
- **Cambio aplicado:** `JustAudioBackground.init` con
  `artDownscaleWidth: _kPortadaAudioPx` y `artDownscaleHeight: _kPortadaAudioPx`
  (`lib/main.dart:31-37`); constante `_kPortadaAudioPx = 512`
  (`lib/main.dart:362-366`). `audio_service` calcula `inSampleSize` potencia de
  dos: para 6000×6000 da `8` (bitmap 750×750, ~2,200 KB). **No** cambia
  `files/portadas` ni `metadatos_cache_v1.json`, por lo que no se incrementa
  versión de caché.
- **Validación (build debug recompilada, `app-debug.apk` 167,404,204 B):**
  - Memoria: ver filas con corrección 512 de la tabla; con la corrección,
    `/proc/<pid>/maps` mostró dos mapeos `/dev/ashmem/bitmap` de 2,200 KB en
    lugar de dos de 140,628 KB.
  - Regresión funcional OK: `cmd media_session dispatch play|pause` y
    `KEYCODE_MEDIA_PLAY_PAUSE` alternaron `PLAYING`/`PAUSED` con avance de
    posición; notificación en `com.ivan.musica.channel.audio` con título
    `Big Cover Lab` y `android.largeIcon=Icon (Icon(typ=BITMAP size=126x126))`
    (el sistema reduce el bitmap para la notificación); la UI siguió mostrando
    la portada.
  - `flutter analyze`: 5 avisos preexistentes, ninguno en las líneas nuevas.
  - Validado en emulador Android API 35; iOS no se probó (host Windows).
- **Deuda residual:** el `APIC` se sigue guardando a tamaño completo en
  `files/portadas` y la UI lo decodifica con `cacheWidth`; no hubo evidencia de
  pico por esa vía, pero si se observa en equipos de poca RAM conviene evaluar
  validar/limitar `APIC` o guardar una miniatura (implicaría incrementar la
  versión de la caché y limpiar).
- **Evidencia (en `lab/out/evidence/`, ignorado por git):**
  `10-lab3b-baseline-meminfo.txt`, `11-lab3c-bigcover-list.png`,
  `11-lab3c-bigcover-list-meminfo.txt`, `12-lab3d-diag-ui-sin-portada.png`,
  `12-lab3d-diag-ui-sin-portada-meminfo.txt`, `13-lab3e-fix-portada-512.png`,
  `13-lab3e-fix-portada-512-meminfo.txt`, `13-lab3e-fix-pausa-meminfo.txt`,
  `13-lab3e-fix-regresion.txt`.

### 6.3 Firma de release (Lab 4) — **Alto (distribución)**

- **Problema:** `android/app/build.gradle.kts:32-38` usa
  `signingConfig = signingConfigs.getByName("debug")`; el APK release resultó con
  `CN=Android Debug`. No es apto para publicar ni para actualizar de forma confiable.
- **Cambio propuesto (requiere decisión y manejo seguro de secretos):**
  - generar un keystore de subida propio (o usar el que defina el dueño de la app);
  - cargar `storeFile`, `storePassword`, `keyAlias`, `keyPassword` desde un
    `key.properties` **fuera del repo** o desde variables/secretos de CI;
  - configurar `signingConfigs.create("release")` y asignarlo solo a `release`;
  - agregar `key.properties` y `*.jks`/`*.keystore` a `.gitignore` (verificar que no
    existan ya versionados);
  - nunca pegar contraseñas/keystore en logs, commits, issues ni en este repo.
- **Validación:** `apksigner verify --print-certs` debe mostrar el certificado del
  keystore real (no `CN=Android Debug`); actualizar Lab 4, `lab/README.md` e
  `inspect-playpy.ps1` para que la comprobación espere el DN correcto (o reporte
  "no es Android Debug"). Verificar también instalación/actualización con la firma
  nueva en un dispositivo de prueba (Android rechaza updates con firma distinta;
  documentar impacto si ya había builds instaladas con debug).
- **Nota:** si no hay keystore todavía, esta tarea queda bloqueada por decisión del
  usuario; no generar secretos ni claves sin autorización explícita.
- **Decisión del usuario (2026-12-25):** la app sigue en pruebas y no se ha subido ni
  distribuido; no se configura keystore por ahora. Se mantiene `CN=Android Debug` como
  deuda conocida y se retoma obligatoriamente antes de publicar o compartir builds
  release fuera del equipo.

### 6.4 Mejoras al laboratorio (Bajo) — **Completado (2026-12-25)**

- `inject-queue.ps1`: **hecho.** Crea `shared_prefs/FlutterSharedPreferences.xml` con
  `<map />` y el directorio `files/` si faltan; probado tras `pm clear` con
  `tone60-fixed.mp3` (exit 0, XML inyectado y `files/playpy_lab.mp3` de 1,036,565 B).
- `cleanup.ps1`: **hecho.** Nuevo `-PreserveEvidence` (junto con `-CleanLocal`) copia
  `out/evidence` a `%TEMP%\playpy-evidence-<stamp>` antes de borrar; si la copia falla,
  no borra `lab/out`. Probado en carpeta aislada.
- `make-big-cover.ps1` / Lab 3: **documentado** el fallback sin `ffmpeg` en §4.7 de
  `HALLAZGOS-Y-REPLICACION.md`.
- `lab/docs/evidence-template.md` y `RESUMEN.md`: sin cambios pendientes; `RESUMEN.md`
  actualizado en Fase 2.
- **Hecho (2026-12-26):** `cleanup.ps1` ahora borra también `files/metadatos_cache_v1.json`
  y `files/portadas` con `run-as`; probado en emulador (crear ambos con `run-as`, ejecutar
  el script y verificar que desaparecen). Lab 1b quedó resuelto en §6.1.

### 6.5 Deuda técnica de build (Bajo/Medio)

- Seguimiento de plugins que aún aplican KGP (`audio_session`, `android_file_picker`; `jni`/`jni_flutter` no aplican KGP y `flutter_plugin_android_lifecycle` ya no est̟a en el grafo): cuando publiquen versiones compatibles con
  Kotlin integrado, activar `android.builtInKotlin=true` y eliminar el workaround de
  `:audio_session`; validar con el mismo pipeline.
- Migrar `_elegirCarpetaInteligente` de `getDirectoryPath()` (deprecado) y recuperar
  el escaneo de carpetas en Android: **hecho (2026-12-26).** En iOS se usa
  `FilePicker.pickDirectory()` (`file://`) y se conserva `Directory.list(recursive)`
  con respaldo a `_seleccionarArchivos()`. En Android el canal nativo `musica_app/dir`
  (`MainActivity.kt`) abre `ACTION_OPEN_DOCUMENT_TREE` y resuelve el tree URI del
  proveedor de almacenamiento externo a ruta local (volumen primario y, en API 30+,
  volúmenes extraíbles); el escaneo usa `Directory.list(recursive)` con
  `READ_MEDIA_AUDIO`. Si el proveedor no es local (nube), la ruta no se resuelve o el
  listado falla, se avisa y cae a `_seleccionarArchivos()`. **No se implementó**
  lectura SAF del árbol (se evaluó: implicaría canal `DocumentsContract` + copiar
  audios o adaptar `_Pista` a content URIs; pospuesto por duplicación de
  almacenamiento y alcance). Validado en emulador API 35 con `/sdcard/PlayPyTest`:
  cola de 2 MP3, caché `_v1`, reproducción y restauración tras cierre forzado.
  Pendiente de probar: volumen extraíble (SD) y proveedores no locales.
- Fijar/automatizar versión de Flutter (3.50.4) y SDK Platform 37 para desarrollo y
  CI; documentar en README/AGENTS o en un archivo de toolchain.

---

## 7. Matriz de verificación final

| Comprobación | Comando / acción | Esperado |
|---|---|---|
| Análisis | `flutter analyze` | Sin errores; advertencias solo las aceptadas y documentadas |
| Dependencias | `flutter pub get` | Lock coherente con `file_picker 13.6.3`; sin `flutter_plugin_android_lifecycle` si ya no se requiere |
| Build debug | `flutter build apk --debug` | APK generada desde el repo |
| Build release | `flutter build apk --release` | APK generada desde el repo |
| Firma release | `apksigner verify --print-certs ...app-release.apk` | En Fase 1–2: sigue `CN=Android Debug` (deuda conocida). Tras §6.3: certificado real |
| Smoke funcional | Instalar debug en emulador propio; seleccionar archivos y carpeta; reproducir/pausar; reabrir | Flujos OK; cola y estado persisten |
| Labs 1–4 | `lab/scripts/preflight.ps1`, `inject-queue.ps1`, `inspect-playpy.ps1`, PoC, `make-big-cover.ps1`/fallback | Resultados equivalentes a la línea base documentada |
| Lab 1b (hecho en Fase 3.1) | PoC contra `AudioService` con `exported="false"` | Conexión rechazada (`onConnectionFailed`) y sin regresión de reproducción, notificación ni controles |
| Lab 1c (emulador, Fase 3.6) | PoC extendido (UID 10209) con línea base temporal `exported="true"` y estado actual `exported="false"` + regresión | Baseline: pausa con `MEDIA_BUTTON` y `NONE`/sin notificación con `ACTION_NOTIFICATION_DELETE`; actual: `SKIPPED ... exported=false` / `not exported`, reproducción y notificación intactas; controles y Lab 1b OK |
| Lab 3 (tras §6.2) | `inspect-playpy.ps1` con portada gigante | PSS/RSS acotados frente a línea base del mismo build (OK: Native Heap/Ashmem vuelven a niveles de línea base) |
| Estado git | `git status --short` y `git diff` | Solo archivos previstos; `lab/out` ignorado; sin secretos |

---

## 8. Riesgos y reversión

- **Actualización de `file_picker` (mayor 8 → 13):** cambio de API y de
  implementación Android (SAF/federado). Revisar changelog y procedencia del paquete;
  probar ambos flujos de selección. Reversión: `git revert` del cambio (sin cambios
  de persistencia).
- **Workaround `audio_session`:** depende de cómo Flutter/AGP aplican KGP; una
  actualización futura puede hacerlo innecesario o incompatible. Dejar comentario
  con la condición de salida y validar con cada actualización de Flutter.
- **No activar Kotlin integrado todavía:** `jni`, `jni_flutter` y
  `flutter_plugin_android_lifecycle` aplican KGP; habilitar `android.builtInKotlin=true`
  antes de que migren puede romper el build.
- **`compileSdk 37`:** requiere Platform 37 instalada; no cambia `targetSdk` ni
  comportamiento en runtime; confirmar en CI.
- **Firma de release:** si se distribuyó alguna vez un APK firmado con debug, los
  usuarios no podrán actualizar con una firma distinta sin desinstalar; coordinar
  antes de publicar. No generar ni commitear keystores sin autorización. Decisión
  2026-12-25: diferida mientras la app siga en pruebas sin distribuir.
- **`AudioService` con `exported="false"` (Fase 3.1):** apps externas (Android Auto,
  asistentes, controles de terceros) ya no pueden enlazar al `MediaBrowser`. Es el
  comportamiento buscado; si más adelante se requiere, reabrir con permisos/firma o un
  servicio separado y repetir Lab 1/1b. El `MediaButtonReceiver` se endureció a
  `exported="false"` en Fase 3.6 (Lab 1c preliminar); si el plugin cambia esa
  recomendación, revisar antes de revertir.
- **Cambios de datos:** Fase 1 no toca formatos; §6.2 finalmente no cambia
  portadas ni claves de caché (solo `artDownscaleWidth/Height` de `audio_service`),
  así que no requiere versionar ni migrar. Si en el futuro se guardan miniaturas o
  se valida el `APIC`, versionar `metadatos_cache_v1.json` y limpiar `portadas` de
  forma controlada.
- **Evidencia del lab:** conservar copia fuera de `lab/out` antes de `cleanup.ps1`
  con `-CleanLocal`. No compartir evidencia cruda; sanitizar rutas/seriales.

---

## 9. Orden de ejecución recomendado y entregables

1. **Acuerdos** (§3): confirmar versiones y alcance.
2. **Fase 1** en un cambio enfocado (rama local): 5 archivos como máximo
   (`android/app/build.gradle.kts`, `android/build.gradle.kts`, `pubspec.yaml`,
   `pubspec.lock`, `lib/main.dart`). Validar y mostrar diff.
3. **Fase 2:** re-ejecutar Labs 1–4 con la build del repo, actualizar evidencia y
   documentación del laboratorio.
4. **Fase 3:** commits/PRs separados: §6.1 servicio exportado **hecho** (`2b1eb0b`),
   §6.4 scripts **hecho** (`1d6ea57`), §6.2 portada/memoria **hecho** (perfilado +
   `artDownscaleWidth/Height = 512`), §6.5 deuda técnica **parcial** (KGP verificado
   sin advertencia; escaneo de carpetas Android restaurado con canal nativo y
   `pickDirectory()` en iOS; lectura SAF completa pospuesta), §6.3 firma release
   cuando se decida keystore antes de distribuir.

No hacer commit, push ni cambios fuera del alcance sin autorización explícita.

---

## 10. Preguntas abiertas

1. ¿Apruebas actualizar `file_picker` a `13.6.3` y adaptar las 2 llamadas en
   `lib/main.dart`? (recomendado)
2. ¿Apruebas el workaround en `android/build.gradle.kts` para `:audio_session`
   manteniendo `android.builtInKotlin=false`? (recomendado)
3. ¿Fijamos Flutter 3.50.4 + SDK Platform 37 como entorno de referencia y lo
   documentamos, o hay una versión de Flutter distinta que deba usar el equipo?
4. Para §6.2 (portada gigante): **respondida y hecha el 2026-12-25.** Se perfiló primero
   con `big_cover.mp3`; la causa era `audio_service` decodificando el APIC 6000×6000
   completo, no la UI. Se aplicó `artDownscaleWidth/Height = 512`; si más adelante se ve
   presión transitoria en equipos de poca RAM, evaluar miniaturas/validación de APIC
   (implicaría `_v2` de caché).
   `android:exported` quedó resuelto en Fase 3.1 y la firma de release sigue diferida
   por decisión del usuario (2026-12-25): app en pruebas, sin publicar.
