# Hallazgos y guía de replicación — Laboratorio Play.py

Documento de trabajo del laboratorio. Resume **qué se encontró** al ejecutar los Labs 1–4,
**cómo se ejecutaron**, **cómo puede replicarlos otra persona** y **el estado tras la
Fase 1 (compilación), la Fase 2 (revalidación), la Fase 3.1 (mitigación del servicio
exportado), la Fase 3.2 (corrección de la portada gigante del Lab 3) y la Fase 3.6
(endurecimiento del `MediaButtonReceiver`, Lab 1c preliminar)**.

- Ejecución inicial: 2026-12-25 sobre `38bd2e33aadbabc49a0ea9c507f2b6bef2f23b0e`
  (evidencia base en `lab/out/evidence-lineabase-20261225/`)
- Revalidación Fase 2: 2026-12-25 sobre `dcc12b3` (`fix(android): compilar con Flutter 3.50.4`)
  con la build compilada directamente desde el repo
  (evidencia nueva en `lab/out/evidence/`)
- Revalidación Fase 3.1 / Lab 1b: 2026-12-25 sobre `2b1eb0b`
  (`fix(android): restringir AudioService a clientes internos`), evidencia `lab1b-*` en
  `lab/out/evidence/`
- Perfilado y corrección Fase 3.2 / Lab 3: 2026-12-25 sobre `2b1eb0b` y build debug con
  `artDownscaleWidth/Height = 512`, evidencia `10-lab3b-*` a `13-lab3e-*` en
  `lab/out/evidence/`
- Endurecimiento Fase 3.6 / Lab 1c: 2026-12-26, `MediaButtonReceiver` a
  `android:exported="false"`; replicado en emulador con PoC extendido (audífonos/Bluetooth
  reales pendientes; ver §3.1 y `lab/README.md`)
- Paquete objetivo: `com.example.musica_app`
- Build usada en los Labs 1–3: APK **debug** propia (paquete `DEBUGGABLE`)
- Evidencia (ignorada por git; resumen en `lab/out/evidence/RESUMEN.md`)

> **Estado del repo:** la Fase 1 se aplicó en la rama `fix/build-flutter-3.50.4` con el
> commit `dcc12b3` (`android/app/build.gradle.kts`, `android/build.gradle.kts`,
> `pubspec.yaml`, `pubspec.lock`, `lib/main.dart` y
> `macos/Flutter/GeneratedPluginRegistrant.swift`). `lab/` quedó versionado en `1e90b64`
> y `1d6ea57`; `AGENTS.md` en `07c0652`. De la Fase 3: §6.1 servicio exportado en
> `2b1eb0b` (Lab 1b OK), §6.4 scripts, §6.2 portada gigante con
> `artDownscaleWidth/Height = 512` (ver §3.3), §6.5 escaneo de carpetas Android y
> `cleanup.ps1` (ver pendientes al final); Fase 3.6: `MediaButtonReceiver` a
> `exported="false"` (Lab 1c replicado en emulador; audífonos/Bluetooth reales
> pendientes); queda §6.3 firma release (diferida mientras la app siga en pruebas).

---

## 1. Resumen ejecutivo

Resultados de la **revalidación de la Fase 2** con la build del repo (`dcc12b3`); la
ejecución inicial sobre `38bd2e3` quedó documentada en el respaldo de evidencia
(`lab/out/evidence-lineabase-20261225/RESUMEN.md`) y sus cifras se citan como referencia.

| Lab | Resultado (build del repo, `dcc12b3`) | Evidencia |
|---|---|---|
| **1. PoC MediaBrowser** | **OK.** Un cliente externo enlazó al `AudioService` exportado, leyó `Root ID: root`, metadatos y estado `PLAYING`, y lo pausó vía `TransportControls`. | `03-lab1-playing.png`, `04-lab1-poc-connected.png`, `04-lab1-poc-connect.log`, `05-lab1-poc-paused.png`, `05-lab1-poc-pause.log` |
| **1b. Mitigación del servicio** | **OK (Fase 3.1, `2b1eb0b`).** Con `AudioService` `android:exported="false"`, el PoC recibe `onConnectionFailed` y no ve la sesión; reproducción, notificación y controles del sistema siguen funcionando. En 1b el `MediaButtonReceiver` permanecía `exported="true"` (ver 1c). | `lab1b-01-poc-rechazo.png`, `lab1b-02-logcat-poc.txt`, `lab1b-03-regresion-controles.txt`, `lab1b-04-app-controles.png`, `lab1b-05-manifest-merged.txt` |
| **1c. Endurecimiento del receiver** | **OK en emulador (2026-12-26).** `MediaButtonReceiver` con `android:exported="false"`. Línea base temporal `exported="true"`: el PoC (UID 10209) pausó con `MEDIA_BUTTON(PAUSE)` y detuvo/sin notificación con `ACTION_NOTIFICATION_DELETE`. Actual: ambos broadcasts `SKIPPED ... exported=false` / `Permission Denial ... is not exported from uid 10210` (también desde shell UID 2000); reproducción `PLAYING` y notificación intactas; regresión OK (teclas, `cmd media_session dispatch`, acciones Pausa/Play de notificación, Lab 1b). Pendiente: `deleteIntent` desde UI y audífonos/Bluetooth reales. | `lab1c-01-baseline-manifest-y-broadcast.txt`, `lab1c-02-hardened-broadcast-bloqueado.txt`, `lab1c-03-regresion-controles.txt` |
| **2. Inyección de cola por `shared_prefs`** | **OK** tras crear un `shared_prefs/FlutterSharedPreferences.xml` inicial (`<map />`) con `run-as`. La app mostró `PlayPy Lab · 1 canciones` y la pista `playpy_lab`; el formato vigente de lista (`prefijo + ! + JSON`) funcionó. PSS 334,764 KB / RSS 436,756 KB. | `01-lab2-queue.png`, `02-inspect-after-inject.txt` |
| **3. MP3 con carátula 6000×6000** | **OK**, con activos equivalentes generados sin `ffmpeg`. La memoria subió de **PSS 334,764 KB** a **PSS 590,980 KB** (y 574,344 KB tras tocar la pista): **+256,216 KB (~250 MiB) de PSS** contra la línea base de la misma corrida. | `06-lab3-big-cover.png`, `07-lab3-inspect-after-big-cover.txt`, `08-lab3-inspect-after-play.txt`, `08-lab3-after-play.png` |
| **3b. Corrección de portada gigante (Fase 3.2)** | **OK.** El perfilado mostró que el pico lo causaba `audio_service` decodificando el APIC 6000×6000 completo (dos mapeos ashmem de ~140,628 KB); con `artDownscaleWidth/Height = 512` bajan a ~2,200 KB y Native Heap/Ashmem vuelven a niveles de línea base. | `10-lab3b-baseline-meminfo.txt`, `11-lab3c-bigcover-list-meminfo.txt`, `12-lab3d-diag-ui-sin-portada-meminfo.txt`, `13-lab3e-fix-portada-512-meminfo.txt`, `13-lab3e-fix-pausa-meminfo.txt`, `13-lab3e-fix-regresion.txt` |
| **4. Firma debug del release** | **OK.** El APK release del repo (53,040,069 B) sigue firmado con `C=US, O=Android, CN=Android Debug` (deuda de Fase 3). | `09-lab4-inspect-release-signature.txt` |

### Bloqueos y avisos principales

1. **Alto — resuelto en Fase 1 (`dcc12b3`): el repo no compilaba con Flutter 3.50.4.**
   Había tres incompatibilidades encadenadas (detalle histórico en §2). La corrección
   aplicada se resume en §2.5; la build debug, la release y el análisis ya se generan
   directamente desde el repo.
2. **Medio — `ffmpeg` no estaba instalado.** El Lab 3 se ejecutó con activos equivalentes
   hechos con Python/Pillow y armado directo de MP3; **no** se ejecutó
   `make-big-cover.ps1` tal cual.
3. **Bajo (mitigado en Fase 3.4) — Lab 2 en dispositivo limpio.** La app no crea
   `FlutterSharedPreferences.xml` con solo abrirla sin cola. Desde Fase 3.4
   `inject-queue.ps1` crea el `<map />` inicial y `files/` si faltan (probado tras
   `pm clear`); alternativamente se crea con `run-as` o reproduciendo una pista.
4. **Bajo (mitigado en Fase 3.4) — `cleanup.ps1 -CleanLocal` borra `lab/out/` completo**,
   incluida la evidencia. Usa `-PreserveEvidence` para copiarla a
   `%TEMP%\playpy-evidence-<stamp>` antes de borrar, o cópiala fuera manualmente.
5. **Bajo — PowerShell 5.1 y `screencap -p`.** Redirigir `adb exec-out screencap -p > x.png`
   en PowerShell corrompe el PNG (lo escribe como UTF-16). Usa `cmd /c` (ver §4.9).
6. **Proceso — Kukulkán revisó el cambio de Fase 1:** sin hallazgos de seguridad que
   bloqueen; observó el cambio de mantenedor de `file_picker` (Miguel Ruivo → Víctor
   Carreras/`vicajilau`), hashes del lock coincidentes con pub.dev y sin avisos OSV.
   Conviene mencionarlo en la descripción del PR.

---

## 2. Hallazgo de compilación del repo (histórico; resuelto en Fase 1)

> Lo siguiente documenta el estado del commit base `38bd2e3`, donde el repo no compilaba
> con Flutter 3.50.4. La corrección aplicada en la Fase 1 (`dcc12b3`) y su verificación
> están en §2.5. Se conserva como referencia del diagnóstico.

