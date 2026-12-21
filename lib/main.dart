import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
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

// ======================= Utilidades de estilo =======================

bool _ios(BuildContext c) => Theme.of(c).platform == TargetPlatform.iOS;

Color _a(Color c, double opacidad) =>
    c.withAlpha((opacidad.clamp(0.0, 1.0) * 255).round());

IconData _icono(BuildContext c, IconData material, IconData cupertino) =>
    _ios(c) ? cupertino : material;

ThemeData _tema(Brightness brillo) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF7C4DFF),
    brightness: brillo,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

/// Superficie de cristal esmerilado (blur + translúcido + borde de luz).
class GlassBox extends StatelessWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding,
    this.blur = 24,
    this.tinte,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final Color? tinte;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final borde = BorderRadius.circular(radius);

    Widget contenido = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: borde,
        color: tinte,
        gradient: tinte == null
            ? LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  _a(Colors.white, dark ? 0.16 : 0.70),
                  _a(Colors.white, dark ? 0.05 : 0.35),
                ],
              )
            : null,
        border: Border.all(
          color: _a(Colors.white, dark ? 0.20 : 0.80),
          width: 0.8,
        ),
      ),
      child: child,
    );

    if (blur > 0) {
      contenido = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: contenido,
      );
    }
    return ClipRRect(borderRadius: borde, child: contenido);
  }
}

/// Fondo con degradado y manchas de color (le da algo que "desenfocar" al glass).
class _Fondo extends StatelessWidget {
  const _Fondo();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ios = _ios(context);
    final intensidad = ios ? 0.50 : 0.22;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? const [Color(0xFF1B1030), Color(0xFF0B0B14)]
                  : const [Color(0xFFEDE7FF), Color(0xFFFDF7FF)],
            ),
          ),
        ),
        Positioned(
          top: -90,
          left: -70,
          child: _Mancha(color: scheme.primary, tam: 320, intensidad: intensidad),
        ),
        Positioned(
          top: 280,
          right: -110,
          child: _Mancha(color: scheme.tertiary, tam: 300, intensidad: intensidad),
        ),
        Positioned(
          bottom: -70,
          left: -50,
          child: _Mancha(color: scheme.secondary, tam: 280, intensidad: intensidad),
        ),
      ],
    );
  }
}

class _Mancha extends StatelessWidget {
  const _Mancha({
    required this.color,
    required this.tam,
    required this.intensidad,
  });

  final Color color;
  final double tam;
  final double intensidad;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: tam,
      height: tam,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [_a(color, intensidad), _a(color, 0)],
        ),
      ),
    );
  }
}

// ======================= App =======================

class MusicaApp extends StatelessWidget {
  const MusicaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Play.py',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: _tema(Brightness.light),
      darkTheme: _tema(Brightness.dark),
      home: const PlayerPage(),
    );
  }
}

const _extensiones = {'.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus'};
const _kRutasKey = 'cola_rutas_audio';
const _kTituloKey = 'titulo_biblioteca_audio';
const _kPortadaAsset = 'assets/cover_default.png';
const _kPortadaCacheNombre = 'cover_default_v1.png';

