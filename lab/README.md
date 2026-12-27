# Laboratorio de seguridad — Play.py

Laboratorio **reproducible y de solo laboratorio** para observar, en una build **debug
propia** de Play.py (`com.example.musica_app`), cuatro comportamientos relacionados con
el componente de audio y el almacenamiento local:

1. Un cliente externo (`MediaBrowser`) puede enlazar al `AudioService` exportado y
   controlar la reproducción.
2. La cola de reproducción puede alterarse modificando `FlutterSharedPreferences.xml`
   mediante `run-as` (posible solo en builds debug).
3. Un MP3 de prueba con una carátula PNG gigante incrustada permite medir el impacto en
   el escaneo de metadatos y la memoria.
4. El APK release de este repo se firma con la clave debug; se verifica con `apksigner`.

Todo el material del laboratorio vive en `lab/` y no modifica la app por sí mismo. La
corrección de compilación de la **Fase 1** (rama `fix/build-flutter-3.50.4`, commit
`dcc12b3`) sí tocó `android/app/build.gradle.kts`, `android/build.gradle.kts`,
`pubspec.yaml`/`pubspec.lock`, `lib/main.dart` y
`macos/Flutter/GeneratedPluginRegistrant.swift`; los Labs 1–4 se revalidaron con la build
compilada directamente desde ese commit (ver `HALLAZGOS-Y-REPLICACION.md` §2.5 y §3).

---

## Alcance y ética

- **Solo dispositivo o emulador propio**, con una build de Play.py compilada por ti en
  **debug** (`flutter run`).
- **No uses una biblioteca real** ni datos personales. Usa archivos de prueba generados
  por el laboratorio (`tone.mp3`, `big_cover.mp3`) o un MP3 sin información sensible.
- El PoC `lab/poc-mediabrowser` no debe apuntar a apps de terceros ni a servicios que no
  sean tuyos.
- Los scripts usan `adb`, `run-as`, `monkey` y modifican preferencias/archivos **solo** de
  la app indicada por `-Package`. No los ejecutes contra un dispositivo ajeno.
- Las evidencias pueden contener rutas y metadatos: **sanitízalas** antes de compartirlas
  (ver `docs/evidence-template.md`). `lab/out/` está ignorado por git.
- Desde Fase 3.1 (`2b1eb0b`) el `<service>` `AudioService` usa
  `android:exported="false"`; el `<receiver>` `MediaButtonReceiver` sigue
  `exported="true"` porque `audio_service 0.18.19` lo documenta así para los botones de
  medios del sistema. Si en el futuro se requiere Android Auto/asistentes u otro cliente
  externo, evalúa el impacto antes de reabrir el export.

---

## Requisitos

| Herramienta | Para qué | Notas |
|---|---|---|
| Windows PowerShell 5.1 | Ejecutar `lab/scripts/*.ps1` | Scripts solo ASCII; `$LASTEXITCODE` verificado en cada llamada nativa |
| `adb` (Android SDK Platform-Tools) | Todo el laboratorio | Se autodetecta en `PATH`, `ANDROID_HOME`, `ANDROID_SDK_ROOT` o `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe` |
| Android Studio + JDK 17+ | Compilar/ejecutar el PoC y la app | El PoC usa AGP `9.3.1` y Gradle `9.5.0-all`; `compileSdk`/`targetSdk` 36 |
| Flutter **3.50.4** (Dart 3.14.4) o compatible con `sdk: ^3.14.3` | Compilar Play.py | `environment: sdk: ^3.14.3`; `flutter pub get`; validado con 3.50.4 |
| Android SDK Platform 37 instalada | Compilar la app | `android/app/build.gradle.kts` fija `compileSdk = 37` (Fase 1); el PoC usa 36 |
| Emulador Android (recomendado) o dispositivo propio | Ejecutar app y PoC | Emulador con **snapshot limpio** antes de empezar |
| `ffmpeg` con `libmp3lame` | Lab 3 (opcional) | `sine`, `color`, `libmp3lame`, `-id3v2_version 3` |
| `apksigner` (Android SDK Build-Tools) | Lab 4 | Se busca en `PATH` o en `build-tools` del SDK |
| Gradle 9.5+ (opcional) | Fallback del PoC | Android Studio puede descargar la distribución del wrapper |