### 2.1 Versiones observadas

| Componente | Versión usada / resuelta |
|---|---|
| Flutter | **3.50.4 stable** (Dart 3.14.4) |
| Flutter local previo | 3.44.8 (Dart 3.12.2), no cumple `environment.sdk: ^3.14.3` |
| JDK | OpenJDK 25.0.2 (Android Studio JBR; compilación con Java 17 target) |
| Gradle | 9.5.0 (`gradle-9.5.0-all`) |
| Android Gradle Plugin | 9.3.1 (declarado en `android/settings.gradle.kts:22`) |
| Kotlin Gradle Plugin | 2.4.20 (declarado en `android/settings.gradle.kts:23`) |
| Android SDK | Platform 35, 36 y 37; Build-Tools 36.0.0; Platform-Tools |
| Emulador | AVD `Pixel_9`, Android 15 / API 35, x86_64, 1080×2424 dpi 420 |
| `compileSdk` del repo | `flutter.compileSdkVersion` = **36** en Flutter 3.50.4 |
| `targetSdk` / `minSdk` | 36 / 24 (observados en `aapt2`/`dumpsys`) |

### 2.2 Errores reales al compilar el repo (sin parches)

Al ejecutar `flutter build apk --debug` sobre el repo con Flutter 3.50.4:

1. **`permission_handler_android 14.2.1` → `compileSdk 37`**
   - Tarea: `:app:checkDebugAarMetadata`
   - Mensaje: `Dependency ':permission_handler_android' requires libraries and applications
     that depend on it to compile against version 37 or later of the Android APIs.`
   - Causa: `permission_handler_android` (resuelto desde `permission_handler: ^13.1.1`,
     lock `13.1.1`/`14.2.1`) declara `compileSdk = 37`, pero la app usa
     `compileSdk = flutter.compileSdkVersion` (36).

2. **`file_picker 8.3.7` → `compileSdk 36` por dependencia**
   - Tarea: `:file_picker:checkDebugAarMetadata`
   - Mensaje: `Dependency ':flutter_plugin_android_lifecycle' requires ... 36 or later.
     :file_picker is currently compiled against android-34.`
   - Causa: `file_picker 8.3.7` declara `compileSdk 34`; su dependencia
     `flutter_plugin_android_lifecycle 2.0.35` exige 36 o más.

3. **`audio_session 0.2.4` no compila Kotlin con AGP 9 + `android.builtInKotlin=false`**
   - Tarea: `:app:compileDebugJavaWithJavac`
   - Error: `cannot find symbol: class AudioSessionPlugin` en
     `GeneratedPluginRegistrant.java:19`.
   - Causa: `android/gradle.properties` tiene `android.builtInKotlin=false`; el plugin
     `audio_session 0.2.4` solo aplica `org.jetbrains.kotlin.android` si AGP < 9, así que
     con AGP 9.3.1 nunca aplica Kotlin y su clase no entra al classpath.
   - Nota: Flutter 3.50.4 imprime además la advertencia de que plugins que aplican KGP
     dejarán de ser compatibles en el futuro.

### 2.3 Solución temporal usada en la ejecución inicial (histórico)

Se compiló desde una **copia temporal** (`%TEMP%\opencode\playpy-build-src`) que contenía
`lib/`, `assets/`, `android/`, `pubspec.yaml`, `pubspec.lock` y `analysis_options.yaml`.
No se tocó el repo. En la copia se aplicó:

- `android/app/build.gradle.kts`: `compileSdk = 37` (se conservó
  `signingConfig = signingConfigs.getByName("debug")` en release y `targetSdk 36`).
- Copias parcheadas de 6 plugins en `plugins_patched/` y enlazadas con
  `dependency_overrides`:
  - `file_picker 8.3.7`: `android/build.gradle` (`compileSdk 34` → `36`)
  - `audio_service 0.18.19`: `android/build.gradle.kts` (`35` → `36`)
  - `audio_session 0.2.4`: `android/build.gradle.kts` (`35` → `36`) y aplicar
    `org.jetbrains.kotlin.android` siempre en su bloque `plugins` (quitar el `if agpMajor < 9`)
  - `just_audio 0.10.6`: `android/build.gradle.kts` (`35` → `36`)
  - `jni 1.3.0`: `android/build.gradle` (`35` → `36`)
  - `jni_flutter 1.1.1`: `android/build.gradle` (`35` → `36`)
  - `permission_handler_android 14.2.1` ya declara `compileSdk = 37`; no se copió.
- Resultado: `flutter build apk --debug` OK (APK 165,317,451 B) y
  `flutter build apk --release` OK (52,960,681 B).

Los APK generados conservan `applicationId`, código Dart, `pubspec.lock` y firma debug,
pero **no son byte a byte el resultado de compilar el repo sin cambios**.

### 2.4 Opciones evaluadas (histórico, decisión aplicada en §2.5)

Antes de elegir hay que probar la combinación completa; no basta con subir un número:

- **Sistema de build/versiones:** alinear `compileSdk`/Flutter y el conjunto de plugins
  (`file_picker`, `permission_handler`, `audio_session`, etc.) o configurar una versión
  de Flutter con `compileSdkVersion >= 37`; revisar también la estrategia de
  `android.builtInKotlin`/KGP con AGP 9.
- **Mínimo para desbloquear el build actual:** `compileSdk = 37` en la app, un
  `file_picker` que compile contra 36+ y resolver Kotlin en `audio_session`.
- **Criterios de aceptación propuestos:** `flutter analyze` limpio,
  `flutter build apk --debug` y `flutter build apk --release` desde el repo (sin copia),
  instalar y repetir Labs 1–4, y decidir la firma release (ver §5).
- Referencias de configuración: `android/app/build.gradle.kts:9,32-38`,
  `android/gradle.properties:4-6`, `android/settings.gradle.kts:20-24`,
  `pubspec.yaml:14-22`, `pubspec.lock`.

### 2.5 Corrección aplicada en Fase 1 (`dcc12b3`) y verificación

Rama `fix/build-flutter-3.50.4`, commit `dcc12b3` («fix(android): compilar con Flutter
3.50.4»), 6 archivos:

- `android/app/build.gradle.kts:9-10`: `compileSdk = 37` explícito (comentario con la causa
  `permission_handler_android 14.2.1`). `targetSdk` no cambia (36) y la firma release sigue
  con `signingConfigs.getByName("debug")` (deuda de Fase 3).
- `pubspec.yaml:16` / `pubspec.lock`: `file_picker` `^8.1.2` → **`13.6.3`** (entra
  `android_file_picker 2.4.1`; sale `flutter_plugin_android_lifecycle`). La familia
  federada incluye `file_picker_darwin`, `file_picker_linux`, `file_picker_web`, etc.
- `lib/main.dart:886-889,946`: adaptación a la API de `file_picker` 13:
  `FilePicker.getDirectoryPath()` (con `// ignore: deprecated_member_use` y TODO de
  migración a `pickDirectory()`/SAF; migrado el 2026-12-26, ver pendientes al final)
  y `FilePicker.pickFiles(...)`, que ahora devuelve `List<PlatformFile>` y ya no
  acepta `allowMultiple`.
- `android/build.gradle.kts:22-30`: workaround puntual que aplica
  `org.jetbrains.kotlin.android` solo al subproyecto `:audio_session` mientras el plugin
  mantenga la condición `AGP < 9`. Anotado para revisar/retirar al actualizar
  `audio_session`.
- `macos/Flutter/GeneratedPluginRegistrant.swift`: regenerado por `flutter pub get`
  (`file_picker_darwin`).

Verificación de la Fase 1 (misma máquina/emulador de los Labs):

- `flutter analyze`: **0 errores**; quedan 5 avisos/infos preexistentes bajo Flutter 3.50.4
  (`dart:typed_data`, imports deprecados de Flutter, `invalid_null_aware_operator` en
  `lib/main.dart:600` y `onReorder` deprecado en `lib/main.dart:1331`).
- `flutter build apk --debug`: OK → `build/app/outputs/flutter-apk/app-debug.apk`
  (167,401,605 B, SHA-256 `8a9b145ed3b1f11e471470da471feb7685d10cb5fbfaa46a50b8606627c78ef3`).
- `flutter build apk --release`: OK → `build/app/outputs/flutter-apk/app-release.apk`
  (53,040,069 B, SHA-256 `f74f139abc8d2af53c64c657a43138b5e99349d5d38d362231e87d2143750ade`).
- `flutter pub get` con Flutter 3.50.4 tiende a tocar fines de línea en `linux/` y
  `windows/`; se revirtieron con `git checkout -- linux windows`.
- Manifest fusionado release: solo permisos esperados (`READ_MEDIA_AUDIO`,
  `READ_EXTERNAL_STORAGE` `maxSdkVersion="32"`, `WAKE_LOCK`, `FOREGROUND_SERVICE*`,
  `ACCESS_NETWORK_STATE`); `android_file_picker` solo añade `<queries>` de intents;
  `INTERNET` aparece solo en debug.
- Revisión de seguridad (Kukulkán): sin hallazgos que bloqueen el cambio; hashes del lock
  coinciden con pub.dev, sin avisos OSV; se anota el cambio de mantenedor de `file_picker`
  en la descripción del PR.
- Prueba funcional manual en emulador (build debug del repo): elegir carpeta + permiso +
  selector SAF + escaneo de un MP3 propio; «Agregar canciones» → selector de archivos →
  cola con 2 canciones; reproducir/pausar, forzar cierre y reabrir con cola y estado
  restaurados; cancelar el diálogo vuelve a la UI sin quedarse cargando (un ANR de
  `com.google.android.documentsui` del emulador, ajeno a la app).
