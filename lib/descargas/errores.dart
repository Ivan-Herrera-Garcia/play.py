/// Errores tipificados de las descargas directas.
enum TipoErrorDescarga {
  urlInvalida,
  red,
  timeout,
  http,
  tipoNoSoportado,
  demasiadoGrande,
  cancelada,
  almacenamiento,
  desconocido,
}

class ErrorDescarga implements Exception {
  const ErrorDescarga(this.tipo, this.mensaje);

  final TipoErrorDescarga tipo;
  final String mensaje;

  @override
  String toString() => mensaje;
}
