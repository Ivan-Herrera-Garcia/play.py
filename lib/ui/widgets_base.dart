// Widgets base compartidos por las pantallas de Play.py.
import 'dart:math' show pi, sin;
import 'dart:ui' as ui;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../tema/tema.dart';

/// Superficie de cristal esmerilado (blur + translúcido + borde de luz).
class GlassBox extends StatelessWidget {
  const GlassBox({
    super.key,
    required this.child,
    this.radius = Cristal.radio,
    this.padding,
    this.blur = Cristal.blur,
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
                colors: dark
                    ? [
                        conAlfa(Colors.white, Cristal.luzOscuroInicio),
                        conAlfa(Colors.white, Cristal.luzOscuroFin),
                      ]
                    : [
                        conAlfa(Colors.white, Cristal.luzClaroInicio),
                        conAlfa(Colors.white, Cristal.luzClaroFin),
                      ],
              )
            : null,
        border: Border.all(
          color: conAlfa(
            Colors.white,
            dark ? Cristal.bordeOscuro : Cristal.bordeClaro,
          ),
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

/// Superficie común de las hojas modales (glass en iOS, tonal en Android).
class SuperficieHoja extends StatelessWidget {
  const SuperficieHoja({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = esIos(context);
    final radio = BorderRadius.circular(Radios.xxl);

    if (ios) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radio,
          boxShadow: [
            BoxShadow(
              color: conAlfa(scheme.shadow, oscuro ? 0.45 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: GlassBox(
          radius: Radios.xxl,
          blur: Cristal.blurPanel,
          child: Material(type: MaterialType.transparency, child: child),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radio,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.surfaceContainerHigh, scheme.surfaceContainer],
        ),
        border: Border.all(
          color: conAlfa(scheme.outlineVariant, oscuro ? 0.45 : 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: conAlfa(scheme.shadow, oscuro ? 0.45 : 0.16),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radio,
        child: Material(type: MaterialType.transparency, child: child),
      ),
    );
  }
}

/// Asa superior de las hojas modales.
class AsaHoja extends StatelessWidget {
  const AsaHoja({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: Espacios.sm,
        bottom: Espacios.xs,
      ),
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: conAlfa(Theme.of(context).colorScheme.onSurfaceVariant, 0.35),
          borderRadius: BorderRadius.circular(Radios.pastilla),
        ),
      ),
    );
  }
}

/// Fondo con degradado y manchas de color (le da algo que "desenfocar" al glass).
class Fondo extends StatelessWidget {
  const Fondo({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final ios = esIos(context);
    final intensidad = ios ? 0.42 : 0.16;
    final fin = oscuro ? Paleta.fondoOscuroFin : Paleta.fondoClaroFin;
    final inicio = Color.lerp(
      fin,
      scheme.primaryContainer,
      oscuro ? 0.28 : 0.52,
    )!;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [inicio, fin],
            ),
          ),
        ),
        Positioned(
          top: -100,
          left: -80,
          child: _Mancha(
            color: scheme.primary,
            tam: 340,
            intensidad: intensidad,
          ),
        ),
        Positioned(
          top: 300,
          right: -120,
          child: _Mancha(
            color: scheme.tertiary,
            tam: 320,
            intensidad: intensidad * 0.9,
          ),
        ),
        Positioned(
          bottom: -90,
          left: -60,
          child: _Mancha(
            color: scheme.secondary,
            tam: 300,
            intensidad: intensidad * 0.8,
          ),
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
          colors: [conAlfa(color, intensidad), conAlfa(color, 0)],
        ),
      ),
    );
  }
}

/// Barras animadas que marcan la pista activa en la cola.
class Ecualizador extends StatefulWidget {
  const Ecualizador({super.key, required this.color});

  final Color color;

  @override
  State<Ecualizador> createState() => _EcualizadorState();
}