// Espacio que ocupa el panel flotante al final de la lista.
const _kAlturaPanel = 280.0;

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

  // ======================= LÓGICA (sin cambios) =======================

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

  // ======================= UI =======================

  @override
  Widget build(BuildContext context) {
    final tieneCola = _rutasCola.isNotEmpty;

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _Fondo()),
          StreamBuilder<SequenceState?>(
            stream: _player.sequenceStateStream,
            builder: (context, snap) {
              final estado = snap.data;
              return Stack(
                children: [
                  _contenido(estado),
                  if (tieneCola)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 0,
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _panel(estado),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          if (_cargando)
            Positioned.fill(
              child: ColoredBox(
                color: _a(Colors.black, 0.25),
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }

  // ---------- Botón de acción del encabezado ----------
  Widget _accion(
    IconData material,
    IconData cupertino,
    String tip,
    VoidCallback onPressed,
  ) {
    if (_ios(context)) {
      return Padding(
        padding: const EdgeInsets.only(left: 8),
        child: GlassBox(
          radius: 22,
          blur: 20,
          child: SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              tooltip: tip,
              icon: Icon(cupertino, size: 20),
              onPressed: onPressed,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: IconButton.filledTonal(
        tooltip: tip,
        icon: Icon(material),
        onPressed: onPressed,
      ),
    );
  }

  // ---------- Contenido principal (encabezado + cola) ----------
  Widget _contenido(SequenceState? estado) {
    final tieneCola = _rutasCola.isNotEmpty;
    final cola = estado?.effectiveSequence ?? const <IndexedAudioSource>[];
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    return CustomScrollView(
      physics: ios
          ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
          : const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverAppBar.large(
          pinned: true,
          backgroundColor: Colors.transparent,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          title: Text(
            'Play.py',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              letterSpacing: ios ? -0.5 : 0,
            ),
          ),
          actions: [
            _accion(
              Icons.folder_open_rounded,
              CupertinoIcons.folder,
              'Elegir carpeta',
              _elegirCarpetaInteligente,
            ),
            if (tieneCola)
              _accion(
                Icons.playlist_add_rounded,
                CupertinoIcons.add,
                'Agregar canciones',
                () => _seleccionarArchivos(agregar: true),
              ),
            if (tieneCola)
              _accion(
                Icons.clear_all_rounded,
                CupertinoIcons.trash,
                'Limpiar cola',
                _limpiarCola,
              ),
            const SizedBox(width: 12),
          ],
        ),
        if (!tieneCola)
          SliverFillRemaining(hasScrollBody: false, child: _vacio(scheme))
        else ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                '$_tituloApp · ${_rutasCola.length} canciones',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          SliverList.builder(
            itemCount: cola.length,
            itemBuilder: (context, i) => _itemCola(estado!, cola[i], i),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: _kAlturaPanel + bottomSafe),
          ),
        ],
      ],
    );
  }

  // ---------- Estado vacío ----------
  Widget _vacio(ColorScheme scheme) {
    final ios = _ios(context);
    final icono = Icon(
      _icono(context, Icons.library_music_rounded, CupertinoIcons.music_note_list),
      size: 52,
      color: ios ? scheme.primary : scheme.onPrimaryContainer,
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ios)
              GlassBox(
                radius: 60,
                child: SizedBox(width: 120, height: 120, child: Center(child: icono)),
              )
            else
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(40),
                ),
                child: Center(child: icono),
              ),
            const SizedBox(height: 28),
            Text(
              'Tu música, sin conexión',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Elige una carpeta de tu teléfono y empieza a escuchar.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                shape: const StadiumBorder(),
              ),
              onPressed: _elegirCarpetaInteligente,
              icon: Icon(
                _icono(context, Icons.folder_open_rounded, CupertinoIcons.folder),
              ),
              label: const Text('Elegir carpeta de música'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Carátula (usa tu portada por defecto) ----------
  Widget _caratula(double tam) {
    final scheme = Theme.of(context).colorScheme;
    final radio = BorderRadius.circular(tam * 0.28);

    final respaldo = Container(
      width: tam,
      height: tam,
      decoration: BoxDecoration(
        borderRadius: radio,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.tertiary],
        ),
      ),
      child: Icon(
        _icono(context, Icons.music_note_rounded, CupertinoIcons.music_note),
        color: Colors.white,
        size: tam * 0.5,
      ),
    );

    return ClipRRect(
      borderRadius: radio,
      child: SizedBox(
        width: tam,
        height: tam,
        child: Image.asset(
          _kPortadaAsset,
          fit: BoxFit.cover,
          errorBuilder: (c, e, s) => respaldo,
        ),
      ),
    );
  }

  // ---------- Elemento de la cola ----------
  Widget _itemCola(SequenceState estado, IndexedAudioSource fuente, int i) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ios = _ios(context);

    final item = fuente.tag as MediaItem;
    final actual = fuente == estado.currentSource;
    final duracion = _duraciones[item.id];
    final textoDuracion = duracion != null ? _fmt(duracion) : '--:--';

    final colorTile = actual
        ? (ios ? _a(scheme.primary, dark ? 0.35 : 0.22) : scheme.secondaryContainer)
        : (ios
              ? _a(Colors.white, dark ? 0.07 : 0.55)
              : scheme.surfaceContainerHigh);

    final colorPrincipal = actual
        ? (ios ? scheme.primary : scheme.onSecondaryContainer)
        : scheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(ios ? 20 : 24),
        child: Dismissible(
          key: ValueKey('${item.id}#$i'),
          direction: DismissDirection.endToStart,
          background: Container(
            color: Colors.red.shade700,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 24),
            child: Icon(
              _icono(context, Icons.delete_rounded, CupertinoIcons.trash),
              color: Colors.white,
            ),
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
            tileColor: colorTile,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            leading: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: actual
                    ? scheme.primary
                    : _a(scheme.primary, dark ? 0.22 : 0.12),
              ),
              child: Icon(
                actual
                    ? _icono(context, Icons.graphic_eq_rounded, CupertinoIcons.waveform)
                    : _icono(context, Icons.music_note_rounded, CupertinoIcons.music_note),
                color: actual ? scheme.onPrimary : scheme.primary,
                size: 22,
              ),
            ),
            title: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colorPrincipal,
                fontWeight: actual ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            subtitle: Text(
              item.album ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            trailing: Text(
              textoDuracion,
              style: TextStyle(
                fontFeatures: const [FontFeature.tabularFigures()],
                color: actual ? colorPrincipal : scheme.onSurfaceVariant,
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
        ),
      ),
    );
  }

  // ---------- Panel flotante "Reproduciendo" ----------
  Widget _panel(SequenceState? estado) {
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);

    final tag = estado?.currentSource?.tag;
    final item = tag is MediaItem ? tag : null;

    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _caratula(60),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item?.title ?? 'Nada en reproducción',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item?.album ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _barraProgreso(),
        _botones(),
      ],
    );

    if (ios) {
      return GlassBox(
        radius: 34,
        blur: 32,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        child: contenido,
      );
    }

    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 3,
      shadowColor: _a(Colors.black, 0.35),
      borderRadius: BorderRadius.circular(32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        child: contenido,
      ),
    );
  }

  // ---------- Barra de progreso ----------
  Widget _barraProgreso() {
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);

    return StreamBuilder<Duration?>(
      stream: _player.durationStream,
      builder: (context, durSnap) {
        final total = durSnap.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (context, posSnap) {
            var pos = posSnap.data ?? Duration.zero;
            if (pos > total) pos = total;
            final estiloTiempo = Theme.of(context).textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            return Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: ios ? 4 : 6,
                    thumbShape: RoundSliderThumbShape(
                      enabledThumbRadius: ios ? 6 : 8,
                    ),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                    inactiveTrackColor: _a(scheme.onSurface, 0.15),
                  ),
                  child: Slider(
                    value: pos.inMilliseconds.toDouble(),
                    max: total.inMilliseconds.toDouble().clamp(1, double.infinity),
                    onChanged: (v) =>
                        _player.seek(Duration(milliseconds: v.round())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(pos), style: estiloTiempo),
                      Text(_fmt(total), style: estiloTiempo),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---------- Botones de control ----------
  Widget _botones() {
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);

    return Row(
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
                _icono(context, Icons.shuffle_rounded, CupertinoIcons.shuffle),
                color: activo ? scheme.primary : scheme.onSurfaceVariant,
              ),
              onPressed: () async {
                if (!activo) await _player.shuffle();
                await _player.setShuffleModeEnabled(!activo);
              },
            );
          },
        ),
        // Anterior
        IconButton(
          iconSize: 34,
          icon: Icon(
            _icono(context, Icons.skip_previous_rounded, CupertinoIcons.backward_fill),
          ),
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
                width: 68,
                height: 68,
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: CircularProgressIndicator(),
                ),
              );
            }
            final sonando = st?.playing ?? false;
            final alAccionar = sonando ? _player.pause : _player.play;

            if (ios) {
              return GlassBox(
                radius: 34,
                blur: 20,
                tinte: _a(scheme.primary, 0.88),
                child: SizedBox(
                  width: 68,
                  height: 68,
                  child: IconButton(
                    iconSize: 30,
                    color: scheme.onPrimary,
                    icon: Icon(
                      sonando ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill,
                    ),
                    onPressed: alAccionar,
                  ),
                ),
              );
            }

            return IconButton.filled(
              iconSize: 36,
              style: IconButton.styleFrom(
                fixedSize: const Size(72, 72),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(sonando ? 24 : 36),
                ),
              ),
              icon: Icon(
                sonando ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: alAccionar,
            );
          },
        ),
        // Siguiente
        IconButton(
          iconSize: 34,
          icon: Icon(
            _icono(context, Icons.skip_next_rounded, CupertinoIcons.forward_fill),
          ),
          onPressed: _player.seekToNext,
        ),
        // Repetir
        StreamBuilder<LoopMode>(
          stream: _player.loopModeStream,
          builder: (context, snap) {
            final modo = snap.data ?? LoopMode.off;
            const orden = [LoopMode.off, LoopMode.all, LoopMode.one];
            final iconoModo = modo == LoopMode.one
                ? _icono(context, Icons.repeat_one_rounded, CupertinoIcons.repeat_1)
                : _icono(context, Icons.repeat_rounded, CupertinoIcons.repeat);
            return IconButton(
              tooltip: 'Repetir',
              icon: Icon(
                iconoModo,
                color: modo == LoopMode.off
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
              ),
              onPressed: () => _player.setLoopMode(
                orden[(orden.indexOf(modo) + 1) % orden.length],
              ),
            );
          },
        ),
      ],
    );
  }
}
