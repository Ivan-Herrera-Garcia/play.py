// Portadas generativas deterministas para pistas sin car?tula.
import 'dart:math' show cos, sin;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../modelos/pista.dart';
import '../tema/tema.dart';

// ======================= Portadas generativas =======================

/// Paletas curadas para portadas generativas (siempre legibles en claro/oscuro).
const _paletasPortada = <List<Color>>[
  [Color(0xFF6C47FF), Color(0xFF12B5E5), Color(0xFFFF7A59)],
  [Color(0xFF1E6BFF), Color(0xFF00C2A8), Color(0xFF7B61FF)],
  [Color(0xFF0E9F6E), Color(0xFF8BD450), Color(0xFF0B7A8C)],
  [Color(0xFFE0563F), Color(0xFFFFB03A), Color(0xFFB9377C)],
  [Color(0xFFB83BFF), Color(0xFFF15A9B), Color(0xFF3E8BFF)],
  [Color(0xFF007A8C), Color(0xFF46C2CB), Color(0xFF8E7CFF)],
  [Color(0xFFD9480F), Color(0xFFF08C00), Color(0xFF845EF7)],
  [Color(0xFF364FC7), Color(0xFF15AABF), Color(0xFF94D82D)],
];

int _semillaTexto(String texto) {
  var h = 0x811C9DC5;
  for (final c in texto.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

int _semillaPortada(Pista pista) {
  final clave = [
    pista.artista?.trim() ?? '',
    pista.album?.trim() ?? '',
  ].where((s) => s.isNotEmpty).join('|');
  return _semillaTexto(clave.isEmpty ? pista.titulo : clave);
}

String _inicialPortada(Pista pista) {
  final fuente = [
    pista.album?.trim() ?? '',
    pista.artista?.trim() ?? '',
    pista.titulo.trim(),
  ].firstWhere((s) => s.isNotEmpty, orElse: () => '♪');
  for (final rune in fuente.runes) {
    final esLetra =
        (rune >= 0x41 && rune <= 0x5A) ||
        (rune >= 0x61 && rune <= 0x7A) ||
        (rune >= 0xC0 && rune <= 0x24F) ||
        (rune >= 0x30 && rune <= 0x39);
    if (esLetra) return String.fromCharCode(rune).toUpperCase();
  }
  return String.fromCharCode(fuente.runes.first).toUpperCase();
}

/// Portada procedural determinista para pistas sin carátula.
class PortadaGenerativa extends StatelessWidget {
  const PortadaGenerativa({
    super.key,
    required this.pista,
    required this.tam,
    required this.estilo,
    this.radio,
    this.fase = 0,
  });

  final Pista pista;
  final double tam;
  final EstiloPortada estilo;
  final BorderRadius? radio;
  final double fase;

  @override
  Widget build(BuildContext context) {
    final semilla = _semillaPortada(pista);
    final colores = _paletasPortada[semilla % _paletasPortada.length];

    final Widget arte;
    switch (estilo) {
      case EstiloPortada.aurora:
        arte = CustomPaint(painter: _PintorAurora(semilla, colores, fase));
      case EstiloPortada.vinilo:
        arte = CustomPaint(painter: _PintorVinilo(semilla, colores, fase));
      case EstiloPortada.monograma:
        final medio = Color.lerp(colores[0], colores[1], 0.5)!;
        final tinta =
            ThemeData.estimateBrightnessForColor(medio) == Brightness.dark
            ? Colors.white
            : Paleta.claroTexto;
        arte = CustomPaint(
          painter: _PintorMonograma(semilla, colores, fase),
          child: Center(
            child: Text(
              _inicialPortada(pista),
              style: TextStyle(
                color: tinta,
                fontSize: tam * 0.44,
                fontWeight: FontWeight.w800,
                height: 1,
                letterSpacing: -1,
                shadows: [
                  Shadow(
                    color: conAlfa(Colors.black, 0.18),
                    blurRadius: tam * 0.08,
                    offset: Offset(0, tam * 0.02),
                  ),
                ],
              ),
            ),
          ),
        );
    }

    return ClipRRect(
      borderRadius: radio ?? BorderRadius.circular(tam * 0.28),
      child: SizedBox(width: tam, height: tam, child: arte),
    );
  }
}

class _PintorAurora extends CustomPainter {
  const _PintorAurora(this.semilla, this.colores, this.fase);

  final int semilla;
  final List<Color> colores;
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width;
    final rect = Offset.zero & size;
    final inclinacion = (((semilla >> 8) % 3) - 1) * 0.25;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1, -1 + inclinacion),
          end: Alignment(1, 1 - inclinacion),
          colors: [colores[0], colores[1]],
        ).createShader(rect),
    );

    void mancha(Offset centro, double radio, Color color, double alfa) {
      canvas.drawCircle(
        centro,
        radio,
        Paint()
          ..shader = RadialGradient(
            colors: [conAlfa(color, alfa), conAlfa(color, 0)],
          ).createShader(Rect.fromCircle(center: centro, radius: radio)),
      );
    }

    final x1 = 0.15 + ((semilla & 0xFF) / 255) * 0.35 + 0.05 * sin(fase + 0.4);
    final y1 = 0.10 + (((semilla >> 8) & 0xFF) / 255) * 0.35 + 0.04 * cos(fase * 0.8);
    final x2 = 0.60 + (((semilla >> 16) & 0xFF) / 255) * 0.25 + 0.05 * sin(fase * 0.9 + 2.0);
    final y2 = 0.55 + (((semilla >> 24) & 0xFF) / 255) * 0.30 + 0.04 * cos(fase + 1.3);
    mancha(
      Offset(r * x1, r * y1),
      r * (0.62 + ((semilla >> 4) & 7) / 100),
      colores[2],
      0.60,
    );
    mancha(Offset(r * x2, r * y2), r * 0.55, colores[0], 0.55);
    mancha(Offset(r * 0.85, r * 0.18), r * 0.35, Colors.white, 0.20);

    final onda = Path()
      ..moveTo(0, r * (0.60 + ((semilla >> 12) & 7) / 50))
      ..cubicTo(
        r * 0.35,
        r * (0.46 + 0.05 * sin(fase)),
        r * 0.68,
        r * (0.80 + 0.05 * cos(fase * 0.9)),
        r,
        r * 0.52,
      )
      ..lineTo(r, r)
      ..lineTo(0, r)
      ..close();
    canvas.drawPath(onda, Paint()..color = conAlfa(colores[1], 0.34));

    final brillo = Path()
      ..moveTo(-r * 0.1, r * 0.10)
      ..lineTo(r * 0.45, -r * 0.1)
      ..lineTo(r * 0.18, r * 0.62)
      ..lineTo(-r * 0.2, r * 0.5)
      ..close();
    canvas.drawPath(brillo, Paint()..color = conAlfa(Colors.white, 0.10));
  }

  @override
  bool shouldRepaint(covariant _PintorAurora oldDelegate) =>
      oldDelegate.semilla != semilla ||
      oldDelegate.fase != fase ||
      oldDelegate.colores[0] != colores[0] ||
      oldDelegate.colores[1] != colores[1] ||
      oldDelegate.colores[2] != colores[2];
}

