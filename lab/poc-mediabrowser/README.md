# PoC MediaBrowser (Lab 1)

Cliente Android mínimo, **sin AndroidX ni dependencias externas**, que usa las API
de plataforma `android.media.browse.MediaBrowser` y `android.media.session.MediaController`
para conectarse al `AudioService` exportado por una build **debug propia** de Play.py
(`com.example.musica_app`) y observar metadatos/estado de reproducción, además de
enviar controles de transporte.

> Uso exclusivo en emulador o dispositivo propio con la app compilada en debug.
> No apuntes este PoC a apps de terceros ni a bibliotecas reales.

## Estructura

- `settings.gradle.kts`: repos `google()`, `mavenCentral()`, `gradlePluginPortal()` y
  plugin `com.android.application` versión `9.3.1`.
- `build.gradle.kts` raíz: declara el plugin sin aplicarlo.
- `gradle/wrapper/gradle-wrapper.properties`: Gradle `9.5.0-all`.
- `app/build.gradle.kts`: `namespace`/`applicationId` `lab.playpy.poc`,
  `compileSdk = 36`, `minSdk = 24`, `targetSdk = 36`, Java 17.
- `app/src/main/AndroidManifest.xml`: `<queries>` para
  `android.media.browse.MediaBrowserService`, `allowBackup="false"` y launcher exportado.
- `app/src/main/java/lab/playpy/poc/MainActivity.java`: interfaz programática (sin layout XML):
  campo de paquete (por defecto `com.example.musica_app`), botones Conectar / Desconectar /
  Anterior / Play / Pausa / Siguiente y Broadcast boton / Broadcast notif (Lab 1c, envían
  broadcasts explícitos al `MediaButtonReceiver`), estado y log en pantalla.
- `app/src/main/res/values/strings.xml`: `app_name`.

Tag de logcat: `PlayPyLab`.

## Abrir y sincronizar en Android Studio

1. Requisitos: Android Studio reciente con JDK 17 o superior, Android SDK Platform 36 y
   Build-Tools; conexión a internet la primera vez para descargar AGP `9.3.1` y Gradle
   `9.5.0-all`.
2. Ten la app Play.py instalada en **debug** en el emulador/dispositivo y ábrela al menos
   una vez (idealmente reproduce una pista local) para que el servicio de audio exista.
3. En Android Studio: **Open** → selecciona `lab/poc-mediabrowser` → espera el **Gradle Sync**.
   - Este repo no versiona `gradlew.bat` ni `gradle/wrapper/gradle-wrapper.jar`: Android
     Studio usa `gradle-wrapper.properties` para descargar Gradle `9.5.0-all`. Si tu
     instalación exige el wrapper completo, ejecuta `gradle wrapper` con un Gradle 9.5+
     instalado o define un Gradle local en *Settings → Build Tools → Gradle*.
4. Selecciona el mismo emulador/dispositivo que tiene Play.py y pulsa **Run 'app'**
   (o `gradlew.bat installDebug`).
5. Verifica el log por consola:

   ```powershell
   adb logcat -s PlayPyLab:I
   ```

## Plan B (fallback) si el proyecto mínimo no sincroniza

1. En Android Studio crea un proyecto nuevo **Empty Views Activity**, lenguaje **Java**,
   `minSdk 24` (el nombre del paquete puede ser `lab.playpy.poc`; si usas otro, ajusta el
   `package` de la primera línea de `MainActivity.java`).
2. Copia `lab/poc-mediabrowser/app/src/main/java/lab/playpy/poc/MainActivity.java` sobre
   el `MainActivity.java` del proyecto nuevo (misma ruta de paquete).
3. En el `AndroidManifest.xml` del proyecto nuevo agrega dentro de `<manifest>`, antes de
   `<application>`:

   ```xml
   <queries>
       <intent>
           <action android:name="android.media.browse.MediaBrowserService" />
       </intent>
   </queries>
   ```

   y en `<application>` agrega `android:allowBackup="false"`. No necesitas layout XML:
   `MainActivity` construye toda la interfaz por código.
4. Sincroniza y ejecuta la app.

## Uso

1. Deja el campo de paquete en `com.example.musica_app` (o el paquete de tu build debug).
2. Pulsa **Conectar**. El PoC crea un `ComponentName(pkg, "com.ryanheise.audioservice.AudioService")`
   y llama `MediaBrowser.connect()`.
3. Al conectar verás en pantalla y en logcat:
   - `onConnected: servicio accesible`
   - `Root ID: ...`
   - `MediaController registrado en Handler main`
   - `Metadata -> Titulo: ... | Artista: ... | Album: ...`
   - `PlaybackState -> Estado: ...`
4. Pulsa **Play**, **Pausa**, **Siguiente** o **Anterior** para enviar `TransportControls`.
   El estado observado debe cambiar (por ejemplo `PAUSED` / `PLAYING`).
