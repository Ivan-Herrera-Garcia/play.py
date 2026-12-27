import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'almacen_descargas.dart';
import 'errores.dart';
import 'validador_url.dart';

typedef ProgresoDescarga = void Function(int recibidos, int? total);

/// Permite cancelar una descarga en curso desde la interfaz.
class CancelacionDescarga {
  bool _cancelada = false;
  void Function()? _alCancelar;

  bool get cancelada => _cancelada;

  void registrar(void Function() accion) {
    if (_cancelada) {
      accion();
      return;
    }
    _alCancelar = accion;
  }

  void liberar() {
    _alCancelar = null;
  }

  void cancelar() {
    if (_cancelada) return;
    _cancelada = true;
    final accion = _alCancelar;
    _alCancelar = null;
    accion?.call();
  }
}

const _kTimeoutConexion = Duration(seconds: 10);
const _kTimeoutRespuesta = Duration(seconds: 20);
const _kTimeoutInactividad = Duration(seconds: 20);
const _kMaxRedirecciones = 5;

/// Descarga un audio directo por HTTPS a la carpeta privada de la app.
///
/// Valida la URL, no sigue redirecciones a hosts privados, limita el tamaño,
/// escribe a un `.part` y solo renombra cuando los magic bytes confirman que
/// el archivo es un audio soportado.
Future<File> descargarAudio({
  required String url,
  required AlmacenDescargas almacen,
  CancelacionDescarga? cancelacion,
  ProgresoDescarga? onProgreso,
}) async {
  final client = HttpClient()
    ..connectionTimeout = _kTimeoutConexion
    ..idleTimeout = _kTimeoutInactividad
    ..autoUncompress = false
    ..maxConnectionsPerHost = 2;

  File? temporal;
  IOSink? sumidero;
  var completado = false;
  cancelacion?.registrar(() {
    client.close(force: true);
  });

  try {
    var actual = await validarUrlDescarga(url);
    HttpClientResponse? respuesta;

    for (var salto = 0; salto <= _kMaxRedirecciones; salto++) {
      _verificarCancelacion(cancelacion);
      final solicitud = await client
          .getUrl(actual)
          .timeout(_kTimeoutRespuesta);
      solicitud.followRedirects = false;
      solicitud.headers.set(
        HttpHeaders.userAgentHeader,
        'Play.py/1.0 (reproductor offline)',
      );
      solicitud.headers.set(
        HttpHeaders.acceptHeader,
        'audio/*,application/ogg;q=0.9,application/octet-stream;q=0.5',
      );
      final r = await solicitud.close().timeout(_kTimeoutRespuesta);

      if (_esRedireccion(r.statusCode)) {
        final ubicacion = r.headers.value(HttpHeaders.locationHeader);
        await r.drain<void>().catchError((_) {});
        if (ubicacion == null || ubicacion.trim().isEmpty) {
          throw const ErrorDescarga(
            TipoErrorDescarga.http,
            'El servidor redirigió sin indicar destino.',
          );
        }
        if (salto == _kMaxRedirecciones) {
          throw const ErrorDescarga(
            TipoErrorDescarga.http,
            'La URL tiene demasiadas redirecciones.',
          );
        }
        final siguiente = actual.resolve(ubicacion);
        actual = await validarUrlDescarga(siguiente.toString());
        continue;
      }

      if (r.statusCode != HttpStatus.ok) {
        await r.drain<void>().catchError((_) {});
        throw ErrorDescarga(
          TipoErrorDescarga.http,
          _mensajeHttp(r.statusCode),
        );
      }
      respuesta = r;
      break;
    }

    if (respuesta == null) {
      throw const ErrorDescarga(
        TipoErrorDescarga.http,
        'No se pudo obtener el archivo.',
      );
    }

    final tipo = respuesta.headers.contentType?.mimeType.toLowerCase();
    if (!_tipoPermitido(tipo)) {
      await respuesta.drain<void>().catchError((_) {});
      throw const ErrorDescarga(
        TipoErrorDescarga.tipoNoSoportado,
        'El enlace no apunta a un audio soportado.',
      );
    }

    final total = respuesta.contentLength >= 0
        ? respuesta.contentLength
        : null;
    if (total != null && total > kTamMaximoDescarga) {
      await respuesta.drain<void>().catchError((_) {});
      throw const ErrorDescarga(
        TipoErrorDescarga.demasiadoGrande,
        'El archivo supera el límite de 100 MB.',
      );
    }

    temporal = almacen.crearTemporal();
    sumidero = temporal.openWrite();
    var recibidos = 0;
    final cabecera = BytesBuilder(copy: false);

    await for (final bloque in respuesta.timeout(_kTimeoutInactividad)) {
      _verificarCancelacion(cancelacion);
      recibidos += bloque.length;
      if (recibidos > kTamMaximoDescarga) {
        throw const ErrorDescarga(
          TipoErrorDescarga.demasiadoGrande,
          'El archivo supera el límite de 100 MB.',
        );
      }
      if (cabecera.length < 32) {
        final faltan = 32 - cabecera.length;
        cabecera.add(
          bloque.length <= faltan ? bloque : bloque.sublist(0, faltan),
        );
      }
      sumidero.add(bloque);
      onProgreso?.call(recibidos, total);
    }

    await sumidero.flush();
    await sumidero.close();
    sumidero = null;

    if (recibidos == 0) {
      throw const ErrorDescarga(
        TipoErrorDescarga.tipoNoSoportado,
        'El archivo está vacío.',
      );
    }

    final bytesCabecera = cabecera.toBytes();
    final extension = _extensionPorMagic(bytesCabecera);
    if (extension == null) {
      throw const ErrorDescarga(
        TipoErrorDescarga.tipoNoSoportado,
        'El archivo descargado no parece un audio válido.',
      );
    }

    final nombreSugerido =
        _nombreDesdeCabecera(
          respuesta.headers.value('content-disposition'),
        ) ??
        _nombreDesdeUrl(actual);
    final destino = almacen.destinoUnico(nombreSugerido, extension);
    await temporal.rename(destino.path);
    completado = true;
    return destino;
  } on ErrorDescarga {
    rethrow;
  } on TimeoutException {
    if (cancelacion?.cancelada == true) {
      throw const ErrorDescarga(
        TipoErrorDescarga.cancelada,
        'Descarga cancelada.',
      );
    }
    throw const ErrorDescarga(
      TipoErrorDescarga.timeout,
      'La descarga tardó demasiado en responder.',
    );
  } on HandshakeException {
    if (cancelacion?.cancelada == true) {
      throw const ErrorDescarga(
        TipoErrorDescarga.cancelada,
        'Descarga cancelada.',
      );
    }
    throw const ErrorDescarga(
      TipoErrorDescarga.red,
      'No se pudo establecer una conexión segura con el servidor.',
    );
  } on SocketException {
    if (cancelacion?.cancelada == true) {
      throw const ErrorDescarga(
        TipoErrorDescarga.cancelada,
        'Descarga cancelada.',
      );
    }
    throw const ErrorDescarga(
      TipoErrorDescarga.red,
      'No se pudo conectar con el servidor.',
    );
  } on HttpException {
    if (cancelacion?.cancelada == true) {
      throw const ErrorDescarga(
        TipoErrorDescarga.cancelada,
        'Descarga cancelada.',
      );
    }
    throw const ErrorDescarga(
      TipoErrorDescarga.http,
      'El servidor rechazó la descarga.',
    );
  } on FileSystemException {
    throw const ErrorDescarga(
      TipoErrorDescarga.almacenamiento,
      'No se pudo guardar el archivo en el dispositivo.',
    );
  } catch (_) {
    if (cancelacion?.cancelada == true) {
      throw const ErrorDescarga(
        TipoErrorDescarga.cancelada,
        'Descarga cancelada.',
      );
    }
    throw const ErrorDescarga(
      TipoErrorDescarga.desconocido,
      'No se pudo completar la descarga.',
    );
  } finally {
    cancelacion?.liberar();
    try {
      await sumidero?.close();
    } catch (_) {}
    if (!completado && temporal != null && temporal.existsSync()) {
      try {
        temporal.deleteSync();
      } catch (_) {}
    }
    client.close(force: true);
  }
}

