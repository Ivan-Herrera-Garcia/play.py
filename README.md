# Play.py

Reproductor de música local **offline-first** construido en **Flutter** con reproducción en segundo plano, integración nativa en pantalla de bloqueo / notificación, cola persistente y soporte automático de tema claro/oscuro según el sistema.

## Características

* **Reproducción 100% offline:** reproduce archivos locales (`.mp3`, `.m4a`, `.aac`, `.flac`, `.wav`, `.ogg`, `.opus`) mediante `just_audio` y `AudioSource.file`.
* **Reproducción en segundo plano y controles nativos:** integrado con `just_audio_background` para continuar reproduciendo al salir de la app o bloquear el dispositivo.
* **Portada por defecto en notificaciones:** materializa `assets/cover_default.png` en caché temporal (`path_provider`) y lo asigna a `artUri` en cada `MediaItem`.
* **Flujo híbrido de selección:** intenta escanear una carpeta completa con `FilePicker.platform.getDirectoryPath()` + `Directory.list()` (ideal en escritorio/rutas permitidas) y cae a selección múltiple (`pickFiles`) cuando la plataforma restringe el escaneo directo.
* **Gestión de cola persistente:** guarda la cola activa en `SharedPreferences`, permite agregar pistas sin duplicados, eliminar elementos con `Dismissible` y limpiar la cola.
* **Controles completos:** barra de progreso con *seek*, aleatorio (*shuffle*), anterior/siguiente, play/pausa, repetir (*off / all / one*) y caché en memoria de duraciones por pista (`mm:ss`).
* **Tema adaptable:** `ThemeMode.system` con `theme` (claro) y `darkTheme` (oscuro) basados en Material 3 (`Colors.deepPurple`).

## Stack técnico

* **Flutter / Dart** (`sdk: ^3.14.3`)
* `just_audio` (`^0.10.6`)
* `just_audio_background` (`^0.0.1-beta.17`)
* `file_picker` (`^8.1.2`)
* `permission_handler` (`^13.1.1`)
* `shared_preferences` (`^2.5.6`)
* `path` (`^1.9.1`) y `path_provider` (`^2.1.5`)
* `flutter_launcher_icons` (`^0.14.3`, `dev_dependencies`)

## Requisitos previos

1. Imagen por defecto en `assets/cover_default.png` y declarada en `pubspec.yaml`:
```yaml
flutter:
  uses-material-design: true
  assets:
    - assets/cover_default.png

```


2. **Android:**
* `MainActivity` heredando de `AudioServiceActivity` (`com.ryanheise.audioservice.AudioServiceActivity`).
* Permisos y servicio de `mediaPlayback` configurados en `android/app/src/main/AndroidManifest.xml`.


3. **iOS:**
* Background Mode **Audio, AirPlay, and Picture in Picture** (`UIBackgroundModes` -> `audio`) en `ios/Runner/Info.plist`.



## Instalación y ejecución

```bash
flutter pub get
dart run flutter_launcher_icons
flutter clean && flutter run

```

### Compilación para pruebas fuera del IDE

* **Android (APK release):**
```bash
flutter build apk --release

```


* **iOS (release / profile para lanzar desde el home screen):**
```bash
flutter run --release
# o para empaquetar:
flutter build ipa --release

```



## Limitaciones conocidas

* **Scoped Storage / Sandbox:** en Android moderno y iOS, el escaneo recursivo arbitrario de carpetas con `dart:io` puede ser bloqueado por el sistema; en esos casos se utiliza el respaldo de selección múltiple.
* **Duraciones en lista:** `_duraciones` se puebla en memoria conforme `just_audio` resuelve la duración de cada pista reproducida (las pendientes muestran `--:--`).
* **Archivos en la nube:** pistas no descargadas localmente pueden no existir en disco al validar `File(ruta).existsSync()`.

## Autor

Iván Herrera García — [GitHub](https://github.com/Ivan-Herrera-Garcia) · [LinkedIn](https://www.google.com/search?q=https://www.linkedin.com/in/bellkhen) · [Portafolio](https://www.google.com/search?q=https://ivan-hg.netlify.app)