class _EcualizadorState extends State<Ecualizador>
    with SingleTickerProviderStateMixin {
  late final AnimationController _control;

  @override
  void initState() {
    super.initState();
    _control = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 14,
        height: 18,
        child: AnimatedBuilder(
          animation: _control,
          builder: (context, _) {
            final t = _control.value * pi;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 3,
                    height: 6 + 12 * (0.5 + 0.5 * sin(t + i * 1.9)),
                    decoration: BoxDecoration(
                      color: widget.color,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Aplica un brillo diagonal animado a las siluetas de un esqueleto.
class _BrilloShimmer extends StatefulWidget {
  const _BrilloShimmer({
    required this.colorBase,
    required this.colorBrillo,
    required this.child,
  });

  final Color colorBase;
  final Color colorBrillo;
  final Widget child;

  @override
  State<_BrilloShimmer> createState() => _BrilloShimmerState();
}

class _BrilloShimmerState extends State<_BrilloShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _control;

  @override
  void initState() {
    super.initState();
    _control = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _control,
      child: widget.child,
      builder: (context, hijo) {
        final avance = -1.5 + 3 * _control.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment(avance - 1, 0),
            end: Alignment(avance + 1, 0),
            colors: [widget.colorBase, widget.colorBrillo, widget.colorBase],
            stops: const [0.35, 0.5, 0.65],
          ).createShader(bounds),
          child: hijo,
        );
      },
    );
  }
}

/// Esqueleto de carga inicial con la misma silueta que la cola real.
class EsqueletoCola extends StatelessWidget {
  const EsqueletoCola({super.key});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    final base = scheme.surfaceContainerHigh;
    final brillo = oscuro
        ? scheme.surfaceContainerHighest
        : scheme.surfaceContainerLowest;

    Widget bloque({
      double? ancho,
      required double alto,
      double radio = Radios.sm,
    }) {
      return Container(
        width: ancho,
        height: alto,
        decoration: BoxDecoration(
          color: base,
          borderRadius: BorderRadius.circular(radio),
        ),
      );
    }

    return _BrilloShimmer(
      colorBase: base,
      colorBrillo: brillo,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Espacios.lg,
          Espacios.xs,
          Espacios.lg,
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bloque(ancho: 150, alto: 24),
            const SizedBox(height: Espacios.sm),
            bloque(ancho: 96, alto: 14),
            const SizedBox(height: Espacios.lg),
            for (var i = 0; i < 5; i++) ...[
              _FilaEsqueleto(colorBase: base),
              if (i < 4) const SizedBox(height: 6),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilaEsqueleto extends StatelessWidget {
  const _FilaEsqueleto({required this.colorBase});

  final Color colorBase;

  @override
  Widget build(BuildContext context) {
    Widget barra({
      double? ancho,
      required double alto,
      double radio = 6,
    }) {
      return Container(
        width: ancho,
        height: alto,
        decoration: BoxDecoration(
          color: colorBase,
          borderRadius: BorderRadius.circular(radio),
        ),
      );
    }

    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: conAlfa(colorBase, 0.28),
        borderRadius: BorderRadius.circular(Radios.xl),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: colorBase,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          const SizedBox(width: Espacios.sm),
          Expanded(
            child: LayoutBuilder(
              builder: (context, restricciones) {
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    barra(ancho: restricciones.maxWidth * 0.72, alto: 14),
                    const SizedBox(height: 8),
                    barra(ancho: restricciones.maxWidth * 0.46, alto: 11),
                  ],
                );
              },
            ),
          ),
          const SizedBox(width: Espacios.sm),
          barra(ancho: 34, alto: 11),
          const SizedBox(width: Espacios.sm),
          barra(ancho: 14, alto: 20, radio: 7),
        ],
      ),
    );
  }
}

/// Burbuja decorativa con icono para el estado vacío.
class BurbujaIcono extends StatelessWidget {
  const BurbujaIcono({
    super.key,
    required this.color,
    required this.iconColor,
    required this.icono,
  });

  final Color color;
  final Color iconColor;
  final IconData icono;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: conAlfa(scheme.shadow, 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icono, size: 22, color: iconColor),
    );
  }
}