- En Fase 2 se actualizó también `README.md` raíz: API de `file_picker` 13
  (`FilePicker.getDirectoryPath()` / `FilePicker.pickFiles`), `file_picker ^13.6.3` y
  requisito de Flutter 3.50.4 + Android SDK Platform 37.

---

## 3. Hallazgos por laboratorio

### 3.1 Lab 1 — `AudioService` exportado y controlable desde otra app

- Línea base (`38bd2e3`; repetido en `dcc12b3`): `android/app/src/main/AndroidManifest.xml:37-45`
  declaraba `com.ryanheise.audioservice.AudioService` con `android:exported="true"` y filtro
  `android.media.browse.MediaBrowserService`; el `MediaButtonReceiver` también estaba
  `exported="true"` (`:47-54`; no formó parte de la prueba). Desde Fase 3.1 el servicio
  es `android:exported="false"` (`:39-47`).
- El PoC de `lab/poc-mediabrowser` (APK 883,154 B, paquete `lab.playpy.poc`) conectó sin
  permisos especiales y recibió:
  - `Root ID: root`
  - `MediaController registrado en Handler main`
  - metadatos: título `playpy_lab`, artista vacío, álbum `files`
  - `PlaybackState`: `PLAYING (3)`, `speed=1.00`, posición ~17.4 s
- Al pulsar **Pausa** en el PoC: `TransportControls.pause() enviado` y estado
  `PAUSED (2)` en `pos=23951 ms`; `dumpsys media_session` lo confirmó.
- Capturas y logs: `03`, `04` y `05` en `lab/out/evidence/`.
- **Revalidación Fase 2 (build debug del repo `dcc12b3`):** mismo resultado. El PoC conectó
  (`onConnected: servicio accesible`, `Root ID: root`, `MediaController registrado en
  Handler main`), leyó `PLAYING (3)` en `pos=31932 ms` y
  `Titulo: playpy_lab | Artista: (vacio) | Album: files`; al pulsar **Pausa** registró
  `TransportControls.pause() enviado` y `dumpsys media_session` confirmó
  `state=PAUSED(2)` en `pos=46318 ms` para `media_session/23`. Evidencia nueva en
  `lab/out/evidence/03-lab1-playing.png`, `04-lab1-poc-*` y `05-lab1-poc-*`
  (`RESUMEN.md`). El PoC se desinstaló al terminar.
- **Lectura:** un cliente externo puede observar metadatos/estado y controlar la
  reproducción de la build debug. Se mitigó en Fase 3.1 (ver abajo); no se requiere
  Android Auto, asistentes ni clientes externos.
- **Fase 3.1 — mitigación aplicada (`2b1eb0b`, Lab 1b):** `AudioService` pasó a
  `android:exported="false"` (`android/app/src/main/AndroidManifest.xml:39-47`) y
  `MediaButtonReceiver` se dejó con `exported="true"` (`:49-56`) porque
  `audio_service 0.18.19` lo documenta así para los botones de medios del sistema
  (posteriormente endurecido en Fase 3.6, ver abajo).
  Validación con la build debug recompilada (APK 167,404,204 B) instalada en el
  emulador, con la pista reproduciéndose:
  - PoC `lab.playpy.poc` (reinstalado): `onConnectionFailed: el servicio rechazo la
    conexion (esperado si exported=false)`; UI `Conexion fallida (servicio no exportado
    o ausente)`; sin metadatos ni `PlaybackState`.
  - Regresión: `cmd media_session dispatch play/pause` alternó `PLAYING`/`PAUSED`;
    `input keyevent KEYCODE_MEDIA_PLAY_PAUSE` alternó `PAUSED`/`PLAYING`; la
    notificación siguió presente (`channel=com.ivan.musica.channel.audio`,
    `FOREGROUND_SERVICE`, 1 acción); la app mostró la pista sonando al 67% (`00:43`).
  - Manifest fusionado: `AudioService` `exported="false"`,
    `MediaButtonReceiver` `exported="true"` (`lab1b-05-manifest-merged.txt`).
  - Evidencia: `lab1b-01-poc-rechazo.png`, `lab1b-02-logcat-poc.txt`,
    `lab1b-03-regresion-controles.txt`, `lab1b-04-app-controles.png`,
    `lab1b-05-manifest-merged.txt` (`RESUMEN.md`).
  - **Fase 3.6 — endurecimiento 1c (2026-12-26, emulador):** `MediaButtonReceiver` pasa a
    `android:exported="false"` (`AndroidManifest.xml`) para cerrar el vector de broadcasts
    explícitos de terceros (botones multimedia a ciegas y cierre de notificación).
    Replicación en emulador Pixel_9 API 35 (build debug, `inject-queue.ps1` con
    `playpy_lab`) y PoC extendido (`lab.playpy.poc`, UID 10209; botones **Broadcast
    boton** → `ACTION_MEDIA_BUTTON` + `KeyEvent(PAUSE)` y **Broadcast notif** →
    `ACTION_NOTIFICATION_DELETE`):
    - **Línea base (manifest temporal con `exported="true"`):** los broadcasts del PoC
      fueron entregados (`DELIVERED`); `MEDIA_BUTTON(PAUSE)` cambió `PLAYING` →
      `PAUSED` (18:46:27.656) y `ACTION_NOTIFICATION_DELETE` dejó la sesión `NONE` y sin
      notificación (`18:46:57`). El vector era real.
    - **Estado actual (`exported="false"`, aapt2 confirmado):** ambos broadcasts desde el
      PoC quedan `SKIPPED terminal ... exported=false` y
      `Permission Denial: broadcasting ... from lab.playpy.poc (uid 10209) ... is not
      exported from uid 10210`; la reproducción siguió `PLAYING` y la notificación
      presente. El intento desde shell (UID 2000) también quedó `SKIPPED`/`Permission
      Denial`.
    - **Regresión:** `KEYCODE_MEDIA_PAUSE`/`KEYCODE_MEDIA_PLAY` y
      `cmd media_session dispatch pause/play` alternaron `PAUSED`/`PLAYING`; acciones
      **Pause** y **Play** de la notificación funcionaron; notificación
      `channel=com.ivan.musica.channel.audio` presente. Lab 1b con el mismo PoC:
      **Conectar** → `onConnectionFailed`.
    - **Evidencia:** `lab/out/evidence/lab1c-01-baseline-manifest-y-broadcast.txt`,
      `lab1c-02-hardened-broadcast-bloqueado.txt`,
      `lab1c-03-regresion-controles.txt` (`RESUMEN.md`).
    - **Pendiente:** descarte de notificación desde la UI del sistema (`deleteIntent`) y
      audífonos/Bluetooth en dispositivo físico.
  - **Alcance:** si en el futuro se requiere Android Auto/asistentes/clientes externos,
    habrá que reabrir el export con permisos/firma o un servicio separado y repetir el
    Lab 1; si se revierte el endurecimiento del `MediaButtonReceiver`, repetir Lab 1c.

### 3.2 Lab 2 — Cola inyectada por `shared_prefs`

- En una instalación limpia, al abrir la app sin pistas se creó
  `shared_prefs/audio_service_preferences.xml`, pero **no**
  `shared_prefs/FlutterSharedPreferences.xml`. Se creó un `<map />` inicial con `run-as`
  (ver §4.6) y después `inject-queue.ps1` funcionó.
- Claves que lee la app (`lib/main.dart:349-354`): `cola_rutas_audio`,
  `titulo_biblioteca_audio`, `rep_indice`, `rep_posicion_ms`, `rep_aleatorio`,
  `rep_repetir`; Android les antepone `flutter.`.
- Formato confirmado con `shared_preferences_android 2.5.5`:
  `cola_rutas_audio` se guarda como prefijo fijo
  `VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu` + `!` + JSON compacto. El script
  `inject-queue.ps1` contempla también el formato antiguo (`prefijo + base64(JSON)`).
- Resultado observado:
  - `inject-queue.ps1 -Mp3 <tono de ~65 s> -Serial <serial> -Yes` → exit 0.
  - `files/playpy_lab.mp3` de 1,036,565 B en la app.
  - `files/metadatos_cache_v1.json` con `dur: 64782`.
  - La app mostró `PlayPy Lab · 1 canciones`, pista `playpy_lab` / `files` / `01:04`;
    `media_session` mostró `description=playpy_lab, files, null`.
- **Backups:** cada ejecución de `inject-queue.ps1` crea un respaldo con marca de tiempo.
  Para limpiar de verdad hay que restaurar el **primer** respaldo (el estado previo a
  cualquier inyección; en nuestra ejecución fue un `<map />` de 65 B), no el último.
- `cleanup.ps1` no borra `files/metadatos_cache_v1.json` ni `files/portadas` generados
  por las pruebas; en la limpieza final los borramos manualmente con `run-as`.
- **Revalidación Fase 2 (build debug del repo `dcc12b3`):** tras el `pm clear` de la prueba
  funcional no existía `FlutterSharedPreferences.xml`; se creó el `<map />` de arranque con
  `run-as`, se inyectó `tone60-fixed.mp3` (1,036,565 B; `dur=64782`) y la app mostró
  `PlayPy Lab · 1 canciones` con la pista `playpy_lab` / `files` / `01:04`. Inspección:
  `files/portadas` vacío (0), **TOTAL PSS 334,764 KB / RSS 436,756 KB**. Respaldo inicial
  `lab/out/backups/20261225-132950/FlutterSharedPreferences.xml` (65 B, `<map />`).
  Evidencia: `01-lab2-queue.png`, `02-inspect-after-inject.txt`.
