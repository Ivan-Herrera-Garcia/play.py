import 'dart:async';
import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart' show CupertinoIcons;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../tema/tema.dart';
import '../ui/widgets_base.dart';
import 'almacen_descargas.dart';
import 'cliente_descarga.dart';
import 'errores.dart';
import 'foreground_descarga.dart';
import 'validador_url.dart';

enum _EstadoTarea { pendiente, descargando, error }

class _TareaDescarga {
  _TareaDescarga({
    required this.id,
    required this.url,
    required this.etiqueta,
  });

  final int id;
  final String url;
  final String etiqueta;
  CancelacionDescarga cancelacion = CancelacionDescarga();
  _EstadoTarea estado = _EstadoTarea.pendiente;
  int recibidos = 0;
  int? total;
  String? error;
}

/// Pantalla para descargar audios desde URLs directas HTTPS.
class PantallaDescargas extends StatefulWidget {
  const PantallaDescargas({super.key, required this.alAgregarACola});

  final Future<void> Function(List<String> rutas, {required bool siguiente})
  alAgregarACola;

  @override
  State<PantallaDescargas> createState() => _PantallaDescargasState();
}

class _PantallaDescargasState extends State<PantallaDescargas> {
  final TextEditingController _urlCtrl = TextEditingController();
  final List<_TareaDescarga> _tareas = [];
  final List<File> _archivos = [];
  AlmacenDescargas? _almacen;
  bool _cargandoLista = true;
  bool _validando = false;
  String? _errorEntrada;
  int _siguienteId = 1;
  int _enCurso = 0;
  DateTime _ultimoPintado = DateTime.fromMillisecondsSinceEpoch(0);
  bool _fondoIniciado = false;
  DateTime _ultimoFondo = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _abrirAlmacen();
  }

  @override
  void dispose() {
    for (final t in _tareas) {
      if (t.estado != _EstadoTarea.error) {
        t.cancelacion.cancelar();
      }
    }
    if (_fondoIniciado) {
      unawaited(FondoDescargas.detener());
    }
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _abrirAlmacen() async {
    try {
      final almacen = await AlmacenDescargas.abrir();
      final archivos = await almacen.listarAudios();
      if (!mounted) return;
      setState(() {
        _almacen = almacen;
        _archivos
          ..clear()
          ..addAll(archivos);
        _cargandoLista = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargandoLista = false;
        _errorEntrada = 'No se pudo abrir la carpeta de descargas.';
      });
    }
  }

  Future<void> _iniciarDescarga() async {
    if (_validando || _almacen == null) return;
    setState(() {
      _validando = true;
      _errorEntrada = null;
    });
    try {
      final uri = await validarUrlDescarga(_urlCtrl.text);
      if (!mounted) return;
      final tarea = _TareaDescarga(
        id: _siguienteId++,
        url: uri.toString(),
        etiqueta: _etiquetaDeUri(uri),
      );
      setState(() {
        _tareas.add(tarea);
        _urlCtrl.clear();
      });
      await _asegurarFondo();
      if (!mounted) return;
      _procesarCola();
    } on ErrorDescarga catch (e) {
      if (!mounted) return;
      setState(() => _errorEntrada = e.mensaje);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorEntrada = 'No se pudo validar la URL.');
    } finally {
      if (mounted) setState(() => _validando = false);
    }
  }

  Future<void> _asegurarFondo() async {
    if (_fondoIniciado || !Platform.isAndroid) return;
    final ok = await FondoDescargas.iniciar();
    if (!mounted) return;
    if (ok) {
      _fondoIniciado = true;
    } else {
      _aviso(
        'Sin permiso de notificaciones: la descarga solo continúa con la app abierta.',
      );
    }
  }

  Future<void> _detenerFondo() async {
    if (!_fondoIniciado) return;
    _fondoIniciado = false;
    await FondoDescargas.detener();
  }

  bool get _hayTrabajo => _tareas.any(
    (t) =>
        t.estado == _EstadoTarea.pendiente ||
        t.estado == _EstadoTarea.descargando,
  );

  int? _porcentajeGlobal() {
    var recibidos = 0;
    var total = 0;
    for (final t in _tareas) {
      if (t.estado != _EstadoTarea.descargando) continue;
      final tTotal = t.total;
      if (tTotal == null || tTotal <= 0) return null;
      recibidos += t.recibidos;
      total += tTotal;
    }
    if (total <= 0) return null;
    return ((recibidos / total) * 100).round().clamp(0, 100);
  }

  void _refrescarFondo({bool forzar = false}) {
    if (!_fondoIniciado) return;
    if (!_hayTrabajo) {
      unawaited(_detenerFondo());
      return;
    }
    final ahora = DateTime.now();
    if (!forzar &&
        ahora.difference(_ultimoFondo) <
            const Duration(milliseconds: 500)) {
      return;
    }
    final pct = _porcentajeGlobal();
    _ultimoFondo = ahora;
    unawaited(FondoDescargas.actualizar(pct));
  }

  void _procesarCola() {
    if (!mounted) return;
    while (_enCurso < 2) {
      _TareaDescarga? siguiente;
      for (final t in _tareas) {
        if (t.estado == _EstadoTarea.pendiente) {
          siguiente = t;
          break;
        }
      }
      if (siguiente == null) break;
      final tarea = siguiente;
      tarea.estado = _EstadoTarea.descargando;
      _enCurso++;
      unawaited(_ejecutar(tarea));
    }
    if (_hayTrabajo) {
      _refrescarFondo(forzar: true);
    } else {
      unawaited(_detenerFondo());
    }
    setState(() {});
  }

  Future<void> _ejecutar(_TareaDescarga tarea) async {
    final almacen = _almacen;
    if (almacen == null) {
      _enCurso = (_enCurso - 1).clamp(0, 2);
      return;
    }
    try {
      final archivo = await descargarAudio(
        url: tarea.url,
        almacen: almacen,
        cancelacion: tarea.cancelacion,
        onProgreso: (recibidos, total) {
          if (!mounted) return;
          tarea.recibidos = recibidos;
          tarea.total = total;
          final ahora = DateTime.now();
          final termino =
              total != null && total > 0 && recibidos >= total;
          if (termino ||
              ahora.difference(_ultimoPintado) >=
                  const Duration(milliseconds: 120)) {
            _ultimoPintado = ahora;
            setState(() {});
          }
          _refrescarFondo();
        },
      );
      _enCurso = (_enCurso - 1).clamp(0, 2);
      if (!mounted) return;
      setState(() {
        _tareas.remove(tarea);
        _archivos.insert(0, archivo);
      });
      _aviso('Descarga lista: ${p.basenameWithoutExtension(archivo.path)}');
    } on ErrorDescarga catch (e) {
      _enCurso = (_enCurso - 1).clamp(0, 2);
      if (!mounted) return;
      if (e.tipo == TipoErrorDescarga.cancelada ||
          tarea.cancelacion.cancelada) {
        setState(() => _tareas.remove(tarea));
      } else {
        setState(() {
          tarea.estado = _EstadoTarea.error;
          tarea.error = e.mensaje;
        });
      }
    } catch (_) {
      _enCurso = (_enCurso - 1).clamp(0, 2);
      if (!mounted) return;
      setState(() {
        tarea.estado = _EstadoTarea.error;
        tarea.error = 'No se pudo completar la descarga.';
      });
    }
    if (mounted) _procesarCola();
  }

  void _cancelarTarea(_TareaDescarga tarea) {
    if (tarea.estado == _EstadoTarea.pendiente) {
      setState(() => _tareas.remove(tarea));
      return;
    }
    if (tarea.estado == _EstadoTarea.descargando) {
      tarea.cancelacion.cancelar();
      return;
    }
    setState(() => _tareas.remove(tarea));
  }

  Future<void> _reintentar(_TareaDescarga tarea) async {
    setState(() {
      tarea.estado = _EstadoTarea.pendiente;
      tarea.error = null;
      tarea.recibidos = 0;
      tarea.total = null;
      tarea.cancelacion = CancelacionDescarga();
    });
    await _asegurarFondo();
    if (!mounted) return;
    _procesarCola();
  }

  Future<void> _agregarArchivo(File archivo, {required bool siguiente}) {
    return widget.alAgregarACola([archivo.path], siguiente: siguiente);
  }

  void _aviso(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  String _etiquetaDeUri(Uri uri) {
    final ultimo = uri.pathSegments.isNotEmpty
        ? uri.pathSegments.last.trim()
        : '';
    final nombre = ultimo.isEmpty ? '' : ' · $ultimo';
    final etiqueta = '${uri.host}$nombre';
    return etiqueta.length > 70 ? etiqueta.substring(0, 70) : etiqueta;
  }

  String _fmtBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '$bytes B';
  }

  Widget _tarjeta({required Widget child, EdgeInsetsGeometry? padding}) {
    final scheme = Theme.of(context).colorScheme;
    final contenido = Padding(
      padding: padding ?? const EdgeInsets.all(Espacios.md),
      child: child,
    );
    if (esIos(context)) {
      return GlassBox(radius: Radios.lg, child: contenido);
    }
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(Radios.lg),
        border: Border.all(color: conAlfa(scheme.outlineVariant, 0.55)),
      ),
      child: contenido,
    );
  }

  Widget _seccionTitulo(String texto, {int? cantidad}) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacios.xs,
        Espacios.lg,
        Espacios.xs,
        Espacios.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              texto,
              style: tema.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: tema.colorScheme.onSurface,
              ),
            ),
          ),
          if (cantidad != null)
            Text(
              '$cantidad',
              style: tema.textTheme.labelMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }

  Widget _campoUrl() {
    final scheme = Theme.of(context).colorScheme;
    final ios = esIos(context);
    return _tarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _urlCtrl,
            enabled: !_validando && _almacen != null,
            keyboardType: TextInputType.url,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _iniciarDescarga(),
            decoration: InputDecoration(
              hintText: 'https://ejemplo.com/cancion.mp3',
              prefixIcon: Icon(
                iconoPlataforma(
                  context,
                  Icons.link_rounded,
                  CupertinoIcons.link,
                ),
                size: 20,
              ),
              suffixIcon: _validando
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : null,
              filled: true,
              fillColor: conAlfa(
                scheme.surfaceContainerHighest,
                ios ? 0.55 : 0.7,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radios.md),
                borderSide: BorderSide(
                  color: conAlfa(scheme.outlineVariant, 0.7),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radios.md),
                borderSide: BorderSide(
                  color: conAlfa(scheme.outlineVariant, 0.7),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Radios.md),
                borderSide: BorderSide(color: scheme.primary, width: 1.5),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: Espacios.md,
                vertical: 14,
              ),
            ),
          ),
          if (_errorEntrada != null) ...[
            const SizedBox(height: Espacios.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  iconoPlataforma(
                    context,
                    Icons.error_outline_rounded,
                    CupertinoIcons.exclamationmark_circle,
                  ),
                  size: 16,
                  color: scheme.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _errorEntrada!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: Espacios.sm),
          FilledButton.icon(
            onPressed: _validando || _almacen == null
                ? null
                : _iniciarDescarga,
            icon: const Icon(Icons.download_rounded, size: 20),
            label: Text(_validando ? 'Validando…' : 'Descargar'),
          ),
        ],
      ),
    );
  }

  Widget _notaLegal() {
    final scheme = Theme.of(context).colorScheme;
    final texto = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacios.xs,
        Espacios.sm,
        Espacios.xs,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            iconoPlataforma(
              context,
              Icons.info_outline_rounded,
              CupertinoIcons.info_circle,
            ),
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Solo links directos HTTPS de audio, máximo 100 MB. Se guardan en la carpeta privada de Play.py. YouTube, Spotify y contenido con DRM no están soportados. Descarga únicamente contenido que tengas derecho a usar.',
              style: texto.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tareaCard(_TareaDescarga tarea) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final total = tarea.total;
    final fraccion = total != null && total > 0
        ? (tarea.recibidos / total).clamp(0.0, 1.0)
        : null;
    final porcentaje = fraccion != null
        ? '${(fraccion * 100).round()}%'
        : '';
    final detalle = switch (tarea.estado) {
      _EstadoTarea.pendiente => 'En espera…',
      _EstadoTarea.descargando =>
        total != null
            ? '$porcentaje · ${_fmtBytes(tarea.recibidos)} / ${_fmtBytes(total)}'
            : '${_fmtBytes(tarea.recibidos)} descargados',
      _EstadoTarea.error => tarea.error ?? 'Error al descargar.',
    };
    final esError = tarea.estado == _EstadoTarea.error;

    return Padding(
      padding: const EdgeInsets.only(bottom: Espacios.xs),
      child: _tarjeta(
        padding: const EdgeInsets.fromLTRB(
          Espacios.md,
          Espacios.sm,
          Espacios.xs,
          Espacios.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  esError
                      ? iconoPlataforma(
                          context,
                          Icons.error_outline_rounded,
                          CupertinoIcons.exclamationmark_circle,
                        )
                      : iconoPlataforma(
                          context,
                          Icons.downloading_rounded,
                          CupertinoIcons.arrow_down_circle,
                        ),
                  size: 20,
                  color: esError ? scheme.error : scheme.primary,
                ),
                const SizedBox(width: Espacios.xs),
                Expanded(
                  child: Text(
                    tarea.etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texto.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (esError) ...[
                  IconButton(
                    tooltip: 'Reintentar',
                    icon: Icon(
                      iconoPlataforma(
                        context,
                        Icons.refresh_rounded,
                        CupertinoIcons.arrow_clockwise,
                      ),
                      size: 20,
                    ),
                    onPressed: () => _reintentar(tarea),
                  ),
                  IconButton(
                    tooltip: 'Quitar',
                    icon: Icon(
                      iconoPlataforma(
                        context,
                        Icons.close_rounded,
                        CupertinoIcons.xmark,
                      ),
                      size: 20,
                    ),
                    onPressed: () => _cancelarTarea(tarea),
                  ),
                ] else
                  IconButton(
                    tooltip: 'Cancelar',
                    icon: Icon(
                      iconoPlataforma(
                        context,
                        Icons.close_rounded,
                        CupertinoIcons.xmark,
                      ),
                      size: 20,
                    ),
                    onPressed: () => _cancelarTarea(tarea),
                  ),
              ],
            ),
            const SizedBox(height: Espacios.xs),
            if (!esError)
              ClipRRect(
                borderRadius: BorderRadius.circular(Radios.pastilla),
                child: LinearProgressIndicator(
                  value: tarea.estado == _EstadoTarea.descargando
                      ? fraccion
                      : 0,
                  minHeight: 6,
                ),
              ),
            if (!esError) const SizedBox(height: 6),
            Text(
              detalle,
              style: texto.bodySmall?.copyWith(
                color: esError ? scheme.error : scheme.onSurfaceVariant,
                fontWeight: esError ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _archivoCard(File archivo) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final nombre = p.basenameWithoutExtension(archivo.path);
    final extension = p.extension(archivo.path).replaceAll('.', '').toUpperCase();
    int tam = 0;
    try {
      tam = archivo.lengthSync();
    } catch (_) {}
    return Padding(
      padding: const EdgeInsets.only(bottom: Espacios.xs),
      child: _tarjeta(
        padding: const EdgeInsets.fromLTRB(
          Espacios.sm,
          Espacios.xs,
          Espacios.xs,
          Espacios.xs,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: conAlfa(scheme.primary, 0.14),
                borderRadius: BorderRadius.circular(Radios.sm),
              ),
              child: Icon(
                iconoPlataforma(
                  context,
                  Icons.music_note_rounded,
                  CupertinoIcons.music_note,
                ),
                color: scheme.primary,
                size: 22,
              ),
            ),
            const SizedBox(width: Espacios.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texto.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$extension · ${_fmtBytes(tam)}',
                    style: texto.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Reproducir a continuación',
              icon: Icon(
                iconoPlataforma(
                  context,
                  Icons.queue_play_next_rounded,
                  CupertinoIcons.arrow_turn_down_right,
                ),
                size: 21,
              ),
              onPressed: () => _agregarArchivo(archivo, siguiente: true),
            ),
            IconButton.filledTonal(
              tooltip: 'Agregar a la cola',
              icon: Icon(
                iconoPlataforma(
                  context,
                  Icons.playlist_add_rounded,
                  CupertinoIcons.add_circled,
                ),
                size: 21,
              ),
              onPressed: () => _agregarArchivo(archivo, siguiente: false),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final ios = esIos(context);
    final botonAtras = IconButton(
      tooltip: 'Volver',
      icon: Icon(
        iconoPlataforma(
          context,
          Icons.arrow_back_rounded,
          CupertinoIcons.back,
        ),
      ),
      onPressed: () => Navigator.of(context).maybePop(),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          const Positioned.fill(child: Fondo()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Espacios.xs,
                    Espacios.xs,
                    Espacios.md,
                    Espacios.xs,
                  ),
                  child: Row(
                    children: [
                      botonAtras,
                      const SizedBox(width: Espacios.xs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Descargas',
                              style: texto.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                              ),
                            ),
                            Text(
                              ios
                                  ? 'Links directos HTTPS · carpeta privada'
                                  : 'Links directos HTTPS · máx. 100 MB',
                              style: texto.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    physics: ios
                        ? const BouncingScrollPhysics(
                            parent: AlwaysScrollableScrollPhysics(),
                          )
                        : const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      Espacios.md,
                      Espacios.xs,
                      Espacios.md,
                      Espacios.xxl,
                    ),
                    children: [
                      _campoUrl(),
                      _notaLegal(),
                      if (_tareas.isNotEmpty) ...[
                        _seccionTitulo(
                          'En curso',
                          cantidad: _tareas.length,
                        ),
                        for (final t in _tareas) _tareaCard(t),
                      ],
                      _seccionTitulo(
                        'Descargados',
                        cantidad: _cargandoLista ? null : _archivos.length,
                      ),
                      if (_cargandoLista)
                        const Padding(
                          padding: EdgeInsets.all(Espacios.lg),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_archivos.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Espacios.xs,
                            vertical: Espacios.sm,
                          ),
                          child: Text(
                            'Aquí aparecerán los audios que descargues.',
                            style: texto.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        for (final archivo in _archivos)
                          _archivoCard(archivo),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