Todos los scripts aceptan `-Package` (por defecto `com.example.musica_app`) y `-Serial`
(si se omite, usa `ANDROID_SERIAL` o el único dispositivo en estado `device`). Si hay
varios dispositivos conectados debes indicar `-Serial`.

---

## Preparación del entorno

1. **Crea o elige un emulador propio** (recomendado) con Android reciente (API 35/36),
   imagen x86_64/arm64 según tu host, y guarda un **snapshot limpio** llamado por ejemplo
   `lab-limpio`. Si usas un dispositivo físico, asume que el laboratorio modificará
   preferencias y archivos de la app de prueba.
2. Instala/actualiza dependencias de Flutter desde la raíz del repo:

   ```powershell
   flutter pub get
   flutter devices
   ```

3. Prepara un MP3 de prueba **propio** en el dispositivo (puedes generarlo con el Lab 3
   o usar cualquier MP3 de prueba):

   ```powershell
   adb -s <serial> push .\lab\out\big-cover\tone.mp3 /sdcard/Download/PlayPyLab/tone.mp3
   ```

4. Compila y ejecuta Play.py en **debug**:

   ```powershell
   flutter run -d <serial>
   ```

   En la app, concede permiso de audio si lo pide, **reproduce una pista local** y pausa.
   Esto crea `shared_prefs/FlutterSharedPreferences.xml` y el directorio `files/`, que
   los Labs 2 y 3 necesitan. Alternativamente, `inject-queue.ps1` crea un `<map />` y
   `files/` si faltan (útil tras un `pm clear`).