void _verificarCancelacion(CancelacionDescarga? cancelacion) {
  if (cancelacion?.cancelada == true) {
    throw const ErrorDescarga(
      TipoErrorDescarga.cancelada,
      'Descarga cancelada.',
    );
  }
}

bool _esRedireccion(int codigo) =>
    codigo == 301 ||
    codigo == 302 ||
    codigo == 303 ||
    codigo == 307 ||
    codigo == 308;

String _mensajeHttp(int codigo) {
  if (codigo == 401 || codigo == 403) {
    return 'El servidor denegó el acceso al archivo (HTTP $codigo).';
  }
  if (codigo == 404 || codigo == 410) {
    return 'El archivo ya no está disponible (HTTP $codigo).';
  }
  if (codigo == 408 || codigo == 504) {
    return 'El servidor tardó demasiado en responder (HTTP $codigo).';
  }
  if (codigo == 429) {
    return 'El servidor pidió esperar antes de reintentar (HTTP 429).';
  }
  if (codigo >= 500) {
    return 'El servidor tuvo un error (HTTP $codigo).';
  }
  return 'El servidor respondió con error HTTP $codigo.';
}

bool _tipoPermitido(String? mime) {
  if (mime == null || mime.isEmpty) return true;
  if (mime.startsWith('audio/')) return true;
  return mime == 'application/ogg' ||
      mime == 'application/octet-stream' ||
      mime == 'binary/octet-stream';
}