class _PintorVinilo extends CustomPainter {
  const _PintorVinilo(this.semilla, this.colores, this.fase);

  final int semilla;
  final List<Color> colores;
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colores[1], colores[0]],
        ).createShader(rect),
    );

    final acentoX = 0.14 + ((semilla & 7) / 7) * 0.10;
    canvas.drawCircle(
      Offset(r * acentoX, r * 0.18),
      r * 0.30,
      Paint()..color = conAlfa(colores[2], 0.40),
    );
    canvas.drawCircle(
      Offset(r * 0.92, r * 0.88),
      r * 0.34,
      Paint()..color = conAlfa(Colors.white, 0.10),
    );

    final centro = Offset(r * 0.5, r * 0.5);
    final radioDisco = r * 0.41;
    canvas.drawCircle(
      centro.translate(0, r * 0.025),
      radioDisco,
      Paint()..color = conAlfa(Colors.black, 0.26),
    );
    canvas.save();
    canvas.translate(centro.dx, centro.dy);
    canvas.rotate(fase);
    canvas.translate(-centro.dx, -centro.dy);
    canvas.drawCircle(
      centro,
      radioDisco,
      Paint()..color = const Color(0xFF14121B),
    );

    final surcos = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.008;
    for (var i = 0; i < 6; i++) {
      surcos.color = conAlfa(Colors.white, i.isEven ? 0.10 : 0.05);
      canvas.drawCircle(centro, radioDisco * (0.88 - i * 0.085), surcos);
    }

    final arcoRadio = radioDisco * 0.72;
    canvas.drawArc(
      Rect.fromCircle(center: centro, radius: arcoRadio),
      -2.5,
      1.15,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.035
        ..strokeCap = StrokeCap.round
        ..color = conAlfa(Colors.white, 0.18),
    );
    canvas.drawArc(
      Rect.fromCircle(center: centro, radius: arcoRadio),
      0.65,
      0.7,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.035
        ..strokeCap = StrokeCap.round
        ..color = conAlfa(Colors.white, 0.10),
    );

    final radioEtiqueta = radioDisco * 0.36;
    canvas.drawCircle(
      centro,
      radioEtiqueta,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colores[2], colores[0]],
        ).createShader(
          Rect.fromCircle(center: centro, radius: radioEtiqueta),
        ),
    );
    canvas.drawCircle(
      centro,
      radioDisco * 0.055,
      Paint()..color = const Color(0xFF14121B),
    );
    // Punto guía en la etiqueta para que el giro sea perceptible.
    canvas.drawCircle(
      Offset(centro.dx, centro.dy - radioEtiqueta * 0.62),
      radioEtiqueta * 0.14,
      Paint()..color = conAlfa(Colors.white, 0.85),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PintorVinilo oldDelegate) =>
      oldDelegate.semilla != semilla ||
      oldDelegate.fase != fase ||
      oldDelegate.colores[0] != colores[0] ||
      oldDelegate.colores[1] != colores[1] ||
      oldDelegate.colores[2] != colores[2];
}

