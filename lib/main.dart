import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.ivan.musica.channel.audio',
    androidNotificationChannelName: 'Reproducción de música',
    androidNotificationOngoing: true,
  );
  runApp(const MusicaApp());
}

class MusicaApp extends StatelessWidget {
  const MusicaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Play.py',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.light,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.deepPurple,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const PlayerPage(),
    );
  }
}

const _extensiones = {'.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus'};
const _kRutasKey = 'cola_rutas_audio';
const _kTituloKey = 'titulo_biblioteca_audio';
const _kPortadaAsset = 'assets/cover_default.png';
const _kPortadaCacheNombre = 'cover_default_v1.png';

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  final AudioPlayer _player = AudioPlayer();
  final List<String> _rutasCola = [];
  final Map<String, Duration> _duraciones = {};
  StreamSubscription<Duration?>? _duracionSub;
  String _tituloApp = 'Play.py';
  bool _cargando = false;
  Uri? _portadaUri;

  @override
  void initState() {
    super.initState();
    _duracionSub = _player.durationStream.listen(_registrarDuracionActual);
    _restaurarCola();
  }

  @override
  void dispose() {
    _duracionSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  void _registrarDuracionActual(Duration? duracion) {
    if (duracion == null || duracion <= Duration.zero) return;
    final tag = _player.sequenceState?.currentSource?.tag;
    if (tag is! MediaItem) return;
    if (_duraciones[tag.id] == duracion) return;
    _duraciones[tag.id] = duracion;
    if (mounted) setState(() {});
  }

  void _aviso(String msg, {bool abrirAjustes = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        action: abrirAjustes
            ? SnackBarAction(label: 'Ajustes', onPressed: openAppSettings)
            : null,
      ),
    );
  }

  Future<Uri?> _obtenerPortadaDefaultUri() async {
    if (_portadaUri != null) return _portadaUri;
    try {
      final dir = await getTemporaryDirectory();
      final archivo = File(p.join(dir.path, _kPortadaCacheNombre));
      if (!await archivo.exists()) {
        final data = await rootBundle.load(_kPortadaAsset);
        await archivo.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _portadaUri = Uri.file(archivo.path);
      return _portadaUri;
    } catch (e) {
      debugPrint('No se pudo cargar la portada por defecto: $e');
      return null;
    }
  }

  Future<void> _guardarPersistencia() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kRutasKey, _rutasCola);
    await prefs.setString(_kTituloKey, _tituloApp);
  }

  List<AudioSource> _construirFuentes(List<String> rutas, Uri? artUri) {
    return rutas
        .map(
          (ruta) => AudioSource.file(
            ruta,
            tag: MediaItem(
              id: ruta,
              title: p.basenameWithoutExtension(ruta),
              album: p.basename(p.dirname(ruta)),
              artUri: artUri,
            ),
          ),
        )
        .toList();
  }

  Future<void> _cargarRutas(
    List<String> rutas, {
    required String titulo,
    bool agregar = false,
  }) async {
    final artUri = await _obtenerPortadaDefaultUri();

    if (agregar) {
      final existentes = _rutasCola.toSet();
      final nuevas = rutas.where((r) => !existentes.contains(r)).toList();
      if (nuevas.isEmpty) {
        _aviso('Esas pistas ya estaban en la cola.');
        return;
      }
      final inicioIndice = _rutasCola.length;
      _rutasCola.addAll(nuevas);
      await _player.addAudioSources(_construirFuentes(nuevas, artUri));
      await _guardarPersistencia();
      if (_player.sequenceState == null && _rutasCola.isNotEmpty) {
        await _player.setAudioSources(
          _construirFuentes(_rutasCola, artUri),
          initialIndex: inicioIndice,
        );
      }
    } else {
      _rutasCola
        ..clear()
        ..addAll(rutas);
      _duraciones.removeWhere((ruta, _) => !_rutasCola.contains(ruta));
      _tituloApp = titulo;
      await _player.stop();
      await _player.setAudioSources(
        _construirFuentes(_rutasCola, artUri),
        initialIndex: 0,
      );
      await _guardarPersistencia();
    }

    if (mounted) setState(() {});
  }

  Future<void> _restaurarCola() async {
    setState(() => _cargando = true);
    try {
      await _obtenerPortadaDefaultUri();
      final prefs = await SharedPreferences.getInstance();
      final guardadas = prefs.getStringList(_kRutasKey) ?? const <String>[];
      final tituloGuardado = prefs.getString(_kTituloKey);

      final validas = guardadas
          .where((ruta) => File(ruta).existsSync())
          .toList();

      if (validas.isEmpty) {
        if (guardadas.isNotEmpty) {
          await prefs.remove(_kRutasKey);
        }
        return;
      }

      final titulo = tituloGuardado ?? p.basename(p.dirname(validas.first));
      await _cargarRutas(validas, titulo: titulo, agregar: false);

      if (validas.length != guardadas.length) {
        await _guardarPersistencia();
      }
    } catch (e) {
      debugPrint('Error al restaurar cola: $e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<bool> _pedirPermiso() async {
    if (!Platform.isAndroid) return true;

    final audio = await Permission.audio.request(); // Android 13+
    if (audio.isGranted) return true;
    if (audio.isPermanentlyDenied) {
      _aviso(
        'Permiso de audio bloqueado. Actívalo en Ajustes.',
        abrirAjustes: true,
      );
      return false;
    }

    final storage = await Permission.storage.request(); // Android 12 o menor
    if (storage.isGranted) return true;
    if (storage.isPermanentlyDenied) {
      _aviso(
        'Permiso de almacenamiento bloqueado. Actívalo en Ajustes.',
        abrirAjustes: true,
      );
    }
    return false;
  }

  Future<void> _elegirCarpetaInteligente() async {
    if (!await _pedirPermiso()) return;

    setState(() => _cargando = true);
    try {
      final ruta = await FilePicker.platform.getDirectoryPath();
      if (ruta == null || !mounted) return;

      final dir = Directory(ruta);
      if (dir.existsSync()) {
        try {
          final encontradas = <String>[];
          await for (final entity in dir.list(
            recursive: true,
            followLinks: false,
          )) {
            if (entity is File &&
                _extensiones.contains(p.extension(entity.path).toLowerCase())) {
              encontradas.add(entity.path);
            }
          }

          if (encontradas.isNotEmpty) {
            encontradas.sort(
              (a, b) => p
                  .basename(a)
                  .toLowerCase()
                  .compareTo(p.basename(b).toLowerCase()),
            );
            await _cargarRutas(
              encontradas,
              titulo: p.basename(ruta),
              agregar: false,
            );
            return;
          }
        } on FileSystemException {
          // Caer al respaldo si la plataforma no permite listar la carpeta.
        }
      }

      if (mounted) {
        setState(() => _cargando = false);
      }
      _aviso(
        'Este sistema no permite escanear esa carpeta directo; selecciona las pistas de la carpeta.',
      );
      await _seleccionarArchivos(agregar: false);
    } catch (e) {
      _aviso('Error al leer la carpeta: $e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _seleccionarArchivos({bool agregar = false}) async {
    if (!await _pedirPermiso()) {
      return;
    }

    setState(() => _cargando = true);
    try {
      final resultado = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _extensiones.map((e) => e.substring(1)).toList(),
        allowMultiple: true,
      );
      if (resultado == null || !mounted) return;

      final seleccionadas = resultado.paths
          .whereType<String>()
          .where(
            (ruta) =>
                _extensiones.contains(p.extension(ruta).toLowerCase()) &&
                File(ruta).existsSync(),
          )
          .toList();

      if (seleccionadas.isEmpty) {
        _aviso('No se seleccionaron archivos de audio válidos.');
        return;
      }

      seleccionadas.sort(
        (a, b) =>
            p.basename(a).toLowerCase().compareTo(p.basename(b).toLowerCase()),
      );

      await _cargarRutas(
        seleccionadas,
        titulo: p.basename(p.dirname(seleccionadas.first)),
        agregar: agregar,
      );
    } catch (e) {
      _aviso('Error al cargar los archivos: $e');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _limpiarCola() async {
    await _player.stop();
    _rutasCola.clear();
    _duraciones.clear();
    _tituloApp = 'Play.py';
    await _guardarPersistencia();
    if (mounted) setState(() {});
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final tieneCola = _rutasCola.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Play.py'),
        actions: [
          IconButton(
            tooltip: 'Elegir carpeta',
            icon: const Icon(Icons.folder_open),
            onPressed: _elegirCarpetaInteligente,
          ),
          if (tieneCola)
            IconButton(
              tooltip: 'Agregar canciones',
              icon: const Icon(Icons.playlist_add),
              onPressed: () => _seleccionarArchivos(agregar: true),
            ),
          if (tieneCola)
            IconButton(
              tooltip: 'Limpiar cola',
              icon: const Icon(Icons.clear_all),
              onPressed: _limpiarCola,
            ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : !tieneCola
          ? Center(
              child: FilledButton.icon(
                onPressed: _elegirCarpetaInteligente,
                icon: const Icon(Icons.folder_open),
                label: const Text('Elegir carpeta de música'),
              ),
            )
          : Column(
              children: [
                Expanded(child: _cola()),
                _controles(),
              ],
            ),
    );
  }

  // ---------- Cola ----------
  Widget _cola() {
    return StreamBuilder<SequenceState?>(
      stream: _player.sequenceStateStream,
      builder: (context, snap) {
        final estado = snap.data;
        final cola = estado?.effectiveSequence ?? const <IndexedAudioSource>[];
        if (cola.isEmpty) {
          return const Center(child: Text('La cola está vacía'));
        }
        return ListView.builder(
          itemCount: cola.length,
          itemBuilder: (context, i) {
            final fuente = cola[i];
            final item = fuente.tag as MediaItem;
            final actual = fuente == estado!.currentSource;
            final duracion = _duraciones[item.id];
            final textoDuracion = duracion != null ? _fmt(duracion) : '--:--';

            return Dismissible(
              key: ValueKey('${item.id}#$i'),
              direction: DismissDirection.endToStart,
              background: Container(
                color: Colors.red.shade700,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                child: const Icon(Icons.delete, color: Colors.white),
              ),
              onDismissed: (_) async {
                final idx = estado.sequence.indexOf(fuente);
                if (idx >= 0) {
                  await _player.removeAudioSourceAt(idx);
                  _rutasCola.remove(item.id);
                  _duraciones.remove(item.id);
                  if (_rutasCola.isEmpty) {
                    _tituloApp = 'Play.py';
                  }
                  await _guardarPersistencia();
                  if (mounted) setState(() {});
                }
              },
              child: ListTile(
                leading: Icon(
                  actual ? Icons.graphic_eq : Icons.music_note,
                  color: actual ? Theme.of(context).colorScheme.primary : null,
                ),
                title: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: actual ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                trailing: Text(
                  textoDuracion,
                  style: TextStyle(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: actual
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                onTap: () async {
                  final idx = estado.sequence.indexOf(fuente);
                  if (idx >= 0) {
                    await _player.seek(Duration.zero, index: idx);
                    _player.play();
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  // ---------- Controles ----------
  Widget _controles() {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StreamBuilder<Duration?>(
              stream: _player.durationStream,
              builder: (context, durSnap) {
                final total = durSnap.data ?? Duration.zero;
                return StreamBuilder<Duration>(
                  stream: _player.positionStream,
                  builder: (context, posSnap) {
                    var pos = posSnap.data ?? Duration.zero;
                    if (pos > total) pos = total;
                    return Column(
                      children: [
                        Slider(
                          value: pos.inMilliseconds.toDouble(),
                          max: total.inMilliseconds.toDouble().clamp(
                            1,
                            double.infinity,
                          ),
                          onChanged: (v) =>
                              _player.seek(Duration(milliseconds: v.round())),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [Text(_fmt(pos)), Text(_fmt(total))],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Aleatorio
                StreamBuilder<bool>(
                  stream: _player.shuffleModeEnabledStream,
                  builder: (context, snap) {
                    final activo = snap.data ?? false;
                    return IconButton(
                      tooltip: 'Aleatorio',
                      icon: Icon(
                        Icons.shuffle,
                        color: activo
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                      onPressed: () async {
                        if (!activo) await _player.shuffle();
                        await _player.setShuffleModeEnabled(!activo);
                      },
                    );
                  },
                ),
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_previous),
                  onPressed: _player.seekToPrevious,
                ),
                // Play / Pausa
                StreamBuilder<PlayerState>(
                  stream: _player.playerStateStream,
                  builder: (context, snap) {
                    final st = snap.data;
                    final procesando = st?.processingState;
                    if (procesando == ProcessingState.loading ||
                        procesando == ProcessingState.buffering) {
                      return const SizedBox(
                        width: 56,
                        height: 56,
                        child: Padding(
                          padding: EdgeInsets.all(14),
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }
                    final sonando = st?.playing ?? false;
                    return IconButton.filled(
                      iconSize: 40,
                      icon: Icon(sonando ? Icons.pause : Icons.play_arrow),
                      onPressed: sonando ? _player.pause : _player.play,
                    );
                  },
                ),
                IconButton(
                  iconSize: 36,
                  icon: const Icon(Icons.skip_next),
                  onPressed: _player.seekToNext,
                ),
                // Repetir
                StreamBuilder<LoopMode>(
                  stream: _player.loopModeStream,
                  builder: (context, snap) {
                    final modo = snap.data ?? LoopMode.off;
                    const orden = [LoopMode.off, LoopMode.all, LoopMode.one];
                    return IconButton(
                      tooltip: 'Repetir',
                      icon: Icon(
                        modo == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                        color: modo == LoopMode.off
                            ? null
                            : Theme.of(context).colorScheme.primary,
                      ),
                      onPressed: () => _player.setLoopMode(
                        orden[(orden.indexOf(modo) + 1) % orden.length],
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
