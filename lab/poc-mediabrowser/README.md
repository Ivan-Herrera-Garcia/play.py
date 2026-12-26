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
  Anterior / Play / Pausa / Siguiente, estado y log en pantalla.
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
5. **Desconectar** quita el callback y cierra el `MediaBrowser`. `onDestroy` también desconecta.

## Resultado esperado antes y después de `exported="false"`

### Antes (estado actual del repo: `android:exported="true"` en el servicio)

Con la build debug de Play.py instalada y ejecutándose, otra app (el PoC) puede enlazar
al servicio exportado:

- `onConnected: servicio accesible`
- `MediaController registrado en Handler main`
- Se muestran título/artista/álbum del `MediaMetadata` y el `PlaybackState`.
- Los controles de transporte funcionan y se reflejan en la notificación de Play.py.

### Después (mitigación hipotética: `android:exported="false"` en el servicio)

Para comprobarlo en el laboratorio, en una copia desechable o rama temporal cambia en
`android/app/src/main/AndroidManifest.xml`:

```xml
<service
    android:name="com.ryanheise.audioservice.AudioService"
    android:exported="false"
    ... >
```

Recompila e instala la build debug (`flutter run`), vuelve a abrir el PoC y pulsa
**Conectar**. Desde otra app el enlace ya no está permitido; se espera alguna de estas
evidencias (según versión de Android y momento del fallo):

- `onConnectionFailed: el servicio rechazo la conexion ...` y en pantalla
  `Conexion fallida (servicio no exportado o ausente)`.
- `SecurityException` con un mensaje tipo
  `Not allowed to bind to service Intent { act=android.media.browse.MediaBrowserService cmp=com.example.musica_app/com.ryanheise.audioservice.AudioService }`,
  mostrado también en el `TextView` de estado.

> El cambio de `exported` es solo una práctica de laboratorio: no lo dejes aplicado en la
> app real sin evaluar el impacto en Android Auto, asistentes u otros clientes legítimos.
> Si lo hiciste en una copia temporal, revierte el manifest antes de continuar.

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