- **Fase 3.4 (scripts):** `inject-queue.ps1` ahora crea automáticamente `<map />` y
  `files/` si faltan; probado tras `pm clear` con `tone60-fixed.mp3` (exit 0, XML
  inyectado y `files/playpy_lab.mp3` de 1,036,565 B). `cleanup.ps1` añade
  `-PreserveEvidence` para copiar `out/evidence` a `%TEMP%\playpy-evidence-<stamp>` antes
  de `-CleanLocal`; si la copia falla, no borra `lab/out`.

### 3.3 Lab 3 — Portada PNG 6000×6000 incrustada en MP3

- **Limitación de entorno:** no había `ffmpeg` en el host. Se generaron activos
  equivalentes con Python/Pillow y armado directo de bytes MP3:
  - `cover_6000.png`: PNG sólido rojo 6000×6000, 119,593 B, SHA-256
    `841c8507a92252ba1e2f4485e656cf9d268a603f33a6f657e3e13ed1a42e630a`.
  - `big_cover.mp3`: 327,842 B, ID3v2.3 con `TIT2=Big Cover Lab`, `TPE1=PlayPy Lab`,
    `TALB=Laboratorio`, `APIC` con el PNG anterior + audio; SHA-256
    `3e0277ba5d84820c3c2898a15baa97ee2e6971a90e5822f41577cd3566a4b11b`.
- La app leyó los metadatos correctamente y deduplicó la portada en
  `files/portadas/c_b9f96d44_119593.png` (mismo tamaño 119,593 B).
- Memoria (`dumpsys meminfo` vía `inspect-playpy.ps1`, build debug en emulador):

  | Estado | TOTAL PSS (KB) | TOTAL RSS (KB) |
  |---|---:|---:|
  | Línea base (cola sin portada, `portadas` vacío: 0 archivos) | **341,572** | **447,144** |
  | Portada gigante visible en la lista | **569,311** | **674,896** |
  | Tras tocar la pista (portada en el panel/lista) | **571,770** | **678,488** |

  Diferencia principal: **+227,739 KB (~222 MiB) de PSS** y **+229,784 KB (~224 MiB) de
  RSS** al mostrar la portada. Un bitmap RGBA de 6000×6000 son ~137 MiB; el aumento
  observado es mayor, por lo que probablemente hay más de una copia/textura o buffers
  intermedios. **No se hizo perfilado fino**, así que la causa exacta queda por confirmar.
- Contexto de código: el widget ya usa `Image.file(..., cacheWidth: (tam * 3).round())`
  (`lib/main.dart:1453-1457`); aun así el pico ocurre, lo que sugiere que el costo está en
  la decodificación (el motor puede asignar el bitmap grande antes de escalar) o en el
  cache de imágenes. En la fase de arreglo conviene perfilar antes de elegir la solución
  (miniaturas, límite de dimensiones al decodificar, validación de APIC, etc.).
- **Variabilidad y limitaciones de la medición:** valores de una build debug sobre
  emulador x86_64; el arranque en frío y el estado de la UI hacen variar la línea base
  (en otra corrida similar obtuvimos ~361 MB PSS). Comparar siempre contra una línea base
  tomada en el mismo build/estado y no como número absoluto.
- **Revalidación Fase 2 (build debug del repo `dcc12b3`):** mismo `big_cover.mp3`
  (327,842 B; SHA-256
  `3e0277ba5d84820c3c2898a15baa97ee2e6971a90e5822f41577cd3566a4b11b`), metadatos leídos
  (`Big Cover Lab` / `PlayPy Lab` / `Laboratorio`, `dur=26017`, `tam=327842`) y portada
  deduplicada en `files/portadas/c_b9f96d44_119593.png` (119,593 B). Memoria:

  | Estado | TOTAL PSS (KB) | TOTAL RSS (KB) |
  |---|---:|---:|
  | Línea base de la corrida (cola sin portada, `portadas` vacío) | **334,764** | **436,756** |
  | Portada gigante visible en la lista | **590,980** | **692,980** |
  | Tras tocar la pista (portada en el panel) | **574,344** | **662,664** |

  Diferencia línea base → portada en la lista: **+256,216 KB (~250 MiB) de PSS** y
  **+256,224 KB (~250 MiB) de RSS**; el PSS tras tocar la pista fue menor que en la lista
  (variación de GC/estado del emulador), pero ambos siguen muy por encima de la línea base.
  Evidencia: `06-lab3-big-cover.png`, `07-lab3-inspect-after-big-cover.txt`,
  `08-lab3-after-play.png`, `08-lab3-inspect-after-play.txt`.
- El `big_cover.mp3` de prueba tiene solo ~3.2 s de audio reproducible tras la primera
  cabecera (el `dur` de metadatos fue 26017 ms). Fue suficiente para el escenario de
  portada, pero no es un archivo de audio "limpio" de producción; el generador previsto
  sigue siendo `make-big-cover.ps1` con `ffmpeg`.
- **Perfilado y corrección (Fase 3.2, 2026-12-25):** build debug `2b1eb0b` y luego
  build debug con el cambio, mismo `big_cover.mp3`, emulador `Pixel_9` API 35.
  - Línea base sin portada (`tone60-fixed.mp3`): Native Heap Alloc 31,751 KB,
    Ashmem PSS 20 KB, TOTAL PSS 319,371 KB (`10-lab3b-baseline-meminfo.txt`).
  - Con `big_cover.mp3` visible en la lista y pausada: Native Heap Alloc 196,147 KB,
    Ashmem PSS 176,151 KB, TOTAL PSS 534,532 KB, SwapPss 195,314 KB
    (`11-lab3c-bigcover-list.png`, `11-lab3c-bigcover-list-meminfo.txt`).
  - **Aislamiento:** build temporal con `_caratula` sin `Image.file`
    (`12-lab3d-diag-ui-sin-portada.png`, sin píxeles de la portada): el pico siguió
    (Native Heap Alloc 194,803 KB, Ashmem PSS 194,501 KB, TOTAL PSS 590,540 KB) y
    `/proc/<pid>/maps` mostró **dos** mapeos `/dev/ashmem/bitmap` de 140,628 KB
    (~281,256 KB), equivalentes a dos bitmaps 6000×6000 ARGB_8888 (144,000,000 B
    cada uno). La decodificación de `Image.file` en la UI no era la causa principal.
  - **Causa raíz:** `audio_service 0.18.19` (`AudioService.java:175-243`,
    `loadArtBitmap`) usa `BitmapFactory.decodeFile` a resolución completa cuando
    `artDownscaleWidth`/`artDownscaleHeight` están en `-1` (default). Al fijar
    metadatos (`setMetadata`, `:786-807`) decodifica aunque esté en pausa y conserva
    el bitmap en `artBitmapCache`/`MediaMetadataCompat`/notificación
    (`putArtToMetadata` `:809-814`, `setLargeIcon` ~`:629-630`).
  - **Corrección aplicada:** `JustAudioBackground.init` con
    `artDownscaleWidth: _kPortadaAudioPx` y `artDownscaleHeight: _kPortadaAudioPx`
    (`lib/main.dart:31-37`); `_kPortadaAudioPx = 512` (`lib/main.dart:362-366`).
    `audio_service` calcula `inSampleSize` potencia de dos: `8` para 6000×6000 →
    bitmap 750×750 (~2,200 KB). No cambia `files/portadas` ni
    `metadatos_cache_v1.json` (sin incremento de versión de caché).
  - **Resultado (build debug recompilada, APK 167,404,204 B):** al cargar: Native
    Heap Alloc 51,834 KB, Ashmem PSS 93 KB, TOTAL PSS 325,472 KB; tras reproducir y
    pausar: Native Heap Alloc 51,205 KB, Ashmem PSS 223 KB, TOTAL PSS 242,974 KB
    (SwapPss 64,391 KB). `/proc/<pid>/maps`: dos mapeos `/dev/ashmem/bitmap` de
    2,200 KB en lugar de dos de 140,628 KB. Regresión OK: `cmd media_session
    dispatch play|pause` y `KEYCODE_MEDIA_PLAY_PAUSE` alternaron `PLAYING`/`PAUSED`
    con avance de posición; notificación en `com.ivan.musica.channel.audio` con
    `android.title=Big Cover Lab` y `android.largeIcon=Icon (Icon(typ=BITMAP
    size=126x126))`; la UI siguió mostrando la portada
    (`13-lab3e-fix-portada-512.png`). `flutter analyze`: 5 avisos preexistentes,
    ninguno en las líneas nuevas. Evidencia:
    `13-lab3e-fix-portada-512-meminfo.txt`, `13-lab3e-fix-pausa-meminfo.txt`,
    `13-lab3e-fix-regresion.txt`.
  - **Deuda residual:** el APIC se guarda a tamaño completo en `files/portadas` y la
    UI lo decodifica con `cacheWidth`; no hubo evidencia de pico por esa vía. Si se
    observa en equipos de poca RAM, evaluar validar/limitar el APIC o guardar una
    miniatura (implicaría incrementar la versión de la caché, `_v2`).

### 3.4 Lab 4 — APK release firmado con clave debug

- El repo firma el release con `signingConfig = signingConfigs.getByName("debug")`
  (`android/app/build.gradle.kts:32-38`).
- APK release de la copia temporal: 52,960,681 B; se copió a
  `build/app/outputs/flutter-apk/app-release.apk` (ignorado por git) para que
  `inspect-playpy.ps1` lo verificara.
