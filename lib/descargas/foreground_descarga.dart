import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Puente con el foreground service de Android para descargas.
///
/// En iOS no existe equivalente: las descargas siguen solo en primer plano.
class FondoDescargas {
  static const MethodChannel _canal = MethodChannel('musica_app/descargas_fondo');

  static Future<bool> iniciar() async {
    if (!Platform.isAndroid) return false;
    try {
      final permiso = await Permission.notification.request();
      if (!permiso.isGranted) return false;
      await _canal.invokeMethod<void>('iniciar');
      return true;
    } on PlatformException catch (e) {
      debugPrint('Fondo de descargas: ${e.code} ${e.message}');
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<void> actualizar(int? porcentaje) async {
    if (!Platform.isAndroid) return;
    try {
      await _canal.invokeMethod<void>('actualizar', {
        'progreso': porcentaje ?? -1,
      });
    } catch (_) {}
  }

  static Future<void> detener() async {
    if (!Platform.isAndroid) return;
    try {
      await _canal.invokeMethod<void>('detener');
    } catch (_) {}
  }

  static Future<bool> consumirInterrupcion() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _canal.invokeMethod<bool>('consumirInterrupcion') ?? false;
    } catch (_) {
      return false;
    }
  }
}
