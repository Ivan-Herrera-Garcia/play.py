import 'dart:async';
import 'dart:io';

import 'errores.dart';

const _kTamMaximoUrl = 2048;
const _kTimeoutDns = Duration(seconds: 8);

/// Valida que el texto sea una URL HTTPS directa a un recurso público.
///
/// Rechaza esquemas distintos de HTTPS, credenciales embebidas, puertos no
/// estándar y cualquier host que resuelva a una IP privada/local (SSRF).
Future<Uri> validarUrlDescarga(String texto) async {
  final recortado = texto.trim();
  if (recortado.isEmpty) {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'Pega una URL de audio.',
    );
  }
  if (recortado.length > _kTamMaximoUrl) {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'La URL es demasiado larga.',
    );
  }

  final uri = Uri.tryParse(recortado);
  if (uri == null || !uri.hasScheme || uri.scheme.toLowerCase() != 'https') {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'Solo se admiten URLs HTTPS.',
    );
  }
  if (uri.host.isEmpty) {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'La URL no tiene un dominio válido.',
    );
  }
  if (uri.userInfo.isNotEmpty) {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'La URL no debe incluir usuario ni contraseña.',
    );
  }
  if (uri.hasPort && uri.port != 443) {
    throw const ErrorDescarga(
      TipoErrorDescarga.urlInvalida,
      'Solo se admite el puerto HTTPS estándar (443).',
    );
  }

  final List<InternetAddress> direcciones;
  try {
    direcciones = await InternetAddress.lookup(
      uri.host,
    ).timeout(_kTimeoutDns);
  } on TimeoutException {
    throw const ErrorDescarga(
      TipoErrorDescarga.timeout,
      'El dominio tardó demasiado en responder.',
    );
  } on SocketException {
    throw const ErrorDescarga(
      TipoErrorDescarga.red,
      'No se pudo resolver el dominio de la URL.',
    );
  }
  if (direcciones.isEmpty) {
    throw const ErrorDescarga(
      TipoErrorDescarga.red,
      'No se pudo resolver el dominio de la URL.',
    );
  }
  for (final direccion in direcciones) {
    if (!_esIpPublica(direccion)) {
      throw const ErrorDescarga(
        TipoErrorDescarga.urlInvalida,
        'La URL apunta a una dirección privada o local.',
      );
    }
  }
  return uri;
}

/// Indica si una dirección es utilizable en internet y no es interna.
bool _esIpPublica(InternetAddress direccion) {
  if (direccion.isLoopback || direccion.isLinkLocal || direccion.isMulticast) {
    return false;
  }
  final bytes = direccion.rawAddress;
  if (bytes.length == 4) {
    return _esIpv4Publica(bytes);
  }
  if (bytes.length == 16) {
    // :: (sin especificar) y ::1 ya caen por isLoopback/servicios, pero se
    // comprueban por claridad.
    var todoCero = true;
    for (final b in bytes) {
      if (b != 0) {
        todoCero = false;
        break;
      }
    }
    if (todoCero) return false;
    // IPv4 mapeada: ::ffff:a.b.c.d -> validar como IPv4.
    var esMapeada = true;
    for (var i = 0; i < 10; i++) {
      if (bytes[i] != 0) {
        esMapeada = false;
        break;
      }
    }
    if (esMapeada &&
        bytes[10] == 0xFF &&
        bytes[11] == 0xFF) {
      return _esIpv4Publica(bytes.sublist(12, 16));
    }
    // fc00::/7 (unique local) y documentación 2001:db8::/32.
    if ((bytes[0] & 0xFE) == 0xFC) return false;
    if (bytes[0] == 0x20 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x0D &&
        bytes[3] == 0xB8) {
      return false;
    }
    return true;
  }
  return false;
}

bool _esIpv4Publica(List<int> b) {
  if (b.length != 4) return false;
  final a = b[0];
  final bb = b[1];
  final c = b[2];
  final d = b[3];
  if (a == 0) return false; // 0.0.0.0/8
  if (a == 10) return false; // 10/8
  if (a == 100 && bb >= 64 && bb <= 127) return false; // CGNAT
  if (a == 127) return false; // loopback
  if (a == 169 && bb == 254) return false; // link-local
  if (a == 172 && bb >= 16 && bb <= 31) return false; // 172.16/12
  if (a == 192 && bb == 0 && c == 0) return false;
  if (a == 192 && bb == 0 && c == 2) return false;
  if (a == 192 && bb == 168) return false;
  if (a == 198 && (bb == 18 || bb == 19)) return false; // benchmark
  if (a == 198 && bb == 51 && c == 100) return false;
  if (a == 203 && bb == 0 && c == 113) return false;
  if (a >= 224) return false; // multicast + reservado
  if (a == 255 && bb == 255 && c == 255 && d == 255) return false;
  return true;
}