- `apksigner` / `inspect-playpy.ps1`:
  - DN: `C=US, O=Android, CN=Android Debug`
  - SHA-256: `a51c07cdc28fea6279c359d838e13efbe7d81f0e9443cdf96d2c87112bba1108`
  - SHA-1: `c7bea0be3ac5c2e80bd2a9032b1c6bcee6fc307a`
  - MD5: `3d98776c166274579c20d9635be3cc42`
  - `[OK] La firma coincide con la esperada: CN=Android Debug`
- **Consecuencia:** el release no es apto para publicar/actualizar de forma segura; habrá
  que definir un keystore real y su gestión de secretos antes de distribuir.
- **Revalidación Fase 2 (release del repo `dcc12b3`):** `flutter build apk --release` desde
  el repo → 53,040,069 B (SHA-256
  `f74f139abc8d2af53c64c657a43138b5e99349d5d38d362231e87d2143750ade`). `apksigner`
  confirma `Signer #1 certificate DN: C=US, O=Android, CN=Android Debug`, SHA-256
  `a51c07cdc28fea6279c359d838e13efbe7d81f0e9443cdf96d2c87112bba1108`, SHA-1
  `c7bea0be3ac5c2e80bd2a9032b1c6bcee6fc307a`, MD5 `3d98776c166274579c20d9635be3cc42`;
  `inspect-playpy.ps1` marca `[OK] La firma coincide con la esperada: CN=Android Debug`.
  Evidencia: `09-lab4-inspect-release-signature.txt`. La corrección sigue siendo tarea de
  Fase 3.

### 3.5 Hallazgos de proceso a tener en cuenta al replicar

- **`FlutterSharedPreferences.xml` no existe hasta guardar una cola** (o inyectarla).
  `lib/main.dart:474-493` solo escribe si hay pistas/estado. Desde Fase 3.4
  `inject-queue.ps1` crea el `<map />` y `files/` automáticamente si faltan; el bootstrap
  manual de §4.6 queda como alternativa.
- **`cleanup.ps1 -CleanLocal` elimina `lab/out` completo**; desde Fase 3.4 usa
  `-CleanLocal -PreserveEvidence` para copiar `out/evidence` a
  `%TEMP%\playpy-evidence-<stamp>` antes de borrar. Si la copia falla, el script no borra
  `lab/out`. También puedes copiarla fuera manualmente (así se hizo en la Fase 2).
- **Screenshots en PowerShell 5.1:** usar `cmd.exe /c "adb ... exec-out screencap -p > archivo.png"`
  y verificar que el PNG empiece con `89 50 4E 47 0D 0A 1A 0A`; `>` de PowerShell no sirve.
- **`uiautomator dump`** puede devolver `null root node` justo tras un cambio de actividad
  o con la pantalla bloqueada. Solución: `input keyevent KEYCODE_WAKEUP`,
  `wm dismiss-keyguard`, esperar 1–2 s y reintentar; si hay un ANR del launcher, pulsa
  *Wait* o ciérralo.
- **`-no-audio`** en el emulador genera errores `pcmWrite ... I/O error` en logcat del
  hardware de audio; no impiden que `just_audio`/`audio_service` cambien de estado. Si
  necesitas oír audio, arranca el emulador sin `-no-audio`.
- **`adb shell 'dumpsys ... | grep "texto con :" '`** puede fallar por comillas dentro de
  `adb shell`; es más robusto volcar el `dumpsys` completo y filtrar en PowerShell.

---

## 4. Cómo replicar los laboratorios

### 4.0 Prerrequisitos

| Herramienta | Para qué | Nota |
|---|---|---|
| Windows PowerShell 5.1 | Ejecutar `lab/scripts/*.ps1` | Los scripts existentes son ASCII |
| `adb` (Platform-Tools) | Todo | Se autodetecta en `PATH`, `ANDROID_HOME`, `ANDROID_SDK_ROOT` o `%LOCALAPPDATA%\Android\Sdk` |
| Emulador Android o dispositivo propio | Ejecutar app y PoC | Recomendado AVD limpio; API 35/36; Android 15 probado |
| Flutter compatible con `sdk: ^3.14.3` | Compilar Play.py | Usado y verificado: **3.50.4 stable** (Dart 3.14.4); el `pubspec` pide `^3.14.3` |
| JDK 17+ | Gradle/Android | Usado: JBR de Android Studio (OpenJDK 25.0.2) |
| Android SDK Platform 36 y 37 | Compilar | App: `compileSdk = 37` (Fase 1); PoC: `compileSdk`/`targetSdk` 36 |
| Android SDK Build-Tools 36.0.0 | `aapt2`, `apksigner` | El script `inspect-playpy.ps1` lo busca |
| Gradle 9.5+ | Compilar el PoC sin wrapper | `lab/poc-mediabrowser` no versiona `gradlew` ni el jar |
| `ffmpeg` con `libmp3lame` | Generar activos del Lab 3 | Opcional si usas el fallback; **no estaba en el host de esta corrida** |

Variables de entorno usadas en los comandos (ajusta a tus rutas):

```powershell
$env:JAVA_HOME       = 'C:\Program Files\Android\Android Studio\jbr'
$env:ANDROID_HOME    = 'C:\Android\Sdk'
$env:ANDROID_SDK_ROOT= 'C:\Android\Sdk'
$env:PATH            = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:PATH"
$flutter             = '<ruta-al-flutter-3.50.4>\bin\flutter.bat'
$gradle              = '<ruta-gradle-9.5.0>\bin\gradle.bat'
$adb                 = "$env:ANDROID_HOME\platform-tools\adb.exe"
```

> Si tu `flutter --version` local es anterior y no cumple `sdk: ^3.14.3`, descarga una
> versión que sí cumpla; en esta ejecución se usó 3.50.4 en una carpeta temporal, sin
> reemplazar la instalación del sistema.

### 4.1 Preparar el emulador

Desde Android Studio crea un AVD (o usa uno existente) con Android 15/API 35 x86_64.
Para arrancarlo sin ventana (como se hizo aquí):

```powershell
& "$env:ANDROID_HOME\emulator\emulator.exe" -avd Pixel_9 `
  -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect
