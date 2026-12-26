# Play.py

Reproductor de música local **offline-first** construido en **Flutter**, con reproducción en segundo plano, controles nativos en pantalla de bloqueo / notificación, cola persistente y editable, metadatos reales (ID3) con carátulas, y una interfaz que se adapta a cada plataforma: estilo **glass** en iPhone y **Material 3** en Android.

El repositorio incluye además **`music.py`**, una herramienta en Python para descargar playlists a MP3 y llevarlas a la app (ver [Herramienta en Python](#herramienta-en-python-musicpy)).

## Características

### Reproducción
* **100% offline:** reproduce archivos locales (`.mp3`, `.m4a`, `.aac`, `.flac`, `.wav`, `.ogg`, `.opus`) con `just_audio` y `AudioSource.file`.
* **Segundo plano y controles nativos:** `just_audio_background` mantiene la música al salir de la app o bloquear el dispositivo, con controles en notificación y pantalla de bloqueo.
* **Manejo de interrupciones (`audio_session`):** pausa y reanuda con llamadas o alarmas, baja el volumen (*ducking*) con notificaciones breves y pausa al desconectar audífonos o Bluetooth.
* **Controles completos:** barra de progreso con *seek*, aleatorio, anterior/siguiente, play/pausa y repetir (*off / all / one*).

### Reanudar donde te quedaste
* Guarda la pista actual, la posición, el modo aleatorio y el modo de repetición.
* Al reabrir la app, la cola vuelve tal cual, en pausa y en el mismo segundo. El estado se guarda al cambiar de pista, al pausar, cada 5 s mientras suena y al enviar la app a segundo plano.

### Metadatos y carátulas
* Lee **título, artista, álbum, duración y carátula incrustada** de cada archivo (`audio_metadata_reader`), y los muestra en la lista, el panel de reproducción, la notificación y la pantalla de bloqueo.
* La lectura se hace por lotes en un *Isolate* (`compute`) con indicador de progreso, así que la interfaz no se congela con bibliotecas grandes.
* **Caché en disco:** los metadatos se guardan en un JSON y las carátulas se extraen una sola vez (deduplicadas por contenido). Solo la primera carga de una carpeta tarda; si un archivo cambia, se vuelve a leer.
* Si un archivo no tiene etiquetas, se usa el nombre del archivo y la carátula por defecto (`assets/cover_default.png`).

### Cola
* **Reordenar con arrastre** (ícono de tres rayas).
* **Agregar al final** o **reproducir a continuación** desde el botón de agregar; si la pista ya estaba en la cola, se mueve en lugar de duplicarse.
* **Pulsación larga** sobre una pista: reproducir a continuación, mover al final o quitar.
* **Deslizar** una pista hacia la izquierda para quitarla; botón para limpiar toda la cola.
* La cola es persistente (`SharedPreferences`).

### Selección de música
* **Flujo híbrido:** escanea una carpeta completa con `Directory.list()` cuando el sistema lo permite: en Android el selector SAF propio (`musica_app/dir` en `MainActivity.kt`) resuelve la carpeta elegida a su ruta local y escanea con `READ_MEDIA_AUDIO`; en iOS usa `FilePicker.pickDirectory()`. Si la carpeta no se puede resolver o listar (proveedor en la nube, volumen no soportado, sandbox/security-scope), cae a selección múltiple (`FilePicker.pickFiles`).

### Interfaz
* **iPhone:** estilo *glass* (desenfoque, translúcidos y bordes de luz), íconos Cupertino y scroll con rebote.
* **Android:** Material 3 con panel de reproducción elevado, botón de play expresivo y tarjetas tonales.
* Tema claro/oscuro automático (`ThemeMode.system`).

## Stack técnico

* **Flutter / Dart** (`sdk: ^3.14.3`)
* `just_audio` (`^0.10.6`)
* `just_audio_background` (`^0.0.1-beta.17`)
* `audio_session`
* `audio_metadata_reader`
* `file_picker` (`^13.6.3`)
* `permission_handler` (`^13.1.1`)
* `shared_preferences` (`^2.5.6`)
* `path` (`^1.9.1`) y `path_provider` (`^2.1.5`)
* `cupertino_icons`
* `flutter_launcher_icons` (`^0.14.3`, `dev_dependencies`)

## Requisitos previos

1. Imagen por defecto en `assets/cover_default.png`, declarada en `pubspec.yaml`:
   ```yaml
   flutter:
     uses-material-design: true
     assets:
       - assets/cover_default.png
   ```

2. **Android:**
   * `MainActivity` heredando de `AudioServiceActivity` (`com.ryanheise.audioservice.AudioServiceActivity`).
   * Permisos (`READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` hasta Android 12, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`) y servicio/receiver de `audio_service` en `android/app/src/main/AndroidManifest.xml` (`AudioService` y `MediaButtonReceiver` con `android:exported="false"`; ver Lab 1b/1c).

3. **iOS:**
   * Background Mode de audio en `ios/Runner/Info.plist`:
     ```xml
     <key>UIBackgroundModes</key>
     <array>
         <string>audio</string>
     </array>
     ```

4. **Compilación:** Flutter **3.50.4** (Dart 3.14.4) y Android SDK Platform **37**
   (`compileSdk = 37` en `android/app/build.gradle.kts`).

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

## Herramienta en Python (`music.py`)

Script complementario para armar tu biblioteca: lee una playlist (o un video) de YouTube y descarga el audio como MP3 usando [yt-dlp](https://github.com/Ivan-Herrera-Garcia/play.py/tree/main/python_scripts) y `ffmpeg`. Los archivos salen con nombres limpios, listos para abrirlos en Play.py.

### Requisitos

* Python 3.10 o superior.
* `ffmpeg` (obligatorio) y `deno` (recomendado: sin él YouTube suele responder con errores 403).
  ```bash
  # macOS
  brew install ffmpeg deno
  ```

### Instalar dependencias

```bash
python3 -m pip install -r requirements.txt
```

Contenido de `requirements.txt`:

```
yt-dlp[default]
```

### Uso

```bash
python3 music.py "https://www.youtube.com/playlist?list=<ID_DE_LA_PLAYLIST>" --out ./mp3 --max-items 20
```

### Opciones

| Opción | Descripción | Por defecto |
|---|---|---|
| `--out` | Carpeta de salida | `./audio_mp3` |
| `--state` | Archivo que recuerda lo ya descargado (evita duplicados) | `./state.json` |
| `--max-items` | Límite de videos por ejecución | `20` |
| `--bitrate` | Calidad del MP3 (128, 192, 320) | `192` |
| `--title-order` | `auto`, `artist-song` o `song-artist` según el formato de los títulos | `auto` |
| `--raw-title` | Conserva el título completo sin limpiarlo | desactivado |
| `--cookies-browser` | Usa las cookies de `chrome`, `firefox`, `safari`, `edge`, `brave`, etc. (ayuda contra el 403) | — |
| `--cookies-file` | Ruta a un `cookies.txt` (alternativa a la anterior) | — |
| `--client` | Clientes de YouTube a usar | `default web_safari` |
| `--sleep-min` / `--sleep-max` | Pausa aleatoria entre descargas (segundos) | `5` / `15` |
| `--verbose` | Log detallado de yt-dlp | desactivado |

### Cómo funciona

* **Nombres limpios:** quita paréntesis, "Video Oficial", "ft./feat." y el nombre del artista, y deja solo el título de la canción.
* **Reanudable:** `state.json` guarda los videos ya descargados. Si algo falla, se reintenta en la siguiente corrida sin repetir lo que ya está.
* **Cola:** la lista detectada se guarda en `queue.json`.
* **Radios y mixes** (`list=RD...`): se tratan como un solo video.

### Flujo completo con la app

1. Descarga tus canciones con `music.py` (carpeta `./mp3`).
2. Pásalas al teléfono: AirDrop o la app **Archivos** en iPhone; USB o Drive en Android.
3. Abre **Play.py** y toca el ícono de carpeta para elegir la carpeta (si el sistema no permite escanearla, selecciona las pistas).
4. Disfruta con cola, aleatorio y reproducción en segundo plano.

> **Uso responsable:** usa la herramienta solo con contenido que tengas derecho a descargar (tuyo, con licencia libre o con permiso de su autor). Respeta los términos de servicio de las plataformas y las leyes de derechos de autor de tu país.

## Limitaciones conocidas

* **Scoped Storage / Sandbox:** en Android moderno e iOS el escaneo recursivo de carpetas puede quedar restringido por el sistema. En Android solo se resuelven carpetas de almacenamiento local (interno y, en Android 11+, volúmenes extraíbles); proveedores en la nube u otros caen a la selección múltiple, igual que una carpeta protegida que no se pueda listar.
* **iOS y rutas temporales:** al seleccionar archivos, `file_picker` puede copiarlos a una carpeta temporal que el sistema limpia; si una cola restaurada pierde pistas, vuelve a seleccionarlas.
* **Aleatorio y orden de la cola:** con el aleatorio activo no se puede reordenar ni usar "a continuación" (el orden lo decide el reproductor); desactívalo para editar la cola.
* **Primera carga de carpetas grandes:** leer las etiquetas de miles de archivos tarda la primera vez; después se usa la caché.
* **Archivos sin etiquetas:** si un MP3 no trae metadatos, se muestra el nombre del archivo y la carátula por defecto.
* **Archivos en la nube:** pistas no descargadas localmente pueden no existir en disco al validar `File(ruta).existsSync()`.

## Contribuir y licencia

Proyecto open source: los issues y pull requests son bienvenidos. Agrega un archivo `LICENSE` con la licencia que prefieras (por ejemplo, MIT).

## Autor

Iván Herrera García — [GitHub](https://github.com/Ivan-Herrera-Garcia) · [LinkedIn](https://www.linkedin.com/in/bellkhen) · [Portafolio](https://ivan-hg.netlify.app)