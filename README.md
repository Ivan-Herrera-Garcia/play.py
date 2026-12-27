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
* **Temas:** claro / oscuro / sistema (`tema_modo`) y acento configurable (`Aurora`, `Océano`, `Bosque`, `Atardecer`; `tema_acento`). `Aurora` conserva la paleta curada original.
* **Portadas generativas:** para pistas sin carátula se dibuja una portada determinista (`Aurora`, `Vinilo` o `Monograma`) configurable y apagable (`portadas_generativas`, `portadas_estilo`); si está desactivado se usa `assets/cover_default.png`.
* **Visualizador opcional:** barras reactivas al audio en el panel (apagado por defecto, `visualizador_activo`). En Android usa `android.media.audiofx.Visualizer` sobre la sesión de `just_audio` y pide `RECORD_AUDIO` solo al activarlo; en iOS usa una animación sintética. No persiste datos del espectro.
* **Pantalla completa “Ahora suena”:** al tocar el encabezado del panel se abre una vista con portada animada, progreso y controles; el visualizador del panel se oculta para no duplicarlo.
* **Carátulas opcionales con Deezer:** apagado por defecto (`descargar_caratulas`); busca por artista/álbum en la API pública de Deezer por HTTPS con validación de tipo, dimensiones y tamaño antes de guardar la carátula.

#### Galería del rediseño (Pixel_9, Android 15)

Capturas reales del emulador Pixel_9 con Android 15. Cada tarjeta muestra la imagen con su título y una descripción breve; toca una imagen para verla a tamaño completo.

**Temas y reproductor**

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/01-inicio-oscuro.png" width="250" alt="Inicio en tema oscuro"><br>
      <sub><b>Inicio · oscuro</b><br>Tema oscuro con acento <i>Aurora</i>: cola con portadas generativas y aviso al agregar a la cola.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/05-inicio-claro.png" width="250" alt="Inicio en tema claro"><br>
      <sub><b>Inicio · claro</b><br>El mismo inicio en apariencia clara; el acento tiñe tarjetas, iconos y controles.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/03-ajustes.png" width="250" alt="Ajustes en tema oscuro"><br>
      <sub><b>Ajustes · oscuro</b><br>Apariencia, color de acento, portadas generativas, visualizador y descarga de carátulas.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/04-ajustes-claro.png" width="250" alt="Ajustes en tema claro"><br>
      <sub><b>Ajustes · claro</b><br>Los mismos ajustes en tema claro; cada cambio se aplica al instante y se guarda.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/02-ahora-suena.png" width="250" alt="Pantalla completa Ahora suena"><br>
      <sub><b>“Ahora suena”</b><br>Pantalla completa al tocar el encabezado del panel: portada grande animada, progreso y controles; se congela en pausa.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/09-ahora-suena-visualizador.png" width="250" alt="Ahora suena con visualizador"><br>
      <sub><b>“Ahora suena” con visualizador</b><br>El visualizador se dibuja a altura grande bajo la portada y se oculta el del panel para no duplicarlo.</sub>
    </td>
  </tr>
</table>

**Portadas generativas, visualizador y permisos**

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/11-portadas-vinilo.png" width="250" alt="Cola con portadas estilo Vinilo"><br>
      <sub><b>Portadas · Vinilo</b><br>Estilo Vinilo: disco con surcos para las pistas que no tienen carátula.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/12-portadas-monograma.png" width="250" alt="Cola con portadas estilo Monograma"><br>
      <sub><b>Portadas · Monograma</b><br>Estilo Monograma: la inicial de la pista sobre un fondo de color.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/08-visualizador-activo.png" width="250" alt="Visualizador activo en el panel"><br>
      <sub><b>Visualizador en el panel</b><br>Barras reactivas al audio real mientras suena la pista (Android).</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/06-visualizador-consentimiento.png" width="250" alt="Aviso antes de activar el visualizador"><br>
      <sub><b>Aviso del visualizador</b><br>Explica que Android pide micrófono para leer el espectro y que Play.py <b>no graba ni guarda audio</b>.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/07-permiso-microfono.png" width="250" alt="Permiso de micrófono de Android"><br>
      <sub><b>Permiso de micrófono</b><br>Diálogo estándar de Android; solo aparece al activar el visualizador.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/visual/10-caratulas-consentimiento.png" width="250" alt="Consentimiento para descargar carátulas"><br>
      <sub><b>Consentimiento de carátulas</b><br>Opt-in de Deezer: solo se envían artista y álbum, nunca tus archivos de audio.</sub>
    </td>
  </tr>
</table>

#### Qué hace cada ajuste