```

En otra terminal:

```powershell
& $adb devices -l
& $adb -s <serial> wait-for-device
& $adb -s <serial> shell getprop sys.boot_completed   # debe devolver 1
& $adb -s <serial> shell input keyevent KEYCODE_WAKEUP
& $adb -s <serial> shell wm dismiss-keyguard
```

El emulador de esta corrida expuso el serial típico `emulator-5554`. Sustituye `<serial>`
por el tuyo en todos los comandos (los scripts usan `-Serial` si hay más de un
dispositivo).

### 4.2 Verificar herramientas y estado del repo

```powershell
Set-Location '<ruta-del-repo>\play.py'
git rev-parse HEAD
git status --short
powershell -ExecutionPolicy Bypass -File .\lab\scripts\preflight.ps1 -Serial <serial>
```

`preflight.ps1` es de solo lectura y reporta adb, dispositivos, SDK, ffmpeg, java, gradle,
flutter y apksigner. La versión de referencia es la del commit indicado arriba
(`dcc12b3`, tras la Fase 1); si trabajas sobre otro commit anota el tuyo.

### 4.3 Compilar e instalar Play.py (debug) desde el repo

#### Ruta directa (vigente desde la Fase 1, commit `dcc12b3`)

Prerrequisito: Android SDK Platform 37 y Flutter 3.50.4 (o compatible con `sdk: ^3.14.3`).
Con el repo corregido no hacen falta copia temporal, parches a plugins ni
`dependency_overrides`:

```powershell
& $flutter pub get
& $flutter build apk --debug
& $adb -s <serial> install -r .\build\app\outputs\flutter-apk\app-debug.apk
& $adb -s <serial> shell monkey -p com.example.musica_app -c android.intent.category.LAUNCHER 1
```

> Si `flutter pub get` con Flutter 3.50.4 modifica fines de línea en `linux/` y
> `windows/`, revierte esos cambios con `git checkout -- linux macos windows` si no
> corresponden a tu trabajo.

Resultado de la revalidación Fase 2 (`dcc12b3`): `flutter build apk --debug` OK → APK
167,401,605 B; `flutter build apk --release` OK → 53,040,069 B (ver §2.5). Si `flutter`
no está en `PATH`, invoca la ruta completa de `flutter.bat` (en esta máquina se usó
`%TEMP%\opencode\flutter-3.50.4\flutter\bin\flutter.bat`).

#### Ruta histórica de la ejecución inicial (copia temporal; ya no es necesaria)

Se conserva como referencia de cómo se ejecutaron los Labs antes de la Fase 1:

Antes de `dcc12b3` el repo no compilaba por los tres errores de §2.2 y se seguía esta ruta:

1. **Copia temporal** de las fuentes necesarias (no copies `build/`, `.dart_tool/`, etc.):

   ```powershell
   $repo  = (Get-Location).Path
   $build = "$env:TEMP\opencode\playpy-build-src"
   Remove-Item -LiteralPath $build -Recurse -Force -ErrorAction SilentlyContinue
   New-Item -ItemType Directory -Path $build -Force | Out-Null
   Copy-Item "$repo\lib","$repo\assets","$repo\android","$repo\pubspec.yaml","$repo\pubspec.lock","$repo\analysis_options.yaml" -Destination $build -Recurse
   ```

2. **`compileSdk = 37`** en la app de la copia:

   ```powershell
   $f = "$build\android\app\build.gradle.kts"
   $t = [IO.File]::ReadAllText($f).Replace('compileSdk = flutter.compileSdkVersion', 'compileSdk = 37')
   [IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))
   ```

3. **Descargar dependencias en la copia** (esto llena el Pub cache):

   ```powershell
   Set-Location $build
   & $flutter pub get
   ```

4. **Copias parcheadas de plugins** en `$build\plugins_patched\`. Copia desde
   `%LOCALAPPDATA%\Pub\Cache\hosted\pub.dev\<nombre>-<versión>` y cambia solo su build
   Android:

   | Plugin (versión del lock) | Archivo a editar | Cambio |
   |---|---|---|
   | `file_picker-8.3.7` | `android\build.gradle` | `compileSdk 34` → `compileSdk 36` |
   | `audio_service-0.18.19` | `android\build.gradle.kts` | `compileSdk = 35` → `36` |
   | `audio_session-0.2.4` | `android\build.gradle.kts` | `compileSdk = 35` → `36` y aplicar Kotlin (ver abajo) |
   | `just_audio-0.10.6` | `android\build.gradle.kts` | `compileSdk = 35` → `36` |
   | `jni-1.3.0` | `android\build.gradle` | `compileSdk = 35` → `36` |
   | `jni_flutter-1.1.1` | `android\build.gradle` | `compileSdk = 35` → `36` |

   Para `audio_session`, en su `android\build.gradle.kts` cambia:

   ```kotlin
   plugins {
       id("com.android.library")
   }

   val agpMajor = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION.substringBefore('.').toInt()
   if (agpMajor < 9) {
      apply(plugin = "org.jetbrains.kotlin.android")
   }
   ```

   por:

   ```kotlin
   plugins {
       id("com.android.library")
       id("org.jetbrains.kotlin.android")
   }
   ```

   Los archivos escritos deben quedar UTF-8 sin BOM (en PowerShell:
   `[IO.File]::WriteAllText($f, $t, (New-Object System.Text.UTF8Encoding($false)))`).

5. **`dependency_overrides`** al final de `$build\pubspec.yaml`:

   ```yaml
   dependency_overrides:
     file_picker:
       path: plugins_patched/file_picker
     audio_service:
       path: plugins_patched/audio_service
     audio_session:
       path: plugins_patched/audio_session
     just_audio:
       path: plugins_patched/just_audio
     jni:
       path: plugins_patched/jni
     jni_flutter:
       path: plugins_patched/jni_flutter
   ```

6. **Actualizar lock de la copia y compilar**:

   ```powershell
   Set-Location $build
   & $flutter pub get
   & $flutter build apk --debug
   & $adb -s <serial> install -r "$build\build\app\outputs\flutter-apk\app-debug.apk"
   & $adb -s <serial> shell monkey -p com.example.musica_app -c android.intent.category.LAUNCHER 1
   ```

   Salida esperada: `√ Built build\app\outputs\flutter-apk\app-debug.apk` (en esta corrida
   ~165 MB). Verifica `run-as` (solo debe funcionar en debug):

   ```powershell
   & $adb -s <serial> shell run-as com.example.musica_app id
   & $adb -s <serial> shell 'run-as com.example.musica_app ls -la . shared_prefs files'
   ```

   > Si ejecutas `flutter pub get` con Flutter 3.50.4 directamente en el repo, se
   > regeneran archivos de `linux/`, `macos/` y `windows/`; si quieres dejar el repo como
   > estaba, revierte esos cambios con `git checkout -- linux macos windows`. En esta
   > corrida se revirtieron y el estado final quedó limpio.

   Esta ruta quedó **obsoleta** al aplicarse la Fase 1 (`dcc12b3`): `file_picker` pasó a
   `13.6.3` y `audio_session` se resuelve con el workaround de `android/build.gradle.kts`,
   así que no hay que copiar ni parchear plugins. Se documenta solo como historia de la
   primera ejecución.

### 4.4 Compilar e instalar el PoC (Lab 1)

```powershell
Set-Location '<ruta-del-repo>\play.py\lab\poc-mediabrowser'
& $gradle assembleDebug --console=plain
& $adb -s <serial> install -r .\app\build\outputs\apk\debug\app-debug.apk
```

Alternativa: abrir `lab/poc-mediabrowser` en Android Studio y pulsar **Run** (ver su
`README.md`, incluye plan B si el proyecto mínimo no sincroniza). En esta corrida el APK
midió 883,154 B y se instaló como `lab.playpy.poc`.

### 4.5 Ejecutar el Lab 1

1. Abre Play.py ya instalada; si no hay pistas, salta al Lab 2 para inyectar una (o
   agrega una pista local y reprodúcela).
2. Deja la app reproduciendo una pista. Para ello toca la fila de la pista en la lista.
   Verifica el estado de la sesión:

   ```powershell
   $ms = & $adb -s <serial> shell dumpsys media_session
   ($ms -split "`n") | Select-String 'com\.example\.musica_app/media-session|state=PlaybackState|metadata:'
   ```

   Debe aparecer `state=PlaybackState {state=PLAYING(3)...}` y `metadata: ...`.

3. En otra terminal deja el log del PoC:

   ```powershell
   & $adb -s <serial> logcat -c
   & $adb -s <serial> logcat -s PlayPyLab:I
   ```

4. Lanza el PoC:

   ```powershell
   & $adb -s <serial> shell monkey -p lab.playpy.poc -c android.intent.category.LAUNCHER 1
   ```

5. Con la pantalla en el PoC, pulsa **Conectar**. En esta ejecución los botones estaban
   en estas coordenadas para 1080×2424 (puedes usar `uiautomator dump` para localizarlos
   en tu emulador):

   | Botón | Coordenada (tap) |
   |---|---|
   | Conectar | `291 416` |
   | Pausa | `664 542` |
   | Play | `415 542` |

   ```powershell
   & $adb -s <serial> shell input tap 291 416
   ```

   Verifica en pantalla y logcat:

   ```text
   Conectando a com.example.musica_app/com.ryanheise.audioservice.AudioService
   onConnected: servicio accesible
   Root ID: root
   MediaController registrado en Handler main
   PlaybackState -> Estado: PLAYING (3), pos=... ms, speed=1.00
   Metadata -> Titulo: ... | Artista: ... | Album: ...
   ```

6. Pulsa **Pausa** y comprueba el cambio a `PAUSED (2)` tanto en el PoC como en
   `dumpsys media_session` y logcat (`TransportControls.pause() enviado`).

7. **Lab 1b (ejecutado en Fase 3.1, commit `2b1eb0b`):** con el manifest actual el
   servicio `AudioService` ya está en `android:exported="false"`; no hay que cambiar
   nada. Compila debug, instala, reproduce una pista y pulsa **Conectar** en el PoC.
   Debe mostrarse `onConnectionFailed` / `Conexion fallida (servicio no exportado o
   ausente)` y la app debe seguir reproduciendo y respondiendo a notificación y
   controles del sistema. Resultado y evidencia en §3.1. Si alguna vez se revierte el
   cambio, repetir este paso debe volver a dar `onConnected`.
8. **Lab 1c (endurecimiento del `MediaButtonReceiver`, emulador 2026-12-26):** con la
   build actual el receiver está en `android:exported="false"`. Con una pista sonando,
   usa los botones **Broadcast boton** / **Broadcast notif** del PoC extendido (paso 3 de
   `lab/README.md`, Lab 1c) y revisa `dumpsys activity broadcasts history`
   (`SKIPPED ... exported=false` / `Permission Denial ... not exported`). Repite los
   controles del paso 5 (teclas del sistema, `cmd media_session dispatch` y acciones de
   la notificación) y luego el paso 7 (Lab 1b). Resultados y evidencia en §3.1.

### 4.6 Ejecutar el Lab 2

#### Preparar `FlutterSharedPreferences.xml` en dispositivo limpio

> `inject-queue.ps1` ya crea `<map />` y `files/` automáticamente si faltan (desde Fase
> 3.4). Los pasos manuales siguientes quedan como alternativa si quieres preparar el XML
> por separado.

Si la app nunca guardó una cola, crea el archivo `<map />` con `run-as`:

```powershell
$tmp = "$env:TEMP\opencode\empty_prefs.xml"
[IO.File]::WriteAllText($tmp, "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>`n<map />`n", (New-Object System.Text.UTF8Encoding($false)))
& $adb -s <serial> shell am force-stop com.example.musica_app
& $adb -s <serial> push $tmp /data/local/tmp/empty_prefs.xml
& $adb -s <serial> shell chmod 644 /data/local/tmp/empty_prefs.xml
& $adb -s <serial> shell 'run-as com.example.musica_app mkdir -p shared_prefs'
& $adb -s <serial> shell 'run-as com.example.musica_app cp /data/local/tmp/empty_prefs.xml shared_prefs/FlutterSharedPreferences.xml'
& $adb -s <serial> shell rm /data/local/tmp/empty_prefs.xml
```

Alternativa sin bootstrap: reproduce una pista local y pausa desde la app; eso también
crea el archivo (pero requiere permiso de audio y una pista accesible). No lances la app
después del bootstrap hasta que el script haya inyectado y la haya relanzado.

#### Elegir un MP3 de prueba

- Para una prueba cómoda usa un MP3 propio de 30–60 s sin datos personales (así lo hicimos:
  un tono de ~65 s generado localmente). Evita música/portadas personales.
- `lab/scripts/make-big-cover.ps1` también produce un tono de 10 s; puede servir, aunque
  10 s es corto para automatizar el Lab 1 con calma.

#### Inyectar

```powershell
Set-Location '<ruta-del-repo>\play.py'
powershell -ExecutionPolicy Bypass -File .\lab\scripts\inject-queue.ps1 `
  -Mp3 .\lab\out\big-cover\tone.mp3 `
  -Serial <serial> -Yes