class _PintorMonograma extends CustomPainter {
  const _PintorMonograma(this.semilla, this.colores, this.fase);

  final int semilla;
  final List<Color> colores;
  final double fase;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width;
    final rect = Offset.zero & size;
    final inclinacion = (((semilla >> 5) % 3) - 1) * 0.25;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1, -1 + inclinacion),
          end: Alignment(1, 1 - inclinacion),
          colors: [colores[0], colores[1]],
        ).createShader(rect),
    );
    final orbita = Offset(
      sin(fase) * r * 0.045,
      cos(fase) * r * 0.045,
    );
    canvas.drawCircle(
      Offset(r * 0.82, r * 0.20) + orbita,
      r * (0.42 + 0.03 * sin(fase * 0.8)),
      Paint()..color = conAlfa(colores[2], 0.38),
    );
    canvas.drawCircle(
      Offset(r * (0.05 + ((semilla & 7) / 7) * 0.15), r * 0.95) - orbita,
      r * (0.48 + 0.025 * cos(fase)),
      Paint()..color = conAlfa(Colors.white, 0.10),
    );
    canvas.drawCircle(
      Offset(r * 0.5, r * 0.5),
      r * (0.36 + 0.015 * sin(fase * 0.9 + 1.2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.025
        ..color = conAlfa(Colors.white, 0.15),
    );
  }

  @override
  bool shouldRepaint(covariant _PintorMonograma oldDelegate) =>
      oldDelegate.semilla != semilla ||
      oldDelegate.fase != fase ||
      oldDelegate.colores[0] != colores[0] ||
      oldDelegate.colores[1] != colores[1] ||
      oldDelegate.colores[2] != colores[2];
}