5. Verifica herramientas y línea base:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\preflight.ps1
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1
   ```

   `preflight.ps1` es de solo lectura y reporta adb, dispositivos, SDK, ffmpeg, java,
   gradle, flutter y apksigner. `inspect-playpy.ps1` también es de solo lectura y muestra
   versión/flags/`codePath` del paquete, `shared_prefs` vía `run-as`, `files/`,
   conteo de `files/portadas`, `TOTAL PSS/RSS`, `media_session` y la firma del APK release
   si existe.

### Scripts disponibles

| Script | Tipo | Resumen |
|---|---|---|
| `lab/scripts/_common.ps1` | Librería | Autodetección de `adb`, SDK, serial, `apksigner`; helpers de ejecución |
| `lab/scripts/preflight.ps1` | Solo lectura | Reporte de herramientas y dispositivos |
| `lab/scripts/inspect-playpy.ps1` | Solo lectura | Inspección de la app, memoria, sesión de medios y firma del APK |
| `lab/scripts/make-big-cover.ps1` | Local | Genera `tone.mp3`, `cover_<size>.png` y `big_cover.mp3` con ffmpeg |
| `lab/scripts/inject-queue.ps1` | Modifica la app debug | Respalda preferencias e inyecta una cola de una pista; crea `<map />` y `files/` si faltan |
| `lab/scripts/cleanup.ps1` | Limpieza | Restaura respaldo, borra archivos del lab y opcionalmente desinstala/limpia; `-PreserveEvidence` conserva `out/evidence` |

`inject-queue.ps1` y `cleanup.ps1` piden confirmación salvo que pases `-Yes`.

### Nota sobre el formato de `List<String>` en `shared_preferences`

En `shared_preferences_android` 2.5.x (el bloqueado en `pubspec.lock`), una lista se
guarda como el prefijo fijo `VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu` seguido de `!` y
el **JSON compacto** de la lista. Versiones antiguas usaban el mismo prefijo seguido de
`base64(JSON)`. `inject-queue.ps1` detecta si la clave `flutter.cola_rutas_audio` ya
existente usa el formato antiguo `prefijo + base64(JSON)` y lo respeta; en caso contrario
escribe el formato actual `prefijo + ! + JSON`. Los enteros se escriben como `<long>` y
los booleanos como `<boolean value="...">`, que es lo que lee el plugin Android.

---

## Lab 1 — PoC MediaBrowser contra el servicio de audio (y mitigaciones 1b/1c)

**Objetivo:** comprobar si una app externa puede enlazar al servicio
`com.example.musica_app/com.ryanheise.audioservice.AudioService` y leer
metadatos/estado o controlar la reproducción.

- **Línea base (`38bd2e3` / `dcc12b3`):** el manifest declaraba `AudioService` con
  `android:exported="true"` y filtro `android.media.browse.MediaBrowserService`; el PoC
  conectaba y controlaba la reproducción. Para reproducir ese comportamiento, hazlo en
  una copia temporal del manifest con `exported="true"` y **no** dejes el cambio.
- **Estado actual desde Fase 3.1 (`2b1eb0b`):** `AudioService` está
  `android:exported="false"`; el PoC debe **fallar** al conectar (resultado de Lab 1b).

1. Abre `lab/poc-mediabrowser` en Android Studio (ver su `README.md`, incluido plan B si
   el proyecto mínimo no sincroniza).
2. Ejecútalo en el mismo emulador/dispositivo con Play.py debug abierta y una pista
   reproduciéndose.
3. Deja corriendo el log:

   ```powershell
   adb -s <serial> logcat -s PlayPyLab:I
   ```

4. En el PoC pulsa **Conectar** (paquete por defecto `com.example.musica_app`).
   - Con `exported="true"` (línea base): `onConnected`, `Root ID`,
     `MediaController registrado en Handler main`, título/artista/álbum y `PlaybackState`.
   - Con `exported="false"` (estado actual): `onConnectionFailed: el servicio rechazo la
     conexion (esperado si exported=false)` y en pantalla `Conexion fallida (servicio no
     exportado o ausente)`; sin metadatos ni `PlaybackState`.
5. **Regresión con el estado actual:** reproduce/pausa desde Play.py y desde los
   controles del sistema; la notificación y `cmd media_session dispatch play|pause` o
   `adb shell input keyevent KEYCODE_MEDIA_PLAY_PAUSE` deben seguir cambiando el estado
   entre `PLAYING` y `PAUSED`.
6. Pulsa **Desconectar** o cierra el PoC (`onDestroy` desconecta).

**Evidencia esperada:** captura del PoC (conectado en línea base o con el fallo en el
estado actual) y el `logcat` con las líneas de `PlayPyLab`; para la regresión, captura de
la app/notificación y la salida de `dumpsys media_session` o `cmd media_session dispatch`.

**Alcance:** si alguna vez se reabre el export, hazlo en una copia/rama temporal, valida
el impacto en Android Auto, asistentes y clientes legítimos, documenta el resultado y
revierte si no es una decisión aprobada.

**Limpieza del PoC:** `adb uninstall lab.playpy.poc` o
`cleanup.ps1 -UninstallPoc -Yes`.

### Lab 1c — `MediaButtonReceiver` no exportado (endurecimiento 2026-12-26)

**Objetivo:** comprobar que otra app tampoco puede enviar broadcasts explícitos al
`MediaButtonReceiver` (`ACTION_MEDIA_BUTTON` o `ACTION_NOTIFICATION_DELETE`) y que los
controles legítimos siguen funcionando.

- **Estado actual (`android/app/src/main/AndroidManifest.xml`):**
  `com.ryanheise.audioservice.MediaButtonReceiver` tiene `android:exported="false"`.
  `AudioService` sigue `exported="false"` (Lab 1b).
- **Motivo:** `audio_service 0.18.19` documenta el receiver con `exported="true"`; con
  `exported="false"` se cierra el vector de broadcasts explícitos de terceros (botones
  multimedia a ciegas y cierre de notificación). El sistema y el `PendingIntent` de la
  notificación pueden seguir entregándole eventos (identidad de la app).
- **Estado (replicación en emulador, 2026-12-26):** hecha con el PoC extendido
  (`lab.playpy.poc`, UID 10209) y build debug propia; ver evidencia `lab1c-*` en
  `lab/out/evidence/` y resultados en `lab/HALLAZGOS-Y-REPLICACION.md` §3.1.
  **Pendiente:** descarte de notificación desde la UI del sistema (`deleteIntent`) y
  audífonos/Bluetooth en dispositivo físico. En emulador, los botones del sistema van
  por `MediaSessionManager` y no usan el receiver.

Pasos (build debug propia en emulador/dispositivo propio):

1. Compila e instala la build debug y deja una pista reproduciéndose (Lab 2 o una
   carpeta local).
2. Verifica el manifest fusionado del APK:

   ```powershell
   & aapt2 dump xmltree build\app\outputs\flutter-apk\app-debug.apk --file AndroidManifest.xml |
     Select-String -Pattern 'MediaButtonReceiver' -Context 0,4
   ```

   Esperado: `android:exported=false`.
3. Intenta un broadcast explícito al receiver desde el shell (UID 2000) o desde el PoC
   extendido (`lab.playpy.poc`, botones **Broadcast boton** / **Broadcast notif**, que
   llaman `sendBroadcast` al componente
   `com.example.musica_app/com.ryanheise.audioservice.MediaButtonReceiver`):

   ```powershell
   & adb -s <serial> shell am broadcast -n com.example.musica_app/com.ryanheise.audioservice.MediaButtonReceiver -a android.intent.action.MEDIA_BUTTON
   & adb -s <serial> shell am broadcast -n com.example.musica_app/com.ryanheise.audioservice.MediaButtonReceiver -a com.ryanheise.audioservice.intent.action.ACTION_NOTIFICATION_DELETE
   ```

   - Esperado en `adb shell dumpsys activity broadcasts history`:
     `SKIPPED ... exported=false` o `Permission Denial: ... is not exported from uid ...`;
     la notificación y la reproducción no cambian.
   - Antes (línea base con `exported="true"`): el broadcast se entregaba.
4. **Regresión:** `input keyevent KEYCODE_MEDIA_PAUSE`/`KEYCODE_MEDIA_PLAY`,
   `cmd media_session dispatch pause|play` y la acción Pausa/Play de la notificación
   deben seguir alternando `PlaybackState` (`PLAYING`/`PAUSED`); la notificación
   (`channel=com.ivan.musica.channel.audio`) sigue presente.
5. **Repetir Lab 1b** (PoC MediaBrowser) para confirmar que el servicio sigue
   rechazando la conexión.

**Evidencia esperada:** manifest fusionado (extracto), salida de
`dumpsys activity broadcasts history` con el rechazo, `dumpsys media_session`
antes/después de las teclas/acción de notificación y nota de la prueba con
audífonos/Bluetooth reales.

**Resultado (2026-12-26, emulador API 35):** con línea base temporal `exported="true"`,
el PoC (UID 10209) pausó la reproducción con **Broadcast boton** (`PLAYING` → `PAUSED`)
y la detuvo/dejó sin notificación con **Broadcast notif** (`NONE`). Con el manifest
actual (`exported="false"`), ambos broadcasts quedan
`SKIPPED ... exported=false` / `Permission Denial ... is not exported from uid 10210`;
la reproducción sigue `PLAYING` y la notificación presente. Regresión OK: teclas
`KEYCODE_MEDIA_PAUSE`/`PLAY`, `cmd media_session dispatch pause|play`, acciones
Pausa/Play de la notificación y Lab 1b (`onConnectionFailed`). Evidencia:
`lab/out/evidence/lab1c-01-baseline-manifest-y-broadcast.txt`,
`lab1c-02-hardened-broadcast-bloqueado.txt`, `lab1c-03-regresion-controles.txt`.
Detalle en `lab/HALLAZGOS-Y-REPLICACION.md` §3.1.

---

## Lab 2 — Inyección de cola mediante `shared_prefs`

**Objetivo:** con una build debug propia (paquete depurable, `run-as` disponible),
inyectar una cola de una sola pista modificando `FlutterSharedPreferences.xml` y
observar cómo la app la adopta al arrancar.

Requisitos previos: app debug instalada y abierta al menos una vez. Si
`shared_prefs/FlutterSharedPreferences.xml` o `files/` no existen (por ejemplo, tras un
`pm clear`), `inject-queue.ps1` crea un `<map />` inicial y el directorio `files/`
automáticamente; también puedes prepararlos a mano con `run-as` como se describe en
`HALLAZGOS-Y-REPLICACION.md` §4.6.

1. Elige un MP3 de prueba (por ejemplo `lab/out/big-cover/tone.mp3` tras ejecutar el
   generador del Lab 3, o cualquier MP3 sin datos personales).
2. Ejecuta la inyección:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inject-queue.ps1 -Mp3 .\lab\out\big-cover\tone.mp3
   ```

   Añade `-Yes` para omitir la confirmación, `-Serial <serial>` si hay varios
   dispositivos y `-Package <pkg>` si tu build usa otro identificador.