```

Sustituye `.\lab\out\big-cover\tone.mp3` por cualquier MP3 de prueba tuyo (30–60 s si
quieres margen para el Lab 1; o el `tone.mp3` de 10 s generado por `make-big-cover.ps1`). Salida esperada: `[OK] Cola inyectada...`, ruta del respaldo
y del XML inyectado, y comando de restauración. **Guarda la ruta del primer respaldo**
(es el estado original; los respaldos posteriores ya contienen inyecciones previas).

Verifica:

```powershell
Start-Sleep -Seconds 8
& $adb -s <serial> shell input keyevent KEYCODE_WAKEUP
& $adb -s <serial> shell wm dismiss-keyguard
& $adb -s <serial> shell 'run-as com.example.musica_app cat files/metadatos_cache_v1.json'
powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1 -Serial <serial>
```

Debes ver la app con título `PlayPy Lab`, `PlayPy Lab · 1 canciones`, la pista
`playpy_lab` / `files` y en `media_session` la descripción `playpy_lab, files, null`.

#### Restaurar

```powershell
powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 `
  -PrefsBackup .\lab\out\backups\<timestamp-primero> `
  -Serial <serial> -Yes
```

### 4.7 Ejecutar el Lab 3

#### Activos con la ruta prevista (`ffmpeg`)

Instala `ffmpeg` (por ejemplo `winget install --id Gyan.FFmpeg -e` y reabre la terminal),
verifica `ffmpeg -version` y ejecuta:

```powershell
powershell -ExecutionPolicy Bypass -File .\lab\scripts\make-big-cover.ps1 -Size 6000 -Force
Get-FileHash .\lab\out\big-cover\big_cover.mp3 -Algorithm SHA256
```

Salida por defecto: `tone.mp3`, `cover_6000.png` y `big_cover.mp3` en
`lab\out\big-cover\`. Anota tamaños/hashes.

#### Fallback ejecutado aquí (sin `ffmpeg`)

Se generaron activos equivalentes con Python 3 + Pillow y bytes MP3:

- `cover_6000.png`: `Image.new('RGB', (6000, 6000), (200, 30, 30)).save(..., 'PNG')`
  (119,593 B; hash en §3.3).
- `big_cover.mp3`: etiqueta ID3v2.3 con marcos `TIT2=Big Cover Lab`, `TPE1=PlayPy Lab`,
  `TALB=Laboratorio` y `APIC` (`image/png`, descripción `Big Cover Lab`) con el PNG;
  detrás, bytes de audio de un MP3 base corto repetido. Hash en §3.3.
- Si necesitas repetir el fallback sin `ffmpeg`, usa un MP3 base propio sin datos
  personales y arma el APIC como se indica; el generador previsto y versionado sigue
  siendo `make-big-cover.ps1`.

#### Medir memoria

1. Línea base con la app abierta, cola sin portada y `files/portadas` vacío:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1 -Serial <serial>
   ```

   Anota `TOTAL PSS` / `TOTAL RSS` y el conteo de `files/portadas`.

2. Inyecta el MP3 con carátula (si no lo hiciste ya):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inject-queue.ps1 `
     -Mp3 .\lab\out\big-cover\big_cover.mp3 -Serial <serial> -Yes
   ```

   Espera el escaneo (~10 s), despierta la pantalla y vuelve a ejecutar
   `inspect-playpy.ps1`. Revisa `metadatos_cache_v1.json` y `files/portadas` con `run-as`.

3. Opcional: toca la pista para abrir el reproductor/portada y vuelve a medir. Toma
   captura del estado. Toma nota de la diferencia contra la línea base, del dispositivo y
   que los valores son de build debug (no los presentes como "consumo real de release").

4. Restaura la cola original con el respaldo inicial (ver §4.8) y borra también
   `files/metadatos_cache_v1.json` y `files/portadas` si quieres dejar la app como nueva.

### 4.8 Ejecutar el Lab 4

1. Compila el release desde la raíz del repo (build directa vigente desde `dcc12b3`; la
   ejecución inicial usó la copia temporal):

   ```powershell
   Set-Location '<ruta-del-repo>\play.py'
   & $flutter build apk --release
   ```

2. El APK queda en `build\app\outputs\flutter-apk\app-release.apk` (ignorado por git), que
   es la ruta que espera `inspect-playpy.ps1`; no hay que copiarlo de otra ubicación.

3. Verifica la firma:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1 -Serial <serial>
   # o directamente:
   & "$env:ANDROID_HOME\build-tools\36.0.0\apksigner.bat" verify --print-certs .\build\app\outputs\flutter-apk\app-release.apk
   ```

   Salida esperada: `Signer #1 certificate DN: C=US, O=Android, CN=Android Debug` y
   `[OK] La firma coincide con la esperada: CN=Android Debug`.

### 4.9 Captura y sanitización de evidencia

- Guarda la evidencia en `lab/out/evidence/` mientras trabajas (ignorado por git).
- **Capturas correctas en PowerShell 5.1:**

  ```powershell
  $ev = 'lab\out\evidence'
  New-Item -ItemType Directory -Force $ev | Out-Null
  cmd.exe /c "`"$adb`" -s <serial> exec-out screencap -p > `"$ev\captura.png`""
  ```

  Verifica el encabezado PNG (`89 50 4E 47 0D 0A 1A 0A`) y que el tamaño sea razonable.
- **Logs y texto:** `adb logcat -d -s PlayPyLab:I | Out-File -Encoding utf8 archivo.log`
  (o captura a variable y escribe UTF-8 sin BOM).
- **Sanitiza** rutas de usuario (`C:\Users\...` → `<repo>`), seriales reales de
  dispositivos físicos, metadatos de pistas reales y cualquier token/cuenta. En esta
  corrida los `.txt` se guardaron con `<repo>` en lugar de la ruta local.
- Mapa de evidencia de la **revalidación Fase 2** (ver `lab/out/evidence/`):

  | Archivo | Contenido |
  |---|---|
  | `00-preflight.txt` | Salida de `preflight.ps1` (Flutter 3.50.4, SDK, Java, sin ffmpeg) |
  | `01-lab2-queue.png` | App con cola inyectada `PlayPy Lab` |
  | `02-inspect-after-inject.txt` | `inspect-playpy.ps1` línea base (PSS/RSS 334,764/436,756 KB; portadas 0) |
  | `03-lab1-playing.png` | App reproduciendo antes de abrir el PoC |
  | `04-lab1-poc-connected.png` | PoC conectado, metadatos y `PLAYING` |
  | `04-lab1-poc-connect.log` | Logcat `PlayPyLab` de conexión |
  | `05-lab1-poc-paused.png` | PoC tras pulsar Pausa (`PAUSED`) |
  | `05-lab1-poc-pause.log` | Logcat con `TransportControls.pause()` y `PAUSED` |
  | `06-lab3-big-cover.png` | App con la portada gigante |
  | `07-lab3-inspect-after-big-cover.txt` | Inspección con portada (PSS 590,980 KB / RSS 692,980 KB) |
  | `08-lab3-after-play.png` | App tras tocar la pista con la portada en el panel |
  | `08-lab3-inspect-after-play.txt` | Inspección tras tocar la pista (PSS 574,344 KB / RSS 662,664 KB) |
  | `09-lab4-inspect-release-signature.txt` | Sección de firma del release (`CN=Android Debug`) |
  | `RESUMEN.md` | Resumen sanitizado de la revalidación |

  La evidencia de la **ejecución inicial** (`38bd2e3`, copia temporal) se conserva aparte
  en `lab/out/evidence-lineabase-20261225/` (copia externa en
  `%TEMP%\opencode\playpy-evidence-lineabase-20261225`): mismos nombres de archivo con
  las cifras base (PSS 341,572 → 569,311 KB) y el `RESUMEN.md` original.

---

## 5. Limpieza y verificación

1. **Antes de limpiar**, conserva `lab/out/evidence` fuera de `lab/out` si la quieres
   guardar (porque `-CleanLocal` borra todo). Con `-PreserveEvidence` el script copia
   `out/evidence` a `%TEMP%\playpy-evidence-<stamp>` antes de borrar; si la copia falla,
   no borra `lab/out`. En la Fase 2 se copió manualmente a `%TEMP%` y se restauró después.
2. Restaura el **primer** respaldo y limpia el dispositivo:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 `
     -PrefsBackup .\lab\out\backups\<timestamp-primero> `
     -Serial <serial> -UninstallPoc -CleanLocal -PreserveEvidence -Yes
   ```

   El script restaura `shared_prefs/FlutterSharedPreferences.xml`, borra
   `files/playpy_lab.mp3`, temporales `/data/local/tmp/playpy_*`,
   `/sdcard/Download/PlayPyLab`, desinstala `lab.playpy.poc` y elimina `lab/out`.
3. Borra los artefactos de caché que el script no toca (creados por Labs 2/3):

   ```powershell
   & $adb -s <serial> shell am force-stop com.example.musica_app
   & $adb -s <serial> shell 'run-as com.example.musica_app rm -f files/metadatos_cache_v1.json'
   & $adb -s <serial> shell 'run-as com.example.musica_app rm -rf files/portadas'
   ```