/// Detecta el formato por los primeros bytes y devuelve la extensión final.
String? _extensionPorMagic(Uint8List b) {
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x41 &&
      b[10] == 0x56 &&
      b[11] == 0x45) {
    return 'wav';
  }
  if (b.length >= 4 &&
      b[0] == 0x66 &&
      b[1] == 0x4C &&
      b[2] == 0x61 &&
      b[3] == 0x43) {
    return 'flac';
  }
  if (b.length >= 4 &&
      b[0] == 0x4F &&
      b[1] == 0x67 &&
      b[2] == 0x67 &&
      b[3] == 0x53) {
    return 'ogg';
  }
  if (b.length >= 3 && b[0] == 0x49 && b[1] == 0x44 && b[2] == 0x33) {
    return 'mp3';
  }
  if (b.length >= 8 &&
      b[4] == 0x66 &&
      b[5] == 0x74 &&
      b[6] == 0x79 &&
      b[7] == 0x70) {
    return 'm4a';
  }
  if (b.length >= 2 && b[0] == 0xFF) {
    final segundo = b[1];
    // ADTS (AAC): sync de 12 bits y capa 00.
    if ((segundo & 0xF6) == 0xF0) return 'aac';
    // MP3: sync de 11 bits con capa distinta de 00.
    if ((segundo & 0xE0) == 0xE0 && (segundo & 0x06) != 0) return 'mp3';
  }
  return null;
}

String? _nombreDesdeCabecera(String? cabecera) {
  if (cabecera == null || cabecera.trim().isEmpty) return null;
  final texto = cabecera.trim();

  final extendido = RegExp(
    r"filename\*\s*=\s*(?:UTF-8'')?([^;]+)",
    caseSensitive: false,
  ).firstMatch(texto);
  if (extendido != null) {
    final crudo = extendido.group(1)?.trim().replaceAll('"', '');
    if (crudo != null && crudo.isNotEmpty) {
      try {
        return Uri.decodeComponent(crudo);
      } catch (_) {
        return crudo;
      }
    }
  }

  final simple = RegExp(
    r'filename\s*=\s*"([^"]+)"|filename\s*=\s*([^;]+)',
    caseSensitive: false,
  ).firstMatch(texto);
  if (simple != null) {
    final valor = (simple.group(1) ?? simple.group(2))?.trim();
    if (valor != null && valor.isNotEmpty) return valor;
  }
  return null;
}

String _nombreDesdeUrl(Uri uri) {
  if (uri.pathSegments.isEmpty) return 'audio';
  final ultimo = uri.pathSegments.last.trim();
  if (ultimo.isEmpty) return 'audio';
  final sinExtension = ultimo.contains('.')
      ? ultimo.substring(0, ultimo.lastIndexOf('.'))
      : ultimo;
  final base = sinExtension.trim();
  if (base.isEmpty) return 'audio';
  return base.length > 90 ? base.substring(0, math.min(base.length, 90)) : base;
}