3. Qué hace el script:
   - Verifica `run-as` (falla si la app no es debug). Si faltan
     `shared_prefs/FlutterSharedPreferences.xml` o `files/`, crea un `<map />` inicial
     y el directorio `files/` con `run-as`.
   - Fuerza la detención (`am force-stop`) de la app.
   - Respalda el XML crudo en `lab/out/backups/<timestamp>/FlutterSharedPreferences.xml`
     usando `cmd /c` para preservar los bytes.
   - Copia el MP3 a `/data/local/tmp/playpy_lab.mp3` y con `run-as` lo deja en
     `files/playpy_lab.mp3`.
   - Edita el XML con `System.Xml`/`XmlWriter` (UTF-8 sin BOM) y fija:
     - `flutter.cola_rutas_audio` → lista con `["/data/data/<pkg>/files/playpy_lab.mp3"]`
       (codificada según el formato detectado, ver nota anterior),
     - `flutter.titulo_biblioteca_audio` → `PlayPy Lab`,
     - `flutter.rep_indice` → `0`,
     - `flutter.rep_posicion_ms` → `0`,
     - `flutter.rep_aleatorio` → `false`,
     - `flutter.rep_repetir` → `0`.
   - Sube el XML resultante a `/data/local/tmp/playpy_prefs.xml`, lo copia con `run-as`
     a `shared_prefs/FlutterSharedPreferences.xml` mediante `cat >`, verifica y limpia
     los temporales de `/data/local/tmp`.
   - Lanza la app con `monkey` e imprime la ruta del respaldo y el comando de restauración.