4. Verifica el estado limpio:

   ```powershell
   & $adb -s <serial> shell 'run-as com.example.musica_app cat shared_prefs/FlutterSharedPreferences.xml'  # <map />
   & $adb -s <serial> shell pm list packages lab.playpy.poc   # vacío
   & $adb -s <serial> shell ls /data/local/tmp
   & $adb -s <serial> shell monkey -p com.example.musica_app -c android.intent.category.LAUNCHER 1
   # y comprueba en UI: "Tu música, sin conexión" / "Elegir carpeta de música"
   ```

5. Restaura el snapshot del emulador si lo tenías, o desinstala la app debug si ya no la
   necesitas. En esta corrida la app debug quedó instalada en estado vacío; el APK release
   de verificación quedó en `build/app/outputs/flutter-apk/app-release.apk` (ignorado).
6. Comprueba `git status --short`: debe mostrar solo tus archivos nuevos de `lab/` y
   `AGENTS.md`.

**Revalidación Fase 2 (lo que se ejecutó al final):** se restauró el respaldo inicial
`lab/out/backups/20261225-132950/FlutterSharedPreferences.xml` (`<map />`, 65 B), se
desinstaló `lab.playpy.poc` y se borraron con `run-as` `files/metadatos_cache_v1.json` y
`files/portadas`. No se usó `-CleanLocal` para conservar la evidencia en
`lab/out/evidence/`. La app se relanzó en estado vacío y `git status` no mostró artefactos
nuevos (solo `?? AGENTS.md` y `?? lab/`).

---

## 6. Decisiones y trabajo pendiente

**Cerrado en Fase 1 (`dcc12b3`):** compatibilidad de build. El repo compila debug/release
directamente con Flutter 3.50.4 (`compileSdk = 37`, `file_picker 13.6.3`, workaround KGP
para `:audio_session`). Ver §2.5.

**Cerrado en Fase 2:** Labs 1–4 re-ejecutados con la build del repo (`dcc12b3`), evidencia
nueva en `lab/out/evidence/` (`RESUMEN.md`) y documentación actualizada
(`lab/HALLAZGOS-Y-REPLICACION.md`, `lab/README.md`, `lab/PLAN-CORRECCION.md` y
`README.md` raíz).

**Cerrado en Fase 3.1 (`2b1eb0b`):** `AudioService` con `android:exported="false"`;
Lab 1b confirmó el rechazo del PoC (`onConnectionFailed`) sin regresión de reproducción,
notificación ni controles del sistema. `MediaButtonReceiver` se mantuvo `exported="true"`
según `audio_service 0.18.19`; **Fase 3.6 (`2026-12-26`):** pasó a
`android:exported="false"`. Lab 1c replicado en emulador con PoC (UID 10209): línea base
temporal `exported="true"` pausaba con `MEDIA_BUTTON(PAUSE)` y detenía/dejaba sin
notificación con `ACTION_NOTIFICATION_DELETE`; con `exported="false"` ambos broadcasts
quedan `SKIPPED` / `Permission Denial ... not exported`, reproducción y notificación
intactas, regresión de teclas/dispatch/acciones de notificación y Lab 1b OK. Pendiente:
`deleteIntent` desde UI y audífonos/Bluetooth en dispositivo físico.

**Cerrado en Fase 3.4 (`1d6ea57`):** `inject-queue.ps1` crea `<map />` y `files/` si
faltan; `cleanup.ps1 -PreserveEvidence` conserva `out/evidence` antes de `-CleanLocal`.

**Cerrado en Fase 3.2 (2026-12-25):** portada gigante (Lab 3). El perfilado mostró que
el pico venía de `audio_service` al decodificar el APIC 6000×6000 completo (dos bitmaps
ashmem de ~140,628 KB), no de `Image.file`/`cacheWidth`; se configuró
`artDownscaleWidth/Height = 512` en `JustAudioBackground.init` y Native Heap/Ashmem
volvieron a niveles de línea base. Detalle en §3.3 y `lab/PLAN-CORRECCION.md` §6.2.

**Pendiente (Fase 3, por orden de riesgo):**

1. **Firma release (Lab 4) — Alto.** Sustituir la firma debug por un keystore real con
   gestión de secretos fuera del repo (`key.properties`/CI); definir si el repo seguirá
   permitiendo builds release locales con debug (no recomendado para distribución).
   **Decisión del usuario (2026-12-25):** la app sigue en pruebas y no se ha publicado;
   no se configura keystore por ahora. Se mantiene `CN=Android Debug` como deuda conocida
   y se retoma antes de distribuir; no generar claves sin autorización.
2. **Herramientas del laboratorio - Bajo.** Hecho (2026-12-26). Se actualizó `cleanup.ps1` para borrar también `files/metadatos_cache_v1.json` y `files/portadas` cuando la app se ejecuta con `run-as` (probado en emulador); respaldos `lab/out/backups/20261225-132950` y `20261225-133209` quedan intactos; respaldos temporales borrados; `adb forward` retirados; emulador apagado.

3. **Plugins KGP (verificado 2026-12-25).** Sin advertencia de build. El `flutter build apk --debug` sobre el repo con Flutter 3.50.4 no mostró advertencia de "applies the Kotlin Gradle Plugin (KGP)"; todos los plugins son compatibles con built-in Kotlin o declaran KGP solo condicionalmente. El workaround `android.builtInKotlin=false` persiste por ahora; se documenta en `lab/PLAN-CORRECCION.md §6.5` para revisión posterior al actualizar plugins o Flutter.

4. **Selección de carpeta / SAF (2026-12-26).** `_elegirCarpetaInteligente` ya no usa `FilePicker.getDirectoryPath()` (deprecado). En iOS usa `FilePicker.pickDirectory()` (`uri.toFilePath()`) y conserva el escaneo + respaldo. En Android, el canal nativo `musica_app/dir` (`MainActivity.kt`, `elegirDirectorio`) abre `ACTION_OPEN_DOCUMENT_TREE` y mapea el tree URI del proveedor de almacenamiento externo a ruta local (primario; volúmenes extraíbles en API 30+ con `StorageManager`); luego escanea con `Directory.list(recursive)` y `READ_MEDIA_AUDIO`, con respaldo a `_seleccionarArchivos()` si la ruta no se resuelve o el listado falla. **Validación en emulador Pixel_9 API 35 (APK debug):** tras `pm clear` y conceder `READ_MEDIA_AUDIO` en el flujo, carpeta `/sdcard/PlayPyTest` con `muestra3s.mp3` (52,079 B, 6504 ms) y `tono60.mp3` (1,036,565 B, 64782 ms): la UI mostró "PlayPyTest · 2 canciones", `metadatos_cache_v1.json` con ambos (tamaño/mtime) y `SharedPreferences` con las rutas; `KEYCODE_MEDIA_PLAY` → `PlaybackState` PLAYING (position 1571 ms, metadata `muestra3s`); tras `am force-stop` y reabrir, la cola se restauró y reanudó por `tono60` (posición ~7.3 s). Sin errores en logcat. `run-as` confirmó lectura por UID app de `/sdcard/Download/PlayPyLab/tono60.mp3` (solo lectura directa; no se probó el flujo UI completo de Download). No probado: volumen SD real ni proveedores no locales (cubiertos por el fallback). La lectura SAF completa (canal `DocumentsContract` + copiar audios o adaptar `_Pista`) se evaluó y se pospuso. Validación iOS: solo estática (sin macOS/Xcode); sin incompatibilidades detectadas, con riesgos residuales de security-scope al listar y `UTType` para `.ogg`/`.opus`.

---

## 7. Referencias de código y configuración

| Ruta | Líneas | Para qué |
|---|---|---|
| `lab/README.md` | — | Guía base de los 4 labs y alcance ético |
| `lab/PLAN-CORRECCION.md` | — | Plan por fases y estado de Fases 1–3 |
| `lab/scripts/inject-queue.ps1` | — | Inyección de cola y formato de lista |
| `lab/scripts/inspect-playpy.ps1` | — | Inspección de paquete, prefs, files, PSS/RSS, media_session y firma |
| `lab/scripts/cleanup.ps1` | — | Restauración, borrado y desinstalación del PoC |
| `android/app/src/main/AndroidManifest.xml` | 39-47, 49-61 | `<service>` `AudioService` (`exported="false"` desde Fase 3.1) y `MediaButtonReceiver` (`exported="false"` desde Fase 3.6/Lab 1c) |
| `android/app/build.gradle.kts` | 9-10, 36-38 | `compileSdk = 37`; firma debug en release |
| `android/build.gradle.kts` | 22-30 | Workaround KGP puntual para `:audio_session` |
| `android/gradle.properties` | 4-6 | `android.newDsl=false`, `android.builtInKotlin=false` |
| `android/settings.gradle.kts` | 20-24 | Flutter plugin loader, AGP 9.3.1, Kotlin 2.4.20 |
| `pubspec.yaml` | 7, 16 | SDK `^3.14.3`; `file_picker: ^13.6.3` |
| `lib/main.dart` | 886-889, 946 | Llamadas a `FilePicker` adaptadas a v13 |
| `lib/main.dart` | 349-358 | Claves de `SharedPreferences`, cache de metadatos y portadas |
| `lib/main.dart` | 257-308 | `_guardarPortada` y `_leerLoteMetadatos` |
| `lib/main.dart` | 474-493 | `_guardarEstadoReproduccion` / `_guardarPersistencia` |
| `lib/main.dart` | 799-842 | `_restaurarCola` |
| `lib/main.dart` | 31-37, 362-366 | `artDownscaleWidth/Height` en `JustAudioBackground.init` y `_kPortadaAudioPx = 512` (Fase 3.2) |
| `lib/main.dart` | 1464-1468 | `Image.file` de portada con `cacheWidth` |
