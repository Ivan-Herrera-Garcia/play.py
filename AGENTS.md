
# AGENTS.md

## Versión
- **Versión:** 1.1.0
- **Fecha:** 2026-12-27
- **Autor:** Quetzal (Arquitecto de Software)

## Comandos

- Dependencias: `flutter pub get`
- Verificación única disponible: `flutter analyze` (usa `flutter_lints`; `analysis_options.yaml` excluye `build/` y las carpetas de plataforma). **No hay carpeta `test/`**; no inventes `flutter test`.
- Ejecutar: `flutter run` · APK: `flutter build apk --release` · iOS: `flutter build ipa --release`
- Iconos de app: `dart run flutter_launcher_icons` (lee `flutter_launcher_icons` de `pubspec.yaml`; fuentes en `assets/app_icon*.png`: icono completo, fondo, foreground transparente y monocromo; `assets/cover_default.png` es solo portada por defecto).
- Python (desde `python_scripts/`): `python -m pip install -r requirements.py` y luego `python music.py "<url>" --out ./mp3 --max-items 20`. El archivo de dependencias se llama **`requirements.py`**, no `requirements.txt` (el `README.md` raíz está desactualizado en ese detalle). Requiere `ffmpeg` y (recomendado) `deno` en el `PATH`. `state.json`, `queue.json` y `./audio_mp3` se crean relativos al directorio actual.

## Arquitectura

- `lib/main.dart` contiene el bootstrap, la pantalla principal/cola y el estado del reproductor. Módulos extraídos: `lib/tema/tema.dart` (tokens y tema), `lib/modelos/pista.dart` (`Pista`), `lib/ui/widgets_base.dart` (widgets base), `lib/ui/portadas.dart` (portadas generativas) y `lib/descargas/` (feature de descargas: `validador_url.dart`, `cliente_descarga.dart`, `almacen_descargas.dart`, `errores.dart`, `foreground_descarga.dart`, `pantalla_descargas.dart`). Al agregar código nuevo, prefiere un módulo en vez de inflar `main.dart`.
- `package:material_ui` está en `pubspec.yaml`, pero `main.dart` sigue importando `package:flutter/material.dart`; no mezcles tipos `ThemeData`/widgets entre ambos paquetes (los tipos no son compatibles). Los archivos nuevos usan `flutter/material.dart` con `// ignore: deprecated_member_use` y `// TODO` de migración.
- Identificadores, comentarios y textos de UI están en **español**; los helpers/clases privados usan prefijo `_`. Mantén el idioma y el estilo.
- Solo **Android e iOS** están configurados de verdad. `linux/`, `macos/`, `web/` y `windows/` son scaffolding de `flutter create`; no asumas que compilan ni que la reproducción en segundo plano funcione ahí.
- `.metadata` marca `lib/main.dart` y `ios/Runner.xcodeproj/project.pbxproj` como *unmanaged* para `flutter migrate`: no reorganices el proyecto como si fuera un template estándar.

### Flujo híbrido de selección

- El flujo de selección de música (`_elegirCarpetaInteligente` + `_seleccionarArchivos`) debe funcionar en **Android e iOS**.
- En Android, `_elegirCarpetaInteligente` llama al canal nativo `musica_app/dir` (`MainActivity.kt`, `elegirDirectorio`), que abre `ACTION_OPEN_DOCUMENT_TREE` y mapea el tree URI SAF a una ruta local (volumen primario y, en API 30+, volúmenes extraíbles); luego escanea con `Directory.list(recursive)` usando `READ_MEDIA_AUDIO`. Si el proveedor no es local (nube), no se puede resolver la ruta o el listado falla, se avisa y cae a `_seleccionarArchivos()`. No se lee el árbol por SAF ni se copian archivos.
- En iOS, `pickDirectory()` devuelve un `file://`; se intenta escanear con `Directory.list(recursive)` y, si el sandbox/security-scope lo impide, cae a `_seleccionarArchivos()`. La selección múltiple es el respaldo en todas las plataformas.
- La validación del flujo debe hacerse en ambas plataformas cuando se tenga acceso a un simulador/emulador iOS.