5. **Broadcast boton** / **Broadcast notif** (Lab 1c) envían desde el UID del PoC un
   broadcast explícito a `com.ryanheise.audioservice.MediaButtonReceiver`:
   `android.intent.action.MEDIA_BUTTON` con `KeyEvent(KEYCODE_MEDIA_PAUSE)` y
   `com.ryanheise.audioservice.intent.action.ACTION_NOTIFICATION_DELETE`. El log muestra
   `Broadcast ... (uid N)` y `sendBroadcast(...) ejecutado (entrega asincrona)`.
6. **Desconectar** quita el callback y cierra el `MediaBrowser`. `onDestroy` también desconecta.

## Resultado esperado antes y después de `exported="false"`

### Antes (línea base histórica: `android:exported="true"` en el servicio)

Con la build debug de Play.py instalada y ejecutándose, otra app (el PoC) puede enlazar
al servicio exportado:

- `onConnected: servicio accesible`
- `MediaController registrado en Handler main`
- Se muestran título/artista/álbum del `MediaMetadata` y el `PlaybackState`.
- Los controles de transporte funcionan y se reflejan en la notificación de Play.py.

### Después (mitigación aplicada en Fase 3.1, commit `2b1eb0b`)

`android/app/src/main/AndroidManifest.xml` declara el servicio con:

```xml
<service
    android:name="com.ryanheise.audioservice.AudioService"
    android:exported="false"
    ... >
```

El `<receiver>` `MediaButtonReceiver` se conserva `exported="true"` porque
`audio_service 0.18.19` lo documenta así para los botones de medios del sistema.

Con la build debug actual (recompilada e instalada) y Play.py reproduciendo una pista,
al pulsar **Conectar** en el PoC se observó:

- `onConnectionFailed: el servicio rechazo la conexion (esperado si exported=false)` y
  en pantalla `Conexion fallida (servicio no exportado o ausente)`.
- Sin metadatos ni `PlaybackState` en el PoC.
- Regresión OK: `cmd media_session dispatch play|pause` y
  `input keyevent KEYCODE_MEDIA_PLAY_PAUSE` siguen alternando `PLAYING`/`PAUSED`; la
  notificación sigue presente.

(Según la versión de Android y el momento del fallo puede aparecer también una
`SecurityException` como
`Not allowed to bind to service Intent { act=android.media.browse.MediaBrowserService cmp=com.example.musica_app/com.ryanheise.audioservice.AudioService }`.)

> Si alguna vez necesitas reproducir el comportamiento anterior para una prueba,
> hazlo en una rama/copia temporal con `exported="true"` y revierte después. El estado
> actual del repo es `exported="false"` de forma intencional.

### Lab 1c — `MediaButtonReceiver` no exportado (Fase 3.6)

- **Línea base (`exported="true"` temporal en el receiver):** con Play.py reproduciendo
  una pista y el PoC abierto, **Broadcast boton** (KeyEvent PAUSE) pausa la reproducción
  (`PlaybackState` → `PAUSED`) y **Broadcast notif** llega al receiver.
- **Estado actual (`exported="false"` en el receiver):** los mismos botones no cambian
  la reproducción ni la notificación; `adb shell dumpsys activity broadcasts history`
  muestra el broadcast `SKIPPED ... exported=false` o
  `Permission Denial: ... is not exported from uid <uid del PoC>`. El log del PoC sí
  registra el envío y su UID.
- Pasos completos y regresión: `lab/README.md` (Lab 1c).
- **Replicación (2026-12-26, emulador API 35):** con `exported="true"` temporal,
  **Broadcast boton** pausó (`PLAYING` → `PAUSED`) y **Broadcast notif** detuvo/dejó sin
  notificación; con el estado actual (`exported="false"`), ambos quedan
  `SKIPPED ... exported=false` / `Permission Denial ... is not exported from uid 10210`
  sin efecto. Evidencia `lab/out/evidence/lab1c-*`; pendiente audífonos/Bluetooth reales
  y `deleteIntent` desde la UI.

## Otras causas de fallo esperadas

- Paquete incorrecto o app no instalada: `onConnectionFailed` o excepción al conectar.
- App nunca abierta / servicio no inicializado: conexión sin sesión activa; abre Play.py
  y reproduce una pista antes de conectar.
- Android 11+ sin `<queries>`: el sistema oculta el servicio y la conexión falla aunque
  esté exportado; por eso el manifest del PoC incluye el bloque `queries`.
- Build release de Play.py: el PoC puede conectar si el servicio sigue exportado, pero el
  flujo de laboratorio está pensado para debug propia (y el Lab 2 depende de `run-as`).

## Limpieza

Al terminar el Lab 1, desinstala el PoC:

```powershell
adb uninstall lab.playpy.poc
# o:
powershell -ExecutionPolicy Bypass -File .\lab\scripts\cleanup.ps1 -UninstallPoc -Yes
```