* **Apariencia (Sistema / Claro / Oscuro):** elige el modo del tema; `Sistema` sigue al dispositivo. Se guarda en `tema_modo` y se aplica de inmediato en toda la app.
* **Color de acento:** `Aurora` (violeta por defecto), `Océano`, `Bosque` y `Atardecer`. Cambia `ColorScheme.fromSeed`; `Aurora` conserva los secundarios/terciarios curados de `Paleta`. Se guarda en `tema_acento`.
* **Portadas generativas:** cuando una pista no tiene carátula, la app dibuja una portada determinista a partir de artista/álbum/título. Hay tres estilos: `Aurora` (degradados y ondas), `Vinilo` (disco con surcos) y `Monograma` (inicial de la pista). Se puede apagar (`portadas_generativas`); si se apaga, se usa `assets/cover_default.png`. El estilo se guarda en `portadas_estilo`. Las capturas muestran la misma cola con los tres estilos.
* **Visualizador:** barras reactivas al audio, **apagado por defecto** (`visualizador_activo`). Al activarlo en Android la app pide primero confirmación y luego el permiso de micrófono de Android: Android lo exige para leer el espectro del audio que suena, pero Play.py **no graba ni guarda sonido**; solo dibuja mientras la app está abierta. Se dibuja en el panel y a altura grande en “Ahora suena”. Si el dispositivo falla, se desactiva con aviso. En iOS no hay equivalente nativo: se usa una animación sintética sin permisos. Consume batería.
* **Descargar carátulas:** búsqueda opcional en la API pública de Deezer usando solo artista y álbum de tus pistas; **tus archivos de audio no se suben**. Está apagado por defecto (`descargar_caratulas`), pide consentimiento al activarlo y consulta `api.deezer.com` y su CDN por HTTPS con allowlist, timeouts, límites de tamaño y validación de tipo/dimensiones antes de guardar la carátula deduplicada en `portadas/` y actualizar `metadatos_cache_v1.json`. Si no hay coincidencia o hay error, se conserva la portada generativa. La notificación puede tardar en reflejar la carátula nueva hasta recargar la cola.
* **iOS:** conserva el camino visual *glass* (`GlassBox`, iconos Cupertino y scroll con rebote); no hay capturas de iOS en este repositorio porque no se dispone de macOS/Xcode.

### Descargas directas por URL
* Pantalla **Descargas** propia (desde `Agregar canciones` o el estado vacío).
* Acepta **solo URLs HTTPS directas** a archivos de audio (MP3, M4A/AAC, FLAC, OGG/Opus, WAV); no descarga de YouTube, Spotify ni servicios con DRM.
* Valida esquema HTTPS, puerto estándar, ausencia de credenciales, IPs privadas/locales (SSRF), redirecciones (máx. 5, revalidadas), `Content-Type`, **magic bytes**, nombre de archivo saneado y límite de **100 MB** por archivo.
* Hasta **2 descargas concurrentes**, con progreso, cancelación, reintento y errores en español.
* Se guardan en la **carpeta privada** de la app (`Documents/descargas/`), no en la carpeta pública del sistema; se pueden agregar a la cola o reproducir a continuación desde la misma pantalla.
* En **Android**, la descarga sigue en segundo plano mediante un `foreground service` tipo `dataSync` con notificación de progreso (requiere permiso de notificaciones en Android 13+; si se niega, solo continúa con la app abierta). En **iOS** continúa solo mientras la app está activa.
* **Uso responsable:** descarga únicamente contenido que tengas derecho a usar.

#### Capturas de Descargas (Pixel_9, Android 15)

<table>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/descargas/01-pantalla-descargas.png" width="250" alt="Pantalla de Descargas"><br>
      <sub><b>Pantalla de Descargas</b><br>Campo para la URL y lista de archivos ya descargados, con botones para reproducir a continuación o agregar a la cola.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/descargas/02-descarga-en-progreso.png" width="250" alt="Descarga en progreso"><br>
      <sub><b>Descarga en progreso</b><br>Porcentaje, tamaño descargado y botón para cancelar; al cancelar se borra el archivo parcial.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/descargas/03-notificacion-segundo-plano.png" width="250" alt="Notificación de descarga en segundo plano"><br>
      <sub><b>Progreso en segundo plano (Android)</b><br>Notificación del foreground service tipo dataSync; es genérica, sin URLs ni nombres de archivo.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <img src="docs/capturas/descargas/04-error-url.png" width="250" alt="Error de URL no HTTPS"><br>
      <sub><b>URL rechazada</b><br>Validación al instante: un enlace http:// muestra «Solo se admiten URLs HTTPS.» antes de descargar.</sub>
    </td>
    <td align="center" width="33%">
      <img src="docs/capturas/descargas/05-cola-con-descarga.png" width="250" alt="Canción descargada en la cola"><br>
      <sub><b>Canción en la cola</b><br>La pista descargada se agrega a la cola y queda lista para reproducir.</sub>
    </td>
    <td width="33%"></td>
  </tr>
</table>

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
   * Permisos (`READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` hasta Android 12, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, `RECORD_AUDIO` solo para el visualizador opcional, `INTERNET` para carátulas opcionales y descargas directas) y servicios/receiver de `audio_service` en `android/app/src/main/AndroidManifest.xml` (`AudioService` y `MediaButtonReceiver` con `android:exported="false"`; ver Lab 1b/1c), más el servicio no exportado `ServicioDescargas` (`foregroundServiceType="dataSync"`).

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
python3 -m pip install -r requirements.py
```

Contenido de `requirements.py`:

```
yt-dlp>=2025.1.1
certifi>=2024.12.14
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
* **Descargas directas:** solo links HTTPS a archivos de audio; no se extrae audio de YouTube, Spotify ni contenido con DRM. No hay reanudación por rangos: si cancelas o falla, el `.part` se borra y el reintento empieza de cero. Se guardan en almacenamiento privado de la app y se borran al desinstalar o limpiar datos.
* **Segundo plano en descargas:** en Android depende del permiso de notificaciones y del `foreground service` `dataSync` (sujeto a los límites de Android 15+); en iOS solo continúa con la app activa. Si se niega el permiso o la app se cierra, se limpian los temporales y se pierde el avance en curso.

## Contribuir y licencia

Proyecto open source: los issues y pull requests son bienvenidos. Agrega un archivo `LICENSE` con la licencia que prefieras (por ejemplo, MIT).

## Autor

Iván Herrera García — [GitHub](https://github.com/Ivan-Herrera-Garcia) · [LinkedIn](https://www.linkedin.com/in/bellkhen) · [Portafolio](https://ivan-hg.netlify.app)