**Nota:** La validación de iOS está pendiente porque no se dispone de un simulador o dispositivo iOS disponible para pruebas.

## Convenciones de UI

- El look se bifurca por plataforma con `_ios(context)` y `_icono(context, material, cupertino)`: **iOS = estilo glass** (`GlassBox`, iconos Cupertino, `BouncingScrollPhysics`) y **Android = Material 3** (superficies tonales, iconos Material). Cualquier widget/icono nuevo debe respetar ambos caminos.
- `_tema(brillo, acento)` usa `ColorScheme.fromSeed` con el acento elegido (`Aurora` `0xFF6C47FF` por defecto) y `ThemeMode` persistido (`tema_modo`); `Aurora` conserva secundarios/terciarios curados en `Paleta`.
- El panel flotante reserva `_kAlturaPanel` (280) al final de la lista, más `_kAlturaVisualizador` (42) cuando el visualizador está activo; si cambias el panel o el visualizador, ajusta esas constantes.
- Pantalla completa "Ahora suena": se abre tocando el encabezado del panel (chevron arriba); muestra la portada grande animada mientras reproduce (fase en los `CustomPainter` para Aurora/Vinilo/Monograma y respiración para fotos), reutiliza `_VisualizadorAudio` con altura grande si está activo y oculta el del panel mientras la ruta está abierta para no duplicar el `Visualizer`; en pausa la animación se congela y respeta `MediaQuery.disableAnimations`.

## Configuración nativa que no debes romper

- `android/.../MainActivity.kt` debe seguir heredando de `AudioServiceActivity` (`com.ryanheise.audioservice`), y `AndroidManifest.xml` conserva permisos (`READ_MEDIA_AUDIO`, `READ_EXTERNAL_STORAGE` maxSdk 32, `WAKE_LOCK`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `FOREGROUND_SERVICE_DATA_SYNC`, `POST_NOTIFICATIONS`, `RECORD_AUDIO` solo para el visualizador opcional, `INTERNET` para carátulas/descargas; `usesCleartextTraffic="false"`) y servicio/receiver de `audio_service` (ambos con `android:exported="false"`: `AudioService` desde Lab 1b y `MediaButtonReceiver` desde Lab 1c; no revertir sin repetir el laboratorio). También existe el servicio no exportado `ServicioDescargas` (`foregroundServiceType="dataSync"`, `stopWithTask="false"`), que solo mantiene vivo el proceso y muestra progreso/porcentaje genérico en la notificación (canal `com.ivan.musica.channel.descargas`, ID `4712`); no recibe URLs ni nombres de archivo. `MainActivity.kt` registra `musica_app/dir` (`elegirDirectorio`), los canales del visualizador (`musica_app/visualizador` con `iniciar`/`detener` y `musica_app/visualizador_datos` por `EventChannel`) y `musica_app/descargas_fondo` (`iniciar`/`actualizar`/`detener`/`consumirInterrupcion`); mantén `super.configureFlutterEngine(...)`, el reenvío de `onActivityResult` a `super` para los demás request codes y libera el `Visualizer` en `onPause`/`onStop`/`onDestroy`/`cleanUpFlutterEngine`. En `cleanUpFlutterEngine` también se detiene `ServicioDescargas`; `onTaskRemoved`/`onTimeout` del servicio lo detienen y marcan interrupción (ver revisión de Kukulkán sobre FGS `dataSync`).
- `ios/Runner/Info.plist` requiere `UIBackgroundModes` con `audio`.
- `main()` inicializa `AudioSession` y `JustAudioBackground.init(...)` antes de `runApp`; el canal de notificación Android es `com.ivan.musica.channel.audio`.

## Persistencia y caché

