import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Límite por archivo descargado.
const int kTamMaximoDescarga = 100 * 1024 * 1024;

const _extensionesAudio = <String>{
  '.mp3',
  '.m4a',
  '.aac',
  '.flac',
  '.wav',
  '.ogg',
  '.opus',
};

/// Guarda las descargas en la carpeta privada de la app (`Documents/descargas`).
class AlmacenDescargas {
  AlmacenDescargas._(this.directorio);

  final Directory directorio;

  static Future<AlmacenDescargas> abrir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'descargas'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final almacen = AlmacenDescargas._(dir);
    await almacen.limpiarTemporales();
    return almacen;
  }

  /// Borra restos de descargas anteriores interrumpidas.
  Future<void> limpiarTemporales() async {
    try {
      await for (final entidad in directorio.list(followLinks: false)) {
        if (entidad is File && entidad.path.endsWith('.part')) {
          try {
            await entidad.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Crea un archivo temporal `.part` con nombre único dentro del almacén.
  File crearTemporal() {
    final marca = DateTime.now().microsecondsSinceEpoch;
    return File(p.join(directorio.path, 'descarga_$marca.part'));
  }

  /// Devuelve una ruta final única con nombre saneado y extensión indicada.
  File destinoUnico(String nombreSugerido, String extension) {
    final base = _sanearBase(nombreSugerido);
    final ext = extension.toLowerCase().replaceAll('.', '');
    var candidato = File(p.join(directorio.path, '$base.$ext'));
    var n = 2;
    while (candidato.existsSync()) {
      candidato = File(p.join(directorio.path, '$base ($n).$ext'));
      n++;
    }
    return candidato;
  }

  /// Lista los audios descargados (más recientes primero).
  Future<List<File>> listarAudios() async {
    final archivos = <File>[];
    try {
      await for (final entidad in directorio.list(followLinks: false)) {
        if (entidad is! File) continue;
        final ext = p.extension(entidad.path).toLowerCase();
        if (_extensionesAudio.contains(ext)) {
          archivos.add(entidad);
        }
      }
    } catch (_) {}
    archivos.sort((a, b) {
      final ma = a.statSync().modified;
      final mb = b.statSync().modified;
      return mb.compareTo(ma);
    });
    return archivos;
  }
}

/// Limpia un nombre venido del servidor o de la URL.
///
/// Nunca confía en rutas, quita separadores y caracteres de control, colapsa
/// espacios y limita la longitud. Si queda vacío usa `audio`.
String _sanearBase(String sugerido) {
  var nombre = sugerido.trim();
  nombre = nombre.replaceAll('\\', '/');
  nombre = p.basename(nombre);
  final ext = p.extension(nombre).toLowerCase();
  if (_extensionesAudio.contains(ext)) {
    nombre = p.basenameWithoutExtension(nombre);
  }
  nombre = nombre.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ');
  nombre = nombre.replaceAll(RegExp(r'[<>:"/\\|?*]'), ' ');
  nombre = nombre.replaceAll(RegExp(r'\s+'), ' ').trim();
  nombre = nombre.replaceAll(RegExp(r'^\.+|\.+$'), '').trim();
  if (nombre.length > 90) {
    nombre = nombre.substring(0, 90).trim();
  }
  return nombre.isEmpty ? 'audio' : nombre;
}
