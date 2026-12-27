import 'package:path/path.dart' as p;

class Pista {
  const Pista({
    required this.ruta,
    required this.titulo,
    this.artista,
    this.album,
    this.duracion,
    this.portada,
    this.tam = 0,
    this.mod = 0,
  });

  final String ruta;
  final String titulo;
  final String? artista;
  final String? album;
  final Duration? duracion;

  /// Ruta de la carátula extraída (archivo en caché) o null si no tiene.
  final String? portada;

  /// Tamaño y fecha de modificación: sirven para invalidar la caché.
  final int tam;
  final int mod;

  Map<String, Object?> toMap() => {
    'ruta': ruta,
    'titulo': titulo,
    'artista': artista,
    'album': album,
    'dur': duracion?.inMilliseconds,
    'portada': portada,
    'tam': tam,
    'mod': mod,
  };

  Pista copyWith({String? portada}) => Pista(
    ruta: ruta,
    titulo: titulo,
    artista: artista,
    album: album,
    duracion: duracion,
    portada: portada ?? this.portada,
    tam: tam,
    mod: mod,
  );

  factory Pista.fromMap(Map<String, Object?> m) {
    String? limpio(Object? v) {
      final s = (v as String?)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final ruta = m['ruta'] as String;
    final dur = m['dur'] as int?;
    return Pista(
      ruta: ruta,
      titulo: limpio(m['titulo']) ?? p.basenameWithoutExtension(ruta),
      artista: limpio(m['artista']),
      album: limpio(m['album']) ?? p.basename(p.dirname(ruta)),
      duracion: (dur != null && dur > 0) ? Duration(milliseconds: dur) : null,
      portada: limpio(m['portada']),
      tam: (m['tam'] as int?) ?? 0,
      mod: (m['mod'] as int?) ?? 0,
    );
  }
}