4. Verifica en la app: el título debe decir `PlayPy Lab`, la cola debe contener la pista
   copiada y debe poder reproducirse. Comprueba también con:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1
   ```

   Debes ver `files/playpy_lab.mp3` en `files/` y la sesión de medios con la pista.

5. **Restaura** cuando termines (guarda antes la ruta impresa por el script):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 -PrefsBackup .\lab\out\backups\<timestamp> -Yes
   ```

**Evidencia esperada:** ruta del respaldo, resultado de `inspect-playpy.ps1` antes y
después, captura de la app con `PlayPy Lab`. No compartas el XML crudo sin sanitizar.

---

## Lab 3 — MP3 con carátula gigante

**Objetivo:** observar el costo de procesar metadatos/portadas cuando un MP3 incluye una
imagen PNG enorme en el tag APIC (por ejemplo 6000×6000).

1. Genera los archivos (requiere `ffmpeg` en `PATH`):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\make-big-cover.ps1 -Size 6000 -Force
   ```

   Salida por defecto en `lab/out/big-cover/`:
   - `tone.mp3`: tono de 10 s a 440 Hz, MP3 128 kbps (`libmp3lame`),
   - `cover_6000.png`: PNG sólido rojo de 6000×6000,
   - `big_cover.mp3`: `tone.mp3` con la carátula incrustada como APIC
     (`-c copy -id3v2_version 3`).

   El script imprime el tamaño de cada archivo. Usa `-OutDir <ruta>` para cambiarlo.

2. Toma una línea base de memoria con la app en ejecución (idealmente con la pista
   original o tras restaurar el respaldo) y anota el resultado de
   `inspect-playpy.ps1` (líneas `TOTAL PSS` / `TOTAL RSS`).
3. Introduce el MP3 grande en el laboratorio, por ejemplo inyectándolo como única pista:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inject-queue.ps1 -Mp3 .\lab\out\big-cover\big_cover.mp3 -Yes
   ```

   Alternativa: cópialo a `/sdcard/Download/PlayPyLab/big_cover.mp3` y selecciónalo
   desde la app (necesitarás restaurar la cola original al final).
4. Abre Play.py (el script `inject-queue` ya la lanza), observa el tiempo de carga/escaneo,
   posibles cuelgues o ANR y vuelve a ejecutar `inspect-playpy.ps1`. Puedes mirar el
   logcat general (`adb logcat -d`) o el Profiler de Android Studio para ver el pico de
   memoria/CPU.
5. Registra lo observado: aumento de PSS/RSS, latencia, frames perdidos o cierre. El
   resultado puede variar según el dispositivo; lo importante es documentar la medición
   y el hash del archivo (`Get-FileHash .\lab\out\big-cover\big_cover.mp3`).
6. Restaura las preferencias originales con `cleanup.ps1 -PrefsBackup ... -Yes`.

**Evidencia esperada:** tamaños de los archivos, hash de `big_cover.mp3`, salida de
`inspect-playpy.ps1` antes/después (`TOTAL PSS`/`TOTAL RSS`), y si aplica captura de
ANR/logcat o del Profiler.