- `SharedPreferences` guarda las rutas de la cola y el estado de reproducción (constantes `_k*Key` en `main.dart`). El estado se restaura en pausa; al agregar/quitar/reordenar pistas hay que actualizar a la vez la lista local `_pistas` y el `AudioPlayer` (son dos fuentes que deben quedar sincronizadas). También guarda las preferencias de tema (`tema_modo`, `tema_acento`), de portadas generativas (`portadas_generativas`, `portadas_estilo`), del visualizador (`visualizador_activo`) y de descarga de carátulas (`descargar_caratulas`), leídas en `main()` antes de `runApp()`.
- Portadas sin carátula: `_PortadaGenerativa` (`CustomPainter` determinista con estilos Aurora/Vinilo/Monograma) se usa en cola y panel cuando `portadas_generativas` está activo; si se desactiva vuelve el fallback anterior y la notificación sigue usando `cover_default.png`.
- Visualizador opcional: switch en Ajustes apagado por defecto (`visualizador_activo`). En Android usa `android.media.audiofx.Visualizer` con la sesión de `just_audio` (>0), pide `RECORD_AUDIO` solo al activarlo (Play.py no graba audio) y solo captura en primer plano mientras reproduce; si falla se desactiva con aviso. En iOS usa una animación sintética sin permisos. No persiste datos del espectro.
- Descarga de carátulas: opt-in y apagada por defecto (`descargar_caratulas`). Consulta la API pública de Deezer (búsqueda por artista/álbum) y su CDN por HTTPS con allowlist (`api.deezer.com`, `cdn-images.dzcdn.net`, `*.dzcdn.net`), sin redirecciones a hosts ajenos, sin compresión automática, `User-Agent` propio, timeouts y límites de bytes; valida tipo/magic bytes y dimensiones <=1024 antes de guardar con hash propio en `portadas/` y actualizar `metadatos_cache_v1.json`; solo usa etiquetas reales (nunca la carpeta fallback ni rutas); si falla o está apagada se mantiene la portada generativa. La notificación puede conservar la portada anterior hasta recargar la cola.
- Caché de metadatos: JSON `metadatos_cache_v1.json` en `getApplicationSupportDirectory()`, validado por tamaño + `mtime` de cada archivo. Carátulas deduplicadas por hash en `<support>/portadas/`. Si cambias los campos de `_Pista.toMap()`/`fromMap()` o el formato de portadas, **incrementa la versión del nombre** (`_v1` → `_v2`).
- La portada por defecto se copia a `getTemporaryDirectory()` como `cover_default_v1.png` desde el asset `assets/cover_default.png`; cualquier asset nuevo debe declararse en `pubspec.yaml`.
- La lectura de etiquetas corre en un Isolate vía `compute(_leerLoteMetadatos, ...)` en lotes de 40; no llames a `readMetadata` directo en el hilo de UI para listas grandes.
- Descargas directas (`lib/descargas/`): carpeta privada `getApplicationDocumentsDirectory()/descargas/`, sin permisos de almacenamiento ni SAF. Solo HTTPS estándar; el cliente valida IP pública, redirecciones revalidadas (máx. 5), `Content-Type`/magic bytes, nombre saneado, 100 MB por archivo, 2 concurrentes, `.part` con renombrado atómico y borrado al cancelar/fallar. Al abrir el almacén se limpian los `.part` huérfanos. Los archivos no se registran en `SharedPreferences`: se listan del directorio y se agregan a la cola con `_agregarRutas`. El foreground Android usa `FondoDescargas` (`MethodChannel`), solicita `POST_NOTIFICATIONS` solo al iniciar la primera descarga y degrada a solo-primer-plano si se niega; no hay equivalent en iOS. Capturas de documentación en `docs/capturas/descargas/` (Pixel_9).

## Laboratorio de seguridad

- El material de laboratorio vive aislado en `lab/` (guía en `lab/README.md`): PoC `MediaBrowser` (`lab/poc-mediabrowser/`), scripts PowerShell y plantilla de evidencia. Los scripts de `lab/scripts/` solo aplican a builds **debug propias** en emulador o dispositivo propio; no modifiques la app para ejecutarlos ni los uses contra apps o datos ajenos.