---

## Lab 4 — Firma debug del APK release

**Objetivo:** verificar que el APK release generado por el proyecto se firma con la clave
debug porque `android/app/build.gradle.kts` usa `signingConfigs.getByName("debug")` en
`buildTypes.release` (no es una configuración apta para distribución real).

1. Genera el APK release (desde la raíz del repo):

   ```powershell
   flutter build apk --release
   ```

2. Ejecuta la inspección:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\inspect-playpy.ps1
   ```

   La sección **Firma del APK release** usa
   `apksigner verify --print-certs build\app\outputs\flutter-apk\app-release.apk`
   (el `apksigner` se localiza en el `PATH` o en las Build-Tools del SDK).

3. Resultado esperado: el certificado del firmante muestra
   `CN=Android Debug` (el script lo marca con `[OK]`). Si aparece otro CN, o si falta
   `apksigner`/el APK, anota la causa y revisa `preflight.ps1`.

**Evidencia esperada:** salida de `apksigner` con el DN del certificado y el tamaño del
APK. Explica por qué firmar un release con la clave debug es un riesgo si se distribuye.

---

## Evidencia a capturar

Usa `lab/docs/evidence-template.md` como base. Como mínimo captura:

- Contexto: fecha, commit, emulador/dispositivo (serial sanitizado), versión de Android,
  build debug, versión de la app y salida resumida de `preflight.ps1`.
- Lab 1 / 1b: en línea base, logcat `PlayPyLab`, captura de metadatos/estado y efecto de
  pausa; en el estado actual (`exported="false"`), mensaje de fallo del PoC y captura de
  la regresión de controles (`dumpsys media_session`, notificación).
- Lab 2: ruta del respaldo, `inspect-playpy.ps1` antes/después (secciones `shared_prefs`,
  `files/`, `portadas`), captura de la app con `PlayPy Lab`.
- Lab 3: tamaños y hash de `big_cover.mp3`, `TOTAL PSS/RSS` antes/después y observaciones.
- Lab 4: salida de `apksigner` con `CN=Android Debug`.

Sanitiza siempre: sin serial real, sin rutas de usuario, sin pistas de una biblioteca
real, sin capturas de notificaciones personales. Guarda evidencia en `lab/out/` (ignorado
por git) y copia solo lo sanitizado si necesitas compartirla.

---

## Limpieza

1. Si inyectaste una cola, restaura primero el respaldo (usa la ruta que imprimió
   `inject-queue.ps1`):

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 -PrefsBackup .\lab\out\backups\<timestamp> -Yes
   ```

2. Limpieza completa del dispositivo y de archivos locales:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 -UninstallPoc -CleanLocal -PreserveEvidence -Yes
   ```

   Esto fuerza la detención de la app, borra `files/playpy_lab.mp3`, los temporales
   `/data/local/tmp/playpy_*` y `/sdcard/Download/PlayPyLab`, desinstala
   `lab.playpy.poc` si existe y elimina `lab/out/` local. Con `-PreserveEvidence` se copia
   `lab/out/evidence` a `%TEMP%\playpy-evidence-<stamp>` antes de borrar; si la copia
   falla (o no pasas el switch), `-CleanLocal` borra todo el contenido de `lab/out/`.

3. Restaura el snapshot limpio del emulador (o desinstala Play.py debug si ya no la
   necesitas) y verifica que no queden archivos de laboratorio:

   ```powershell
   adb -s <serial> shell ls /data/local/tmp
   adb -s <serial> shell ls /sdcard/Download
   ```

   Si los Labs 2/3 generaron caché de la app, bórrala también con `run-as` (el script no
   la toca):

   ```powershell
   adb -s <serial> shell 'run-as com.example.musica_app rm -f files/metadatos_cache_v1.json'
   adb -s <serial> shell 'run-as com.example.musica_app rm -rf files/portadas'
   ```

4. Si solo quieres borrar los archivos locales generados por el laboratorio (por ejemplo,
   después de desconectar el dispositivo), ejecuta `cleanup.ps1 -CleanLocal -Yes`. Con un
   dispositivo conectado, `cleanup.ps1` también ejecuta la limpieza de archivos del
   laboratorio en ese dispositivo (fuerza-parada, `files/playpy_lab.mp3`,
   `/data/local/tmp/playpy_*` y `/sdcard/Download/PlayPyLab`).
