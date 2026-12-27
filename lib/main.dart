import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show cos, min, pi, sin;
import 'dart:typed_data' show BytesBuilder, Uint8List;
import 'dart:ui' as ui;

import 'package:audio_metadata_reader/audio_metadata_reader.dart'
    show readMetadata;
import 'package:audio_session/audio_session.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/foundation.dart' show compute, listEquals;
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

  // Sesión de audio: define el comportamiento ante llamadas, notificaciones,
  // otras apps de audio y audífonos (ducking, pausa, reanudación).
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.ivan.musica.channel.audio',
    androidNotificationChannelName: 'Reproducción de música',
    androidNotificationOngoing: true,
    artDownscaleWidth: _kPortadaAudioPx,
    artDownscaleHeight: _kPortadaAudioPx,
  );
  final ajustes = ControladorAjustes();
  await ajustes.cargar();
  runApp(MusicaApp(ajustes: ajustes));
}

// ======================= Utilidades de estilo =======================

bool _ios(BuildContext c) => Theme.of(c).platform == TargetPlatform.iOS;

Color _a(Color c, double opacidad) =>
    c.withAlpha((opacidad.clamp(0.0, 1.0) * 255).round());

IconData _icono(BuildContext c, IconData material, IconData cupertino) =>
    _ios(c) ? cupertino : material;

// ======================= Sistema de diseño =======================
//
// Tokens centrales de Play.py. Los widgets deben consumir
// `Theme.of(context).colorScheme`, `textTheme` y estas constantes en vez
// de colores, radios o duraciones sueltas.

/// Paleta base. Único lugar con colores crudos de marca.
abstract final class Paleta {
  // Fondo base (el inicio del degradado se tiñe con el acento activo)
  static const fondoClaroFin = Color(0xFFFFFBFE);
  static const fondoOscuroFin = Color(0xFF09070F);

  // Superficies claras (porcelana lavanda)
  static const claroSuperficie = Color(0xFFFCF9FF);
  static const claroSuperficieMin = Color(0xFFFFFFFF);
  static const claroSuperficieBaja = Color(0xFFF8F3FE);
  static const claroSuperficieMedia = Color(0xFFF2ECFA);
  static const claroSuperficieAlta = Color(0xFFECE4F7);
  static const claroSuperficieMax = Color(0xFFE5DCF3);
  static const claroTexto = Color(0xFF1B1725);
  static const claroTextoSuave = Color(0xFF4A4459);
  static const claroBorde = Color(0xFF7C7591);
  static const claroBordeSuave = Color(0xFFCEC5E0);

  // Superficies oscuras (tinta violácea)
  static const oscuroSuperficie = Color(0xFF100E17);
  static const oscuroSuperficieMin = Color(0xFF0A0810);
  static const oscuroSuperficieBaja = Color(0xFF171420);
  static const oscuroSuperficieMedia = Color(0xFF1C1827);
  static const oscuroSuperficieAlta = Color(0xFF262132);
  static const oscuroSuperficieMax = Color(0xFF312B3F);
  static const oscuroTexto = Color(0xFFECE6F7);
  static const oscuroTextoSuave = Color(0xFFB5ADC8);
  static const oscuroBorde = Color(0xFF9189A6);
  static const oscuroBordeSuave = Color(0xFF4A4359);

  // Secundarios (violeta grisáceo)
  static const secundarioClaro = Color(0xFF61548A);
  static const sobreSecundarioClaro = Color(0xFFFFFFFF);
  static const contenedorSecundarioClaro = Color(0xFFE7DEFF);
  static const sobreContenedorSecundarioClaro = Color(0xFF1E1145);
  static const secundarioOscuro = Color(0xFFCCC0F5);
  static const sobreSecundarioOscuro = Color(0xFF322559);
  static const contenedorSecundarioOscuro = Color(0xFF493C70);
  static const sobreContenedorSecundarioOscuro = Color(0xFFE7DEFF);

  // Terciarios (cian del icono de la app)
  static const terciarioClaro = Color(0xFF006D93);
  static const sobreTerciarioClaro = Color(0xFFFFFFFF);
  static const contenedorTerciarioClaro = Color(0xFFC4E8FF);
  static const sobreContenedorTerciarioClaro = Color(0xFF001E2C);
  static const terciarioOscuro = Color(0xFF7FD0FF);
  static const sobreTerciarioOscuro = Color(0xFF003549);
  static const contenedorTerciarioOscuro = Color(0xFF004C68);
  static const sobreContenedorTerciarioOscuro = Color(0xFFC4E8FF);
}

/// Acentos disponibles. El violeta "Aurora" conserva la paleta curada original.
enum AcentoTema {
  aurora('Aurora', Color(0xFF6C47FF)),
  oceano('Océano', Color(0xFF1E6BFF)),
  bosque('Bosque', Color(0xFF0E9F6E)),
  atardecer('Atardecer', Color(0xFFE0563F));

  const AcentoTema(this.nombre, this.semilla);

  final String nombre;
  final Color semilla;
}

/// Estilos de portada generativa para pistas sin carátula.
enum EstiloPortada {
  aurora('Aurora'),
  vinilo('Vinilo'),
  monograma('Monograma');

  const EstiloPortada(this.nombre);

  final String nombre;
}

/// Escala de espaciado en múltiplos de 4.
abstract final class Espacios {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;
}

/// Radios consistentes para superficies, hojas y controles.
abstract final class Radios {
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const control = 22.0;
  static const xl = 24.0;
  static const xxl = 28.0;
  static const panel = 32.0;
  static const pastilla = 999.0;
}

/// Duraciones y curvas compartidas por micro-interacciones.
abstract final class Movimiento {
  static const rapida = Duration(milliseconds: 140);
  static const media = Duration(milliseconds: 240);
  static const lenta = Duration(milliseconds: 420);
  static const curva = Curves.easeOutCubic;
}

/// Valores del vidrio esmerilado del camino iOS.
abstract final class Cristal {
  static const radio = 24.0;
  static const blur = 24.0;
  static const blurControl = 20.0;
  static const blurPanel = 32.0;
  static const bordeClaro = 0.78;
  static const bordeOscuro = 0.20;
  static const luzClaroInicio = 0.64;
  static const luzClaroFin = 0.30;
  static const luzOscuroInicio = 0.16;
  static const luzOscuroFin = 0.05;
  static const tinteFilaClaro = 0.58;
  static const tinteFilaOscuro = 0.08;
}

ColorScheme _esquema(Brightness brillo, AcentoTema acento) {
  final oscuro = brillo == Brightness.dark;
  var base = ColorScheme.fromSeed(
    seedColor: acento.semilla,
    brightness: brillo,
  );

  // Aurora conserva los secundarios/terciarios curados a mano; el resto de
  // acentos usa la armonía generada por Material 3 a partir de su semilla.
  if (acento == AcentoTema.aurora) {
    base = base.copyWith(
      secondary: oscuro ? Paleta.secundarioOscuro : Paleta.secundarioClaro,
      onSecondary: oscuro
          ? Paleta.sobreSecundarioOscuro
          : Paleta.sobreSecundarioClaro,
      secondaryContainer: oscuro
          ? Paleta.contenedorSecundarioOscuro
          : Paleta.contenedorSecundarioClaro,
      onSecondaryContainer: oscuro
          ? Paleta.sobreContenedorSecundarioOscuro
          : Paleta.sobreContenedorSecundarioClaro,
      tertiary: oscuro ? Paleta.terciarioOscuro : Paleta.terciarioClaro,
      onTertiary: oscuro
          ? Paleta.sobreTerciarioOscuro
          : Paleta.sobreTerciarioClaro,
      tertiaryContainer: oscuro
          ? Paleta.contenedorTerciarioOscuro
          : Paleta.contenedorTerciarioClaro,
      onTertiaryContainer: oscuro
          ? Paleta.sobreContenedorTerciarioOscuro
          : Paleta.sobreContenedorTerciarioClaro,
    );
  }

  if (oscuro) {
    return base.copyWith(
      surface: Paleta.oscuroSuperficie,
      surfaceContainerLowest: Paleta.oscuroSuperficieMin,
      surfaceContainerLow: Paleta.oscuroSuperficieBaja,
      surfaceContainer: Paleta.oscuroSuperficieMedia,
      surfaceContainerHigh: Paleta.oscuroSuperficieAlta,
      surfaceContainerHighest: Paleta.oscuroSuperficieMax,
      onSurface: Paleta.oscuroTexto,
      onSurfaceVariant: Paleta.oscuroTextoSuave,
      outline: Paleta.oscuroBorde,
      outlineVariant: Paleta.oscuroBordeSuave,
    );
  }

  return base.copyWith(
    surface: Paleta.claroSuperficie,
    surfaceContainerLowest: Paleta.claroSuperficieMin,
    surfaceContainerLow: Paleta.claroSuperficieBaja,
    surfaceContainer: Paleta.claroSuperficieMedia,
    surfaceContainerHigh: Paleta.claroSuperficieAlta,
    surfaceContainerHighest: Paleta.claroSuperficieMax,
    onSurface: Paleta.claroTexto,
    onSurfaceVariant: Paleta.claroTextoSuave,
    outline: Paleta.claroBorde,
    outlineVariant: Paleta.claroBordeSuave,
  );
}

TextTheme _tipografia(TextTheme base) {
  return base.copyWith(
    displayLarge: base.displayLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -1.2,
      height: 1.05,
    ),
    displayMedium: base.displayMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -1.0,
      height: 1.08,
    ),
    displaySmall: base.displaySmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
      height: 1.12,
    ),
    headlineLarge: base.headlineLarge?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.8,
      height: 1.15,
    ),
    headlineMedium: base.headlineMedium?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: 1.18,
    ),
    headlineSmall: base.headlineSmall?.copyWith(
      fontWeight: FontWeight.w800,
      letterSpacing: -0.4,
      height: 1.2,
    ),
    titleLarge: base.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      height: 1.25,
    ),
    titleMedium: base.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.1,
      height: 1.3,
    ),
    titleSmall: base.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
      height: 1.3,
    ),
    bodyLarge: base.bodyLarge?.copyWith(
      fontWeight: FontWeight.w400,
      height: 1.45,
    ),
    bodyMedium: base.bodyMedium?.copyWith(
      fontWeight: FontWeight.w400,
      height: 1.45,
    ),
    bodySmall: base.bodySmall?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w400,
      height: 1.35,
    ),
    labelLarge: base.labelLarge?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.1,
    ),
    labelMedium: base.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
    ),
    labelSmall: base.labelSmall?.copyWith(
      fontWeight: FontWeight.w500,
      letterSpacing: 0.2,
    ),
  );
}

ThemeData _tema(Brightness brillo, AcentoTema acento) {
  final scheme = _esquema(brillo, acento);
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final texto = _tipografia(base.textTheme);

  return base.copyWith(
    textTheme: texto,
    primaryTextTheme: _tipografia(base.primaryTextTheme),
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: texto.headlineSmall?.copyWith(color: scheme.onSurface),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: texto.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
        fontWeight: FontWeight.w500,
      ),
      actionTextColor: scheme.inversePrimary,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(
        Espacios.md,
        0,
        Espacios.md,
        Espacios.md,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radios.md),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      modalBackgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      modalElevation: 0,
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: _a(scheme.onSurface, 0.08),
      circularTrackColor: _a(scheme.onSurface, 0.08),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(
          horizontal: Espacios.xl,
          vertical: Espacios.md,
        ),
        shape: const StadiumBorder(),
        textStyle: texto.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 4,
      activeTrackColor: scheme.primary,
      inactiveTrackColor: _a(scheme.onSurface, 0.12),
      thumbColor: scheme.primary,
      overlayColor: _a(scheme.primary, 0.12),
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      trackShape: const RoundedRectSliderTrackShape(),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: texto.titleMedium,
      subtitleTextStyle: texto.bodySmall?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      iconColor: scheme.onSurfaceVariant,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(Radios.sm),
      ),
      textStyle: texto.bodySmall?.copyWith(
        color: scheme.onInverseSurface,
        fontWeight: FontWeight.w600,
      ),
      waitDuration: const Duration(milliseconds: 500),
    ),
  );
}

/// Estado compartido de los ajustes (tema y portadas) con persistencia local.
class ControladorAjustes extends ChangeNotifier {
  ThemeMode _modo = ThemeMode.system;
  AcentoTema _acento = AcentoTema.aurora;
  bool _portadasGenerativas = true;
  EstiloPortada _estiloPortada = EstiloPortada.aurora;
  bool _visualizadorActivo = false;
  bool _descargarCaratulas = false;

  ThemeMode get modo => _modo;
  AcentoTema get acento => _acento;
  bool get portadasGenerativas => _portadasGenerativas;
  EstiloPortada get estiloPortada => _estiloPortada;
  bool get visualizadorActivo => _visualizadorActivo;
  bool get descargarCaratulas => _descargarCaratulas;

  Future<void> cargar() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final modoGuardado = prefs.getString(_kTemaModoKey);
      final acentoGuardado = prefs.getString(_kTemaAcentoKey);
      final portadasGuardadas = prefs.getBool(_kPortadasGenerativasKey);
      final estiloGuardado = prefs.getString(_kPortadasEstiloKey);
      final visualizadorGuardado = prefs.getBool(_kVisualizadorKey);
      final descargarCaratulasGuardado = prefs.getBool(_kDescargarCaratulasKey);
      for (final m in ThemeMode.values) {
        if (m.name == modoGuardado) {
          _modo = m;
          break;
        }
      }
      for (final a in AcentoTema.values) {
        if (a.name == acentoGuardado) {
          _acento = a;
          break;
        }
      }
      for (final e in EstiloPortada.values) {
        if (e.name == estiloGuardado) {
          _estiloPortada = e;
          break;
        }
      }
      if (portadasGuardadas != null) {
        _portadasGenerativas = portadasGuardadas;
      }
      if (visualizadorGuardado != null) {
        _visualizadorActivo = visualizadorGuardado;
      }
      if (descargarCaratulasGuardado != null) {
        _descargarCaratulas = descargarCaratulasGuardado;
      }
      notifyListeners();
    } catch (e) {
      debugPrint('No se pudieron leer los ajustes guardados: $e');
    }
  }

  Future<void> establecerModo(ThemeMode modo) async {
    if (_modo == modo) return;
    _modo = modo;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kTemaModoKey, modo.name);
    } catch (e) {
      debugPrint('No se pudo guardar el modo de tema: $e');
    }
  }

  Future<void> establecerAcento(AcentoTema acento) async {
    if (_acento == acento) return;
    _acento = acento;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kTemaAcentoKey, acento.name);
    } catch (e) {
      debugPrint('No se pudo guardar el acento: $e');
    }
  }

  Future<void> establecerPortadasGenerativas(bool activo) async {
    if (_portadasGenerativas == activo) return;
    _portadasGenerativas = activo;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kPortadasGenerativasKey, activo);
    } catch (e) {
      debugPrint('No se pudo guardar el ajuste de portadas: $e');
    }
  }

  Future<void> establecerEstiloPortada(EstiloPortada estilo) async {
    if (_estiloPortada == estilo) return;
    _estiloPortada = estilo;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPortadasEstiloKey, estilo.name);
    } catch (e) {
      debugPrint('No se pudo guardar el estilo de portada: $e');
    }
  }

  Future<void> establecerVisualizador(bool activo) async {
    if (_visualizadorActivo == activo) return;
    _visualizadorActivo = activo;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kVisualizadorKey, activo);
    } catch (e) {
      debugPrint('No se pudo guardar el ajuste del visualizador: $e');
    }
  }

  Future<void> establecerDescargarCaratulas(bool activo) async {
    if (_descargarCaratulas == activo) return;
    _descargarCaratulas = activo;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDescargarCaratulasKey, activo);
    } catch (e) {
      debugPrint('No se pudo guardar el ajuste de descarga de carátulas: $e');
    }
  }
}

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
                        _a(Colors.white, Cristal.luzOscuroInicio),
                        _a(Colors.white, Cristal.luzOscuroFin),
                      ]
                    : [
                        _a(Colors.white, Cristal.luzClaroInicio),
                        _a(Colors.white, Cristal.luzClaroFin),
                      ],
              )
            : null,
        border: Border.all(
          color: _a(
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
class _SuperficieHoja extends StatelessWidget {
  const _SuperficieHoja({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);
    final radio = BorderRadius.circular(Radios.xxl);

    if (ios) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radio,
          boxShadow: [
            BoxShadow(
              color: _a(scheme.shadow, oscuro ? 0.45 : 0.14),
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
          color: _a(scheme.outlineVariant, oscuro ? 0.45 : 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: _a(scheme.shadow, oscuro ? 0.45 : 0.16),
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
class _AsaHoja extends StatelessWidget {
  const _AsaHoja();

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
          color: _a(Theme.of(context).colorScheme.onSurfaceVariant, 0.35),
          borderRadius: BorderRadius.circular(Radios.pastilla),
        ),
      ),
    );
  }
}

/// Fondo con degradado y manchas de color (le da algo que "desenfocar" al glass).
class _Fondo extends StatelessWidget {
  const _Fondo();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final oscuro = Theme.of(context).brightness == Brightness.dark;
    final ios = _ios(context);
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
          colors: [_a(color, intensidad), _a(color, 0)],
        ),
      ),
    );
  }
}

/// Barras animadas que marcan la pista activa en la cola.
class _Ecualizador extends StatefulWidget {
  const _Ecualizador({required this.color});

  final Color color;

  @override
  State<_Ecualizador> createState() => _EcualizadorState();
}

class _EcualizadorState extends State<_Ecualizador>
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
class _EsqueletoCola extends StatelessWidget {
  const _EsqueletoCola();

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
        color: _a(colorBase, 0.28),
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
class _BurbujaIcono extends StatelessWidget {
  const _BurbujaIcono({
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
            color: _a(scheme.shadow, 0.18),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icono, size: 22, color: iconColor),
    );
  }
}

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

int _semillaPortada(_Pista pista) {
  final clave = [
    pista.artista?.trim() ?? '',
    pista.album?.trim() ?? '',
  ].where((s) => s.isNotEmpty).join('|');
  return _semillaTexto(clave.isEmpty ? pista.titulo : clave);
}

String _inicialPortada(_Pista pista) {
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
class _PortadaGenerativa extends StatelessWidget {
  const _PortadaGenerativa({
    required this.pista,
    required this.tam,
    required this.estilo,
    this.radio,
    this.fase = 0,
  });

  final _Pista pista;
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
                    color: _a(Colors.black, 0.18),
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
            colors: [_a(color, alfa), _a(color, 0)],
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
    canvas.drawPath(onda, Paint()..color = _a(colores[1], 0.34));

    final brillo = Path()
      ..moveTo(-r * 0.1, r * 0.10)
      ..lineTo(r * 0.45, -r * 0.1)
      ..lineTo(r * 0.18, r * 0.62)
      ..lineTo(-r * 0.2, r * 0.5)
      ..close();
    canvas.drawPath(brillo, Paint()..color = _a(Colors.white, 0.10));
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
      Paint()..color = _a(colores[2], 0.40),
    );
    canvas.drawCircle(
      Offset(r * 0.92, r * 0.88),
      r * 0.34,
      Paint()..color = _a(Colors.white, 0.10),
    );

    final centro = Offset(r * 0.5, r * 0.5);
    final radioDisco = r * 0.41;
    canvas.drawCircle(
      centro.translate(0, r * 0.025),
      radioDisco,
      Paint()..color = _a(Colors.black, 0.26),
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
      surcos.color = _a(Colors.white, i.isEven ? 0.10 : 0.05);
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
        ..color = _a(Colors.white, 0.18),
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
        ..color = _a(Colors.white, 0.10),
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
      Paint()..color = _a(Colors.white, 0.85),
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
      Paint()..color = _a(colores[2], 0.38),
    );
    canvas.drawCircle(
      Offset(r * (0.05 + ((semilla & 7) / 7) * 0.15), r * 0.95) - orbita,
      r * (0.48 + 0.025 * cos(fase)),
      Paint()..color = _a(Colors.white, 0.10),
    );
    canvas.drawCircle(
      Offset(r * 0.5, r * 0.5),
      r * (0.36 + 0.015 * sin(fase * 0.9 + 1.2)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.025
        ..color = _a(Colors.white, 0.15),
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

// ======================= Visualizador de audio =======================

/// Barras que reaccionan al espectro real en Android (previa autorización) o
/// a una animación suave cuando no hay captura disponible (iOS / sin permiso).
class _VisualizadorAudio extends StatefulWidget {
  const _VisualizadorAudio({
    required this.player,
    required this.ios,
    required this.onFallo,
    this.alto = 34,
  });

  final AudioPlayer player;
  final bool ios;
  final ValueChanged<String> onFallo;
  final double alto;

  @override
  State<_VisualizadorAudio> createState() => _VisualizadorAudioState();
}

class _VisualizadorAudioState extends State<_VisualizadorAudio>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _canal = MethodChannel('musica_app/visualizador');
  static const _eventos = EventChannel('musica_app/visualizador_datos');
  static const _nBandas = 24;

  late final AnimationController _control;
  StreamSubscription<dynamic>? _subDatos;
  StreamSubscription<PlayerState>? _subEstado;
  StreamSubscription<int?>? _subSesion;

  final List<double> _objetivo = List<double>.filled(_nBandas, 0.08);
  final List<double> _actual = List<double>.filled(_nBandas, 0.08);

  bool _reproduciendo = false;
  bool _appActiva = true;
  bool _nativoActivo = false;
  bool _falloNotificado = false;
  int? _sesion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _control = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..addListener(_avanzar);

    final estadoInicial = widget.player.playerState;
    _reproduciendo =
        estadoInicial.playing &&
        estadoInicial.processingState != ProcessingState.idle &&
        estadoInicial.processingState != ProcessingState.completed;
    if (_reproduciendo) _control.repeat();

    _subEstado = widget.player.playerStateStream.listen((estado) {
      if (!mounted) return;
      final reproduc =
          estado.playing &&
          estado.processingState != ProcessingState.idle &&
          estado.processingState != ProcessingState.completed;
      if (reproduc == _reproduciendo) return;
      _reproduciendo = reproduc;
      if (_reproduciendo) {
        if (_appActiva) _control.repeat();
      } else {
        _control.stop();
        _bajarBandas();
      }
      _sincronizarNativo();
    });

    if (!widget.ios) {
      final sesionInicial = widget.player.androidAudioSessionId;
      _sesion = (sesionInicial != null && sesionInicial > 0)
          ? sesionInicial
          : null;
      _subSesion = widget.player.androidAudioSessionIdStream.listen((sesion) {
        if (!mounted) return;
        final valida = (sesion != null && sesion > 0) ? sesion : null;
        if (valida == _sesion) return;
        _sesion = valida;
        _sincronizarNativo(reiniciar: true);
      });
      _subDatos = _eventos.receiveBroadcastStream().listen(
        _recibirBandas,
        onError: (_) {
          _nativoActivo = false;
          _notificarFallo('datos');
        },
      );
      _sincronizarNativo();
    }
  }

  void _notificarFallo(String codigo) {
    if (_falloNotificado || !mounted) return;
    _falloNotificado = true;
    widget.onFallo(codigo);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final activa = state == AppLifecycleState.resumed;
    if (activa == _appActiva) return;
    _appActiva = activa;
    if (!activa) _control.stop();
    if (activa && _reproduciendo) _control.repeat();
    _sincronizarNativo();
  }

  void _bajarBandas() {
    for (var i = 0; i < _nBandas; i++) {
      _objetivo[i] = 0.08;
      _actual[i] = 0.08;
    }
    if (mounted) setState(() {});
  }

  Future<void> _sincronizarNativo({bool reiniciar = false}) async {
    if (widget.ios) return;
    final sesion = _sesion;
    final debe =
        _appActiva && _reproduciendo && sesion != null && sesion > 0;
    if (!debe) {
      await _detenerNativo();
      return;
    }
    if (_nativoActivo && !reiniciar) return;
    if (_nativoActivo) await _detenerNativo();
    try {
      await _canal.invokeMethod<void>('iniciar', {'sesion': sesion});
      if (!mounted) {
        await _canal.invokeMethod<void>('detener');
        return;
      }
      _nativoActivo = true;
    } on PlatformException catch (e) {
      _nativoActivo = false;
      debugPrint('Visualizador nativo: ${e.code} ${e.message}');
      _notificarFallo(e.code);
    } on MissingPluginException {
      _nativoActivo = false;
      _notificarFallo('no_soportado');
    }
  }

  Future<void> _detenerNativo() async {
    if (!_nativoActivo) return;
    _nativoActivo = false;
    for (var i = 0; i < _nBandas; i++) {
      _objetivo[i] = 0.08;
    }
    try {
      await _canal.invokeMethod<void>('detener');
    } catch (_) {}
  }

  void _recibirBandas(dynamic evento) {
    if (!mounted || evento is! List || evento.isEmpty) return;
    final valores = <double>[];
    for (final v in evento) {
      if (v is num) {
        valores.add(v.toDouble().clamp(0.0, 1.0));
      }
    }
    if (valores.isEmpty) return;
    for (var i = 0; i < _nBandas; i++) {
      _objetivo[i] = i < valores.length ? valores[i] : 0.08;
    }
  }

  void _avanzar() {
    if (!mounted || !_reproduciendo) return;
    final fase = _control.value * 2 * pi;
    final nativo = _nativoActivo;
    for (var i = 0; i < _nBandas; i++) {
      final objetivo = nativo
          ? _objetivo[i]
          : (0.16 +
                0.62 *
                    ((sin(fase * 2 - i * 0.55) + 1) / 2) *
                    (1 - (i / _nBandas) * 0.45));
      _actual[i] += (objetivo - _actual[i]) * 0.30;
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subDatos?.cancel();
    _subEstado?.cancel();
    _subSesion?.cancel();
    _control.dispose();
    unawaited(_detenerNativo());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.alto,
          width: double.infinity,
          child: CustomPaint(
            painter: _PintorVisualizador(
              bandas: List<double>.of(_actual),
              colorA: scheme.primary,
              colorB: scheme.tertiary,
            ),
          ),
        ),
      ),
    );
  }
}

class _PintorVisualizador extends CustomPainter {
  const _PintorVisualizador({
    required this.bandas,
    required this.colorA,
    required this.colorB,
  });

  final List<double> bandas;
  final Color colorA;
  final Color colorB;

  @override
  void paint(Canvas canvas, Size size) {
    final n = bandas.length;
    if (n == 0) return;
    final separacion = size.width * 0.012;
    final ancho = (size.width - separacion * (n - 1)) / n;
    final pintura = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < n; i++) {
      final valor = bandas[i].clamp(0.0, 1.0);
      final alto = 3 + valor * (size.height - 3);
      final t = n == 1 ? 0.0 : i / (n - 1);
      pintura.color = Color.lerp(colorA, colorB, t)!;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          i * (ancho + separacion),
          size.height - alto,
          ancho,
          alto,
        ),
        Radius.circular(ancho * 0.6),
      );
      canvas.drawRRect(rect, pintura);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorVisualizador oldDelegate) =>
      !listEquals(oldDelegate.bandas, bandas) ||
      oldDelegate.colorA != colorA ||
      oldDelegate.colorB != colorB;
}

// ======================= Pantalla completa "Ahora suena" =======================

class _PantallaAhoraSuena extends StatefulWidget {
  const _PantallaAhoraSuena({
    required this.player,
    required this.ajustes,
    required this.pistas,
  });

  final AudioPlayer player;
  final ControladorAjustes ajustes;
  final List<_Pista> pistas;

  @override
  State<_PantallaAhoraSuena> createState() => _PantallaAhoraSuenaState();
}

class _PantallaAhoraSuenaState extends State<_PantallaAhoraSuena>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animacion;
  StreamSubscription<PlayerState>? _subEstado;
  bool _reproduciendo = false;
  late bool _visualizadorActivo;

  @override
  void initState() {
    super.initState();
    _visualizadorActivo = widget.ajustes.visualizadorActivo;
    _animacion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    final estado = widget.player.playerState;
    _reproduciendo = _estaSonando(estado);
    if (_reproduciendo) _animacion.repeat();
    _subEstado = widget.player.playerStateStream.listen((estado) {
      if (!mounted) return;
      final sonando = _estaSonando(estado);
      if (sonando == _reproduciendo) return;
      _reproduciendo = sonando;
      if (sonando) {
        _animacion.repeat();
      } else {
        _animacion.stop();
      }
    });
  }

  bool _estaSonando(PlayerState estado) =>
      estado.playing &&
      estado.processingState != ProcessingState.idle &&
      estado.processingState != ProcessingState.completed;

  @override
  void dispose() {
    _subEstado?.cancel();
    _animacion.dispose();
    super.dispose();
  }

  void _alFallarVisualizador(String codigo) {
    if (!mounted) return;
    setState(() => _visualizadorActivo = false);
    unawaited(widget.ajustes.establecerVisualizador(false));
    final mensaje = codigo == 'permiso'
        ? 'Se requiere permiso de micrófono para el visualizador; quedó desactivado.'
        : 'Este dispositivo no pudo iniciar el visualizador de audio; quedó desactivado.';
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(mensaje)));
  }

  _Pista? _buscarPista(String? ruta) {
    if (ruta == null) return null;
    for (final p in widget.pistas) {
      if (p.ruta == ruta) return p;
    }
    return null;
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
  }

  Widget _portada(_Pista? pista, String? portada, double tam, double fase) {
    final radio = BorderRadius.circular(38);
    final ruta = portada ?? pista?.portada;
    if (ruta != null && File(ruta).existsSync()) {
      return ClipRRect(
        borderRadius: radio,
        child: Image.file(
          File(ruta),
          width: tam,
          height: tam,
          fit: BoxFit.cover,
          cacheWidth: (tam * 2).round(),
          errorBuilder: (c, e, s) => _portadaRespaldo(pista, tam, fase),
        ),
      );
    }
    return _portadaRespaldo(pista, tam, fase);
  }

  Widget _portadaRespaldo(_Pista? pista, double tam, double fase) {
    if (pista != null && widget.ajustes.portadasGenerativas) {
      return _PortadaGenerativa(
        pista: pista,
        tam: tam,
        estilo: widget.ajustes.estiloPortada,
        radio: BorderRadius.circular(38),
        fase: fase,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(38),
      child: Container(
        width: tam,
        height: tam,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primary, scheme.tertiary],
          ),
        ),
        child: Icon(
          _icono(context, Icons.music_note_rounded, CupertinoIcons.music_note),
          color: Colors.white,
          size: tam * 0.42,
        ),
      ),
    );
  }

  Widget _barraProgreso() {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    return StreamBuilder<Duration?>(
      stream: widget.player.durationStream,
      builder: (context, durSnap) {
        final total = durSnap.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: widget.player.positionStream,
          builder: (context, posSnap) {
            var pos = posSnap.data ?? Duration.zero;
            if (pos > total) pos = total;
            final estilo = texto.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            return Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 5,
                    activeTrackColor: scheme.primary,
                    inactiveTrackColor: _a(scheme.onSurface, 0.12),
                    thumbColor: scheme.primary,
                    overlayColor: _a(scheme.primary, 0.14),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                      elevation: 0,
                      pressedElevation: 2,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 20,
                    ),
                    trackShape: const RoundedRectSliderTrackShape(),
                  ),
                  child: Slider(
                    value: pos.inMilliseconds.toDouble(),
                    max: total.inMilliseconds.toDouble().clamp(
                      1,
                      double.infinity,
                    ),
                    onChanged: (v) => widget.player.seek(
                      Duration(milliseconds: v.round()),
                    ),
                    semanticFormatterCallback: (v) =>
                        _fmt(Duration(milliseconds: v.round())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Espacios.xs),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmt(pos),
                        style: estilo?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(_fmt(total), style: estilo),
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

  Widget _botonSecundario({
    required bool activo,
    required IconData icono,
    required String tip,
    required VoidCallback onPressed,
  }) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    return IconButton(
      tooltip: tip,
      iconSize: 26,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        foregroundColor: activo ? scheme.primary : scheme.onSurfaceVariant,
        backgroundColor: activo
            ? _a(scheme.primary, oscuro ? 0.22 : 0.12)
            : Colors.transparent,
      ),
      icon: Icon(icono),
      onPressed: onPressed,
    );
  }

  Widget _botonPlay({required Widget hijo, required VoidCallback? onPressed}) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);
    const tam = 78.0;
    if (ios) {
      return DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: _a(scheme.primary, oscuro ? 0.45 : 0.30),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: GlassBox(
          radius: tam / 2,
          blur: Cristal.blurControl,
          tinte: _a(scheme.primary, 0.92),
          child: SizedBox(
            width: tam,
            height: tam,
            child: IconButton(
              iconSize: 38,
              color: scheme.onPrimary,
              icon: hijo,
              onPressed: onPressed,
            ),
          ),
        ),
      );
    }
    return IconButton.filled(
      style: IconButton.styleFrom(
        fixedSize: const Size(tam, tam),
        shape: const CircleBorder(),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        disabledBackgroundColor: scheme.primary,
        disabledForegroundColor: scheme.onPrimary,
        elevation: 5,
        shadowColor: _a(scheme.primary, 0.55),
        iconSize: 40,
      ),
      icon: hijo,
      onPressed: onPressed,
    );
  }

  Widget _controles() {
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        StreamBuilder<bool>(
          stream: widget.player.shuffleModeEnabledStream,
          builder: (context, snap) {
            final activo = snap.data ?? false;
            return _botonSecundario(
              activo: activo,
              tip: 'Aleatorio',
              icono: _icono(context, Icons.shuffle_rounded, CupertinoIcons.shuffle),
              onPressed: () async {
                if (!activo) await widget.player.shuffle();
                await widget.player.setShuffleModeEnabled(!activo);
              },
            );
          },
        ),
        IconButton(
          tooltip: 'Anterior',
          iconSize: 38,
          style: IconButton.styleFrom(
            fixedSize: const Size(58, 58),
            foregroundColor: scheme.onSurface,
          ),
          icon: Icon(
            _icono(context, Icons.skip_previous_rounded, CupertinoIcons.backward_fill),
          ),
          onPressed: widget.player.seekToPrevious,
        ),
        StreamBuilder<PlayerState>(
          stream: widget.player.playerStateStream,
          builder: (context, snap) {
            final estado = snap.data;
            final procesando = estado?.processingState;
            final cargando =
                procesando == ProcessingState.loading ||
                procesando == ProcessingState.buffering;
            if (cargando) {
              return _botonPlay(
                onPressed: null,
                hijo: SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.8,
                    color: scheme.onPrimary,
                    backgroundColor: _a(scheme.onPrimary, 0.25),
                  ),
                ),
              );
            }
            final sonando = estado?.playing ?? false;
            final icono = ios
                ? (sonando ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill)
                : (sonando ? Icons.pause_rounded : Icons.play_arrow_rounded);
            return _botonPlay(
              onPressed: sonando ? widget.player.pause : widget.player.play,
              hijo: AnimatedSwitcher(
                duration: Movimiento.rapida,
                switchInCurve: Movimiento.curva,
                transitionBuilder: (hijo, animacion) => FadeTransition(
                  opacity: animacion,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.85, end: 1).animate(animacion),
                    child: hijo,
                  ),
                ),
                child: Icon(icono, key: ValueKey(sonando)),
              ),
            );
          },
        ),
        IconButton(
          tooltip: 'Siguiente',
          iconSize: 38,
          style: IconButton.styleFrom(
            fixedSize: const Size(58, 58),
            foregroundColor: scheme.onSurface,
          ),
          icon: Icon(
            _icono(context, Icons.skip_next_rounded, CupertinoIcons.forward_fill),
          ),
          onPressed: widget.player.seekToNext,
        ),
        StreamBuilder<LoopMode>(
          stream: widget.player.loopModeStream,
          builder: (context, snap) {
            final modo = snap.data ?? LoopMode.off;
            const orden = [LoopMode.off, LoopMode.all, LoopMode.one];
            final activo = modo != LoopMode.off;
            final icono = modo == LoopMode.one
                ? _icono(context, Icons.repeat_one_rounded, CupertinoIcons.repeat_1)
                : _icono(context, Icons.repeat_rounded, CupertinoIcons.repeat);
            return _botonSecundario(
              activo: activo,
              tip: 'Repetir',
              icono: icono,
              onPressed: () => widget.player.setLoopMode(
                orden[(orden.indexOf(modo) + 1) % orden.length],
              ),
            );
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final ios = _ios(context);
    final ancho = MediaQuery.sizeOf(context).width;
    final tamPortada = (ancho - 76).clamp(180.0, 350.0).toDouble();

    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: _Fondo()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Espacios.xs,
                    vertical: Espacios.xxs,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Cerrar',
                        iconSize: 28,
                        icon: Icon(
                          _icono(
                            context,
                            Icons.keyboard_arrow_down_rounded,
                            CupertinoIcons.chevron_down,
                          ),
                        ),
                        onPressed: () => Navigator.of(context).maybePop(),
                      ),
                      Expanded(
                        child: Text(
                          'Reproduciendo',
                          textAlign: TextAlign.center,
                          style: texto.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Expanded(
                  child: StreamBuilder<SequenceState?>(
                    stream: widget.player.sequenceStateStream,
                    builder: (context, seqSnap) {
                      final estado = seqSnap.data;
                      final tag = estado?.currentSource?.tag;
                      final item = tag is MediaItem ? tag : null;
                      final pista = _buscarPista(item?.id);
                      final portada = item?.extras?['portada'] as String?;
                      final subtitulo = [
                        item?.artist,
                        item?.album,
                      ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                          Espacios.xl,
                          Espacios.sm,
                          Espacios.xl,
                          Espacios.lg,
                        ),
                        child: Column(
                          children: [
                            const SizedBox(height: Espacios.xs),
                            AnimatedBuilder(
                              animation: _animacion,
                              builder: (context, _) {
                                final fase =
                                    MediaQuery.disableAnimationsOf(context)
                                    ? 0.0
                                    : _animacion.value * 2 * pi;
                                final escala = 1 + 0.014 * sin(fase);
                                return DecoratedBox(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(38),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _a(
                                          scheme.primary,
                                          0.24 + 0.08 * sin(fase),
                                        ),
                                        blurRadius: 44,
                                        spreadRadius: 2,
                                        offset: const Offset(0, 18),
                                      ),
                                    ],
                                  ),
                                  child: Transform.scale(
                                    scale: escala,
                                    child: _portada(
                                      pista,
                                      portada,
                                      tamPortada,
                                      fase,
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: Espacios.xl),
                            Text(
                              item?.title ?? 'Nada en reproducción',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: texto.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            if (subtitulo.isNotEmpty) ...[
                              const SizedBox(height: Espacios.xs),
                              Text(
                                subtitulo,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: texto.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            if (_visualizadorActivo) ...[
                              const SizedBox(height: Espacios.lg),
                              _VisualizadorAudio(
                                player: widget.player,
                                ios: ios,
                                alto: 84,
                                onFallo: _alFallarVisualizador,
                              ),
                            ],
                            const SizedBox(height: Espacios.md),
                            _barraProgreso(),
                            const SizedBox(height: Espacios.xs),
                            _controles(),
                          ],
                        ),
                      );
                    },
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

// ======================= Modelo de pista y metadatos =======================

/// Pista con sus etiquetas (ID3 / MP4 / Vorbis) ya leídas.
class _Pista {
  const _Pista({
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

  _Pista copyWith({String? portada}) => _Pista(
    ruta: ruta,
    titulo: titulo,
    artista: artista,
    album: album,
    duracion: duracion,
    portada: portada ?? this.portada,
    tam: tam,
    mod: mod,
  );

  factory _Pista.fromMap(Map<String, Object?> m) {
    String? limpio(Object? v) {
      final s = (v as String?)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    final ruta = m['ruta'] as String;
    final dur = m['dur'] as int?;
    return _Pista(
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

/// Guarda la carátula en disco (deduplicada por contenido) y devuelve su ruta.
String? _guardarPortada(Uint8List bytes, String mime, String dirPortadas) {
  if (bytes.isEmpty) return null;
  try {
    var h = 0x811C9DC5; // FNV-1a de 32 bits
    for (final b in bytes) {
      h ^= b;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    final ext = mime.toLowerCase().contains('png') ? 'png' : 'jpg';
    final archivo = File(
      p.join(dirPortadas, 'c_${h.toRadixString(16)}_${bytes.length}.$ext'),
    );
    if (!archivo.existsSync()) {
      archivo.writeAsBytesSync(bytes, flush: true);
    }
    return archivo.path;
  } catch (_) {
    return null;
  }
}

class _LimiteApiAlcanzado implements Exception {
  const _LimiteApiAlcanzado();
}

String _normalizarTexto(String entrada) {
  const conAcento = 'áàäâãéèëêíìïîóòöôõúùüûñç';
  const sinAcento = 'aaaaaeeeeiiiiooooouuuunc';
  final minusculas = entrada.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in minusculas.runes) {
    final caracter = String.fromCharCode(rune);
    final indice = conAcento.indexOf(caracter);
    if (indice >= 0) {
      buffer.write(sinAcento[indice]);
    } else if (RegExp(r'[a-z0-9]').hasMatch(caracter)) {
      buffer.write(caracter);
    } else {
      buffer.write(' ');
    }
  }
  return buffer
      .toString()
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .join(' ');
}

bool _parecido(String consulta, String valor) {
  final a = _normalizarTexto(consulta);
  final b = _normalizarTexto(valor);
  if (a.isEmpty || b.isEmpty) return false;
  if (a == b || a.contains(b) || b.contains(a)) return true;
  final ta = a.split(' ').where((t) => t.length > 2).toSet();
  final tb = b.split(' ').where((t) => t.length > 2).toSet();
  if (ta.isEmpty || tb.isEmpty) return false;
  final comunes = ta.intersection(tb).length;
  final menor = ta.length < tb.length ? ta.length : tb.length;
  return comunes / menor >= 0.6;
}

String _limpiarTermino(String valor) {
  final sinControl = valor.replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ').trim();
  if (sinControl.length <= 200) return sinControl;
  return sinControl.substring(0, 200).trim();
}

({int ancho, int alto})? _medidasImagen(Uint8List bytes) {
  // PNG: firma + IHDR (ancho y alto big-endian en bytes 16..23).
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[12] == 0x49 &&
      bytes[13] == 0x48 &&
      bytes[14] == 0x44 &&
      bytes[15] == 0x52) {
    final ancho =
        (bytes[16] << 24) | (bytes[17] << 16) | (bytes[18] << 8) | bytes[19];
    final alto =
        (bytes[20] << 24) | (bytes[21] << 16) | (bytes[22] << 8) | bytes[23];
    return (ancho: ancho, alto: alto);
  }
  // JPEG: recorrer segmentos hasta un marcador SOF.
  if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    var i = 2;
    while (i + 9 < bytes.length) {
      if (bytes[i] != 0xFF) {
        i++;
        continue;
      }
      final marcador = bytes[i + 1];
      if (marcador == 0xD8 ||
          marcador == 0x01 ||
          (marcador >= 0xD0 && marcador <= 0xD7)) {
        i += 2;
        continue;
      }
      if (marcador == 0xD9 || marcador == 0xDA) break;
      final largoSegmento = (bytes[i + 2] << 8) | bytes[i + 3];
      if (largoSegmento < 2) break;
      final esSof =
          (marcador >= 0xC0 && marcador <= 0xC3) ||
          (marcador >= 0xC5 && marcador <= 0xC7) ||
          (marcador >= 0xC9 && marcador <= 0xCB) ||
          (marcador >= 0xCD && marcador <= 0xCF);
      if (esSof) {
        if (i + 8 >= bytes.length) break;
        final alto = (bytes[i + 5] << 8) | bytes[i + 6];
        final ancho = (bytes[i + 7] << 8) | bytes[i + 8];
        return (ancho: ancho, alto: alto);
      }
      i += 2 + largoSegmento;
    }
  }
  return null;
}

Future<String?> _guardarPortadaDescargada(
  Uint8List bytes,
  String extension,
  String dirPortadas,
) async {
  if (bytes.isEmpty) return null;
  var h1 = 0x811C9DC5;
  var h2 = 0x9E3779B9;
  for (final b in bytes) {
    h1 = ((h1 ^ b) * 0x01000193) & 0xFFFFFFFF;
    h2 = ((h2 ^ b) * 0x85EBCA6B) & 0xFFFFFFFF;
  }
  final nombre =
      'd_${h1.toRadixString(16)}${h2.toRadixString(16)}_${bytes.length}.$extension';
  try {
    final dir = Directory(dirPortadas);
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final destino = File(p.join(dirPortadas, nombre));
    if (destino.existsSync() && destino.lengthSync() == bytes.length) {
      return destino.path;
    }
    final temporal = File(
      p.join(
        dirPortadas,
        '$nombre.tmp_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await temporal.writeAsBytes(bytes, flush: true);
    await temporal.rename(destino.path);
    return destino.path;
  } catch (_) {
    return null;
  }
}

/// Se ejecuta en un Isolate (vía compute) para no congelar la interfaz.
List<Map<String, Object?>> _leerLoteMetadatos(Map<String, Object?> args) {
  final rutas = (args['rutas'] as List).cast<String>();
  final dirPortadas = args['portadas'] as String;
  final salida = <Map<String, Object?>>[];

  for (final ruta in rutas) {
    final archivo = File(ruta);
    String? titulo;
    String? artista;
    String? album;
    String? portada;
    int? durMs;
    var tam = 0;
    var mod = 0;

    try {
      final st = archivo.statSync();
      tam = st.size;
      mod = st.modified.millisecondsSinceEpoch;
    } catch (_) {}

    try {
      final md = readMetadata(archivo, getImage: true);
      titulo = md.title;
      artista = md.artist;
      album = md.album;
      durMs = md.duration?.inMilliseconds;
      if (md.pictures.isNotEmpty) {
        final pic = md.pictures.first;
        portada = _guardarPortada(pic.bytes, pic.mimetype, dirPortadas);
      }
    } catch (_) {
      // Formato sin etiquetas o no soportado: se usan los nombres de archivo.
    }

    salida.add({
      'ruta': ruta,
      'titulo': titulo,
      'artista': artista,
      'album': album,
      'dur': durMs,
      'portada': portada,
      'tam': tam,
      'mod': mod,
    });
  }
  return salida;
}

// ======================= App =======================

class MusicaApp extends StatelessWidget {
  const MusicaApp({super.key, required this.ajustes});

  final ControladorAjustes ajustes;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ajustes,
      builder: (context, _) => MaterialApp(
        title: 'Play.py',
        debugShowCheckedModeBanner: false,
        themeMode: ajustes.modo,
        theme: _tema(Brightness.light, ajustes.acento),
        darkTheme: _tema(Brightness.dark, ajustes.acento),
        themeAnimationDuration: Movimiento.media,
        themeAnimationCurve: Movimiento.curva,
        home: PlayerPage(ajustes: ajustes),
      ),
    );
  }
}

const _extensiones = {'.mp3', '.m4a', '.aac', '.flac', '.wav', '.ogg', '.opus'};

// Canal nativo de Android para elegir carpeta con SAF y resolver su ruta local.
const _kDirChannel = MethodChannel('musica_app/dir');

// Persistencia
const _kRutasKey = 'cola_rutas_audio';
const _kTituloKey = 'titulo_biblioteca_audio';
const _kIndiceKey = 'rep_indice';
const _kPosKey = 'rep_posicion_ms';
const _kShuffleKey = 'rep_aleatorio';
const _kLoopKey = 'rep_repetir';
const _kTemaModoKey = 'tema_modo';
const _kTemaAcentoKey = 'tema_acento';
const _kPortadasGenerativasKey = 'portadas_generativas';
const _kPortadasEstiloKey = 'portadas_estilo';
const _kVisualizadorKey = 'visualizador_activo';
const _kDescargarCaratulasKey = 'descargar_caratulas';
const _kCacheMetaArchivo = 'metadatos_cache_v1.json';

const _kPortadaAsset = 'assets/cover_default.png';
const _kPortadaCacheNombre = 'cover_default_v1.png';

// Lado máximo (px) con el que audio_service decodifica la carátula para la
// notificación y la sesión de medios. Sin límite, un APIC de 6000×6000 se
// decodifica completo (~140 MB por bitmap); con 512 usa inSampleSize potencia
// de dos (~750×750), suficiente para notificación y pantalla de bloqueo.
const _kPortadaAudioPx = 512;

// Espacio que ocupa el panel flotante al final de la lista.
const _kAlturaPanel = 280.0;

// Altura extra que ocupa el visualizador dentro del panel cuando está activo.
const _kAlturaVisualizador = 42.0;

enum _ModoAgregar { reemplazar, alFinal, siguiente }

class _OpcionHoja {
  const _OpcionHoja(
    this.material,
    this.cupertino,
    this.texto,
    this.alElegir, {
    this.destructiva = false,
  });

  final IconData material;
  final IconData cupertino;
  final String texto;
  final VoidCallback alElegir;
  final bool destructiva;
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.ajustes});

  final ControladorAjustes ajustes;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> with WidgetsBindingObserver {
  final AudioPlayer _player = AudioPlayer();

  /// Siempre refleja el orden real de la secuencia del reproductor.
  final List<_Pista> _pistas = [];
  final Map<String, _Pista> _cacheMeta = {};
  final Map<String, Duration> _duraciones = {};
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _timerEstado;

  String _tituloApp = 'Play.py';
  bool _cargando = false;
  bool _restaurando = true;
  bool _cacheCargada = false;
  String? _cargaTexto;
  double? _progreso;
  Uri? _portadaUri;
  final Set<String> _caratulasIntentadas = <String>{};
  bool _descargandoCaratulas = false;
  bool _guardandoCacheMeta = false;
  bool _guardadoCachePendiente = false;
  int _generacionDescarga = 0;
  bool _descargaPendiente = false;
  bool _pantallaCompleta = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _subs.add(_player.durationStream.listen(_registrarDuracionActual));

    // Guardar estado de reproducción cuando cambia lo importante.
    _subs.add(_player.currentIndexStream.listen((_) => _guardarEstadoReproduccion()));
    _subs.add(_player.shuffleModeEnabledStream.listen((_) => _guardarEstadoReproduccion()));
    _subs.add(_player.loopModeStream.listen((_) => _guardarEstadoReproduccion()));
    _subs.add(_player.playingStream.listen((_) => _guardarEstadoReproduccion()));

    // Y la posición cada 5 s mientras suena.
    _timerEstado = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_player.playing) _guardarEstadoReproduccion();
    });

    _configurarSesionAudio();
    _restaurarCola();
  }

  @override
  void dispose() {
    _generacionDescarga++;
    _descargaPendiente = false;
    WidgetsBinding.instance.removeObserver(this);
    _guardarEstadoReproduccion();
    _timerEstado?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _guardarEstadoReproduccion();
    }
  }

  // ======================= Sesión de audio (interrupciones) =======================

  Future<void> _configurarSesionAudio() async {
    final session = await AudioSession.instance;

    // just_audio ya gestiona por defecto:
    //  - llamada / otra app que pide el foco: pausa y reanuda al terminar.
    //  - notificación breve: baja el volumen (ducking) y lo restaura.
    // Aquí reforzamos dos casos para que sea explícito y se guarde el estado.
    _subs.add(
      session.interruptionEventStream.listen((evento) {
        if (evento.begin) _guardarEstadoReproduccion();
      }),
    );

    // Audífonos desconectados / Bluetooth que se va: pausar.
    _subs.add(
      session.becomingNoisyEventStream.listen((_) {
        _player.pause();
      }),
    );
  }

  // ======================= Persistencia de estado =======================

  Future<void> _guardarEstadoReproduccion() async {
    if (_restaurando || _pistas.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_kIndiceKey, _player.currentIndex ?? 0);
      await prefs.setInt(_kPosKey, _player.position.inMilliseconds);
      await prefs.setBool(_kShuffleKey, _player.shuffleModeEnabled);
      await prefs.setInt(_kLoopKey, _player.loopMode.index);
    } catch (e) {
      debugPrint('No se pudo guardar el estado: $e');
    }
  }

  Future<void> _guardarPersistencia() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kRutasKey, _pistas.map((e) => e.ruta).toList());
    await prefs.setString(_kTituloKey, _tituloApp);
  }

  // ======================= Metadatos (ID3) con caché =======================

  Future<String> _dirPortadas() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'portadas'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir.path;
  }

  Future<void> _asegurarCacheMeta() async {
    if (_cacheCargada) return;
    _cacheCargada = true;
    try {
      final base = await getApplicationSupportDirectory();
      final f = File(p.join(base.path, _kCacheMetaArchivo));
      if (!f.existsSync()) return;
      final decoded = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      for (final e in decoded.entries) {
        _cacheMeta[e.key] = _Pista.fromMap(
          Map<String, Object?>.from(e.value as Map),
        );
      }
    } catch (e) {
      debugPrint('Caché de metadatos ilegible, se regenerará: $e');
      _cacheMeta.clear();
    }
  }

  Future<void> _guardarCacheMeta() async {
    _guardadoCachePendiente = true;
    if (_guardandoCacheMeta) return;
    _guardandoCacheMeta = true;
    try {
      while (_guardadoCachePendiente) {
        _guardadoCachePendiente = false;
        try {
          final base = await getApplicationSupportDirectory();
          final f = File(p.join(base.path, _kCacheMetaArchivo));
          final temporal = File('${f.path}.tmp');
          final mapa = {for (final e in _cacheMeta.entries) e.key: e.value.toMap()};
          await temporal.writeAsString(jsonEncode(mapa), flush: true);
          await temporal.rename(f.path);
        } catch (e) {
          debugPrint('No se pudo guardar la caché de metadatos');
        }
      }
    } finally {
      _guardandoCacheMeta = false;
    }
  }

  // ---------- Descarga opcional de carátulas (Deezer, opt-in) ----------

  Future<void> _descargarCaratulasFaltantes() async {
    if (!mounted) return;
    if (!widget.ajustes.descargarCaratulas || _pistas.isEmpty) return;
    if (_descargandoCaratulas) {
      _descargaPendiente = true;
      return;
    }

    final generacion = ++_generacionDescarga;
    final dirPortadas = await _dirPortadas();

    final grupos = <String, List<String>>{};
    final representantes = <String, _Pista>{};
    for (final pista in _pistas) {
      final artista = pista.artista?.trim() ?? '';
      final album = pista.album?.trim() ?? '';
      if (artista.isEmpty || album.isEmpty) continue;
      // Si el álbum es solo el nombre de la carpeta (fallback de fromMap),
      // no se considera etiqueta real y no se envía a ningún servicio.
      if (album == p.basename(p.dirname(pista.ruta))) continue;
      final clave = '${_normalizarTexto(artista)}|${_normalizarTexto(album)}';
      if (clave == '|' || _caratulasIntentadas.contains(clave)) continue;
      grupos.putIfAbsent(clave, () => <String>[]).add(pista.ruta);
      representantes.putIfAbsent(clave, () => pista);
    }
    if (grupos.isEmpty) return;

    _descargandoCaratulas = true;
    HttpClient? cliente;
    try {
      cliente = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8)
        ..idleTimeout = const Duration(seconds: 5)
        ..autoUncompress = false;
      var consultas = 0;
      var primera = true;

      for (final entrada in grupos.entries) {
        if (!mounted ||
            !widget.ajustes.descargarCaratulas ||
            generacion != _generacionDescarga ||
            consultas >= 10) {
          break;
        }
        final rutas = entrada.value;
        final sigueFaltando = _pistas.any(
          (p) =>
              rutas.contains(p.ruta) &&
              (p.portada == null || !File(p.portada!).existsSync()),
        );
        if (!sigueFaltando) continue;

        if (!primera) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
        }
        primera = false;
        consultas++;

        final pista = representantes[entrada.key]!;
        String? rutaPortada;
        var limiteAlcanzado = false;
        try {
          rutaPortada = await _buscarYDescargarPortada(
            cliente,
            pista,
            dirPortadas,
            generacion,
          );
        } on _LimiteApiAlcanzado {
          limiteAlcanzado = true;
        } catch (_) {
          rutaPortada = null;
        }

        if (!mounted || generacion != _generacionDescarga) break;
        if (limiteAlcanzado) break;
        _caratulasIntentadas.add(entrada.key);
        if (rutaPortada == null) continue;

        var cambio = false;
        for (var i = 0; i < _pistas.length; i++) {
          final actual = _pistas[i];
          if (!rutas.contains(actual.ruta)) continue;
          if (actual.portada != null && File(actual.portada!).existsSync()) {
            continue;
          }
          final nueva = actual.copyWith(portada: rutaPortada);
          _pistas[i] = nueva;
          _cacheMeta[nueva.ruta] = nueva;
          cambio = true;
        }
        if (cambio) {
          await _guardarCacheMeta();
          if (mounted && generacion == _generacionDescarga) setState(() {});
        }
      }
    } finally {
      cliente?.close(force: true);
      _descargandoCaratulas = false;
      if (_descargaPendiente && mounted && widget.ajustes.descargarCaratulas) {
        _descargaPendiente = false;
        unawaited(_descargarCaratulasFaltantes());
      }
    }
  }

  static const _uaMusica = 'Play.py/1.0 (https://github.com/RETBOT/play.py)';

  /// Abre una URL HTTPS validando esquema, host permitido y redirecciones
  /// manuales (sin superar [maxRedirecciones] saltos).
  Future<HttpClientResponse> _pedirHttps(
    HttpClient cliente,
    Uri uri, {
    required Set<String> hosts,
    required String accept,
    int maxRedirecciones = 3,
  }) async {
    var actual = uri;
    for (var i = 0; i <= maxRedirecciones; i++) {
      final host = actual.host.toLowerCase();
      final permitido = hosts.any(
        (h) => h.startsWith('.') ? host.endsWith(h) : host == h,
      );
      if (actual.scheme != 'https' ||
          actual.userInfo.isNotEmpty ||
          (actual.hasPort && actual.port != 443) ||
          !permitido) {
        throw const FormatException('URL fuera de la lista permitida.');
      }
      final req = await cliente
          .getUrl(actual)
          .timeout(const Duration(seconds: 10));
      req.followRedirects = false;
      req.headers
        ..set(HttpHeaders.acceptHeader, accept)
        ..set(HttpHeaders.acceptEncodingHeader, 'identity')
        ..set(HttpHeaders.userAgentHeader, _uaMusica);
      final resp = await req.close().timeout(const Duration(seconds: 10));
      if (resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308) {
        final location = resp.headers.value(HttpHeaders.locationHeader);
        await resp.drain<void>();
        if (location == null || i == maxRedirecciones) {
          throw const FormatException('Redirección inválida.');
        }
        actual = actual.resolve(location);
        continue;
      }
      return resp;
    }
    throw const FormatException('Demasiadas redirecciones.');
  }

  Future<String?> _buscarYDescargarPortada(
    HttpClient cliente,
    _Pista pista,
    String dirPortadas,
    int generacion,
  ) async {
    final artista = _limpiarTermino(pista.artista ?? '');
    final album = _limpiarTermino(pista.album ?? '');
    if (artista.isEmpty || album.isEmpty) return null;

    final uri = Uri.https('api.deezer.com', '/search/album', {
      'q': '$artista $album',
      'limit': '5',
    });

    String? arteUrl;
    try {
      final resp = await _pedirHttps(
        cliente,
        uri,
        hosts: const {'api.deezer.com'},
        accept: 'application/json',
      );
      if (resp.statusCode == 429 || resp.statusCode == 403) {
        await resp.drain<void>();
        throw const _LimiteApiAlcanzado();
      }
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final codificacion = resp.headers
          .value(HttpHeaders.contentEncodingHeader)
          ?.toLowerCase();
      if (codificacion != null &&
          codificacion.isNotEmpty &&
          codificacion != 'identity') {
        await resp.drain<void>();
        return null;
      }
      final bytes = await _leerRespuestaAcotada(resp, 256 * 1024);
      if (bytes == null) return null;
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map<String, dynamic>) return null;
      final resultados = data['data'];
      if (resultados is! List) return null;
      for (final item in resultados) {
        if (item is! Map) continue;
        final titulo = item['title'];
        final artistaObj = item['artist'];
        final artistaR = artistaObj is Map ? artistaObj['name'] : null;
        final cover = item['cover_xl'] ?? item['cover_big'];
        if (titulo is String &&
            artistaR is String &&
            cover is String &&
            _parecido(artista, artistaR) &&
            _parecido(album, titulo)) {
          arteUrl = cover;
          break;
        }
      }
    } catch (e) {
      if (e is _LimiteApiAlcanzado) rethrow;
      return null;
    }
    if (arteUrl == null) return null;

    final uriArte = Uri.tryParse(arteUrl);
    if (uriArte == null ||
        uriArte.scheme != 'https' ||
        uriArte.userInfo.isNotEmpty ||
        (uriArte.hasPort && uriArte.port != 443)) {
      return null;
    }
    final host = uriArte.host.toLowerCase();
    if (host != 'cdn-images.dzcdn.net' && !host.endsWith('.dzcdn.net')) {
      return null;
    }

    try {
      final resp = await _pedirHttps(
        cliente,
        uriArte,
        hosts: const {'cdn-images.dzcdn.net', '.dzcdn.net'},
        accept: 'image/jpeg, image/png',
      );
      if (resp.statusCode != 200) {
        await resp.drain<void>();
        return null;
      }
      final tipo = resp.headers.contentType?.mimeType.toLowerCase() ?? '';
      if (tipo != 'image/jpeg' && tipo != 'image/png') {
        await resp.drain<void>();
        return null;
      }
      final bytes = await _leerRespuestaAcotada(resp, 1536 * 1024);
      if (bytes == null || bytes.isEmpty) return null;

      final medidas = _medidasImagen(bytes);
      if (medidas == null ||
          medidas.ancho <= 0 ||
          medidas.alto <= 0 ||
          medidas.ancho > 1024 ||
          medidas.alto > 1024) {
        return null;
      }
      final esPng = bytes[0] == 0x89 && bytes[1] == 0x50;
      final extension = esPng ? 'png' : 'jpg';
      if (!mounted ||
          generacion != _generacionDescarga ||
          !widget.ajustes.descargarCaratulas) {
        return null;
      }
      return await _guardarPortadaDescargada(bytes, extension, dirPortadas);
    } catch (e) {
      if (e is _LimiteApiAlcanzado) rethrow;
      return null;
    }
  }

  Future<Uint8List?> _leerRespuestaAcotada(
    HttpClientResponse resp,
    int maxBytes,
  ) async {
    final salida = BytesBuilder(copy: false);
    var total = 0;
    await for (final parte in resp.timeout(const Duration(seconds: 10))) {
      total += parte.length;
      if (total > maxBytes) return null;
      salida.add(parte);
    }
    return salida.takeBytes();
  }

  /// Devuelve las pistas (en el mismo orden) con sus etiquetas leídas.
  /// Las ya conocidas salen de la caché; el resto se lee en un Isolate por lotes.
  Future<List<_Pista>> _prepararPistas(List<String> rutas) async {
    await _asegurarCacheMeta();
    final dirPortadas = await _dirPortadas();

    final porRuta = <String, _Pista>{};
    final pendientes = <String>[];

    for (final r in rutas) {
      FileStat st;
      try {
        st = File(r).statSync();
      } catch (_) {
        continue;
      }
      if (st.type == FileSystemEntityType.notFound) continue;

      final c = _cacheMeta[r];
      if (c != null &&
          c.tam == st.size &&
          c.mod == st.modified.millisecondsSinceEpoch) {
        porRuta[r] = c;
      } else {
        pendientes.add(r);
      }
    }

    const lote = 40;
    for (var i = 0; i < pendientes.length; i += lote) {
      final fin = min(i + lote, pendientes.length);
      final parte = pendientes.sublist(i, fin);
      final res = await compute(_leerLoteMetadatos, <String, Object?>{
        'rutas': parte,
        'portadas': dirPortadas,
      });
      for (final m in res) {
        final pista = _Pista.fromMap(m);
        porRuta[pista.ruta] = pista;
        _cacheMeta[pista.ruta] = pista;
      }
      if (mounted) {
        setState(() {
          _progreso = fin / pendientes.length;
          _cargaTexto = 'Leyendo etiquetas… $fin/${pendientes.length}';
        });
      }
    }

    if (pendientes.isNotEmpty) await _guardarCacheMeta();

    if (mounted) {
      setState(() {
        _progreso = null;
        _cargaTexto = null;
      });
    }

    return [
      for (final r in rutas)
        if (porRuta[r] != null) porRuta[r]!,
    ];
  }

  // ======================= Lógica de reproducción =======================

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
    final scheme = Theme.of(context).colorScheme;
    final texto = Theme.of(context).textTheme;
    final mensajero = ScaffoldMessenger.of(context);
    mensajero.hideCurrentSnackBar();
    mensajero.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              _icono(context, Icons.info_rounded, CupertinoIcons.info_circle),
              size: 20,
              color: scheme.onInverseSurface,
            ),
            const SizedBox(width: Espacios.sm),
            Expanded(
              child: Text(
                msg,
                style: texto.bodyMedium?.copyWith(
                  color: scheme.onInverseSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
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

  AudioSource _construirFuente(_Pista pista, Uri? artDefault) {
    final tieneCover = pista.portada != null && File(pista.portada!).existsSync();
    return AudioSource.file(
      pista.ruta,
      tag: MediaItem(
        id: pista.ruta,
        title: pista.titulo,
        artist: pista.artista,
        album: pista.album,
        duration: pista.duracion,
        artUri: tieneCover ? Uri.file(pista.portada!) : artDefault,
        extras: {if (tieneCover) 'portada': pista.portada},
      ),
    );
  }

  List<AudioSource> _construirFuentes(List<_Pista> pistas, Uri? artDefault) {
    return pistas.map((e) => _construirFuente(e, artDefault)).toList();
  }

  /// Reemplaza toda la cola. Permite reanudar en una pista y posición concretas.
  Future<void> _reemplazarCola(
    List<String> rutas, {
    required String titulo,
    int indice = 0,
    Duration posicion = Duration.zero,
  }) async {
    final pistas = await _prepararPistas(rutas);
    if (pistas.isEmpty) {
      _aviso('No se encontraron archivos de audio válidos.');
      return;
    }
    final artUri = await _obtenerPortadaDefaultUri();

    await _player.stop();
    _pistas
      ..clear()
      ..addAll(pistas);
    final conocidas = _pistas.map((e) => e.ruta).toSet();
    _duraciones.removeWhere((ruta, _) => !conocidas.contains(ruta));
    _tituloApp = titulo;

    await _player.setAudioSources(
      _construirFuentes(pistas, artUri),
      initialIndex: indice.clamp(0, pistas.length - 1),
      initialPosition: posicion,
    );
    await _guardarPersistencia();
    if (mounted) setState(() {});
    if (widget.ajustes.descargarCaratulas) {
      unawaited(_descargarCaratulasFaltantes());
    }
  }

  /// Agrega pistas al final o "a continuación" de la que está sonando.
  Future<void> _agregarRutas(
    List<String> rutas, {
    required bool siguiente,
  }) async {
    if (_pistas.isEmpty) {
      await _reemplazarCola(rutas, titulo: p.basename(p.dirname(rutas.first)));
      return;
    }
    if (siguiente && _player.shuffleModeEnabled) {
      _aviso('Desactiva el aleatorio para elegir qué suena a continuación.');
      return;
    }

    final artUri = await _obtenerPortadaDefaultUri();
    final existentes = _pistas.map((e) => e.ruta).toSet();
    final rutasNuevas = rutas.where((r) => !existentes.contains(r)).toList();
    final nuevas = await _prepararPistas(rutasNuevas);

    if (!siguiente) {
      if (nuevas.isEmpty) {
        _aviso('Esas pistas ya estaban en la cola.');
        return;
      }
      _pistas.addAll(nuevas);
      await _player.addAudioSources(_construirFuentes(nuevas, artUri));
      _aviso(
        nuevas.length == 1
            ? 'Agregada al final de la cola.'
            : '${nuevas.length} canciones agregadas al final.',
      );
    } else {
      final idxActual = _player.currentIndex;
      final rutaActual = (idxActual != null && idxActual < _pistas.length)
          ? _pistas[idxActual].ruta
          : null;
      final porRuta = {for (final n in nuevas) n.ruta: n};
      var colocadas = 0;

      for (final ruta in rutas) {
        final cur = rutaActual == null
            ? -1
            : _pistas.indexWhere((e) => e.ruta == rutaActual);
        final i = _pistas.indexWhere((e) => e.ruta == ruta);

        if (i >= 0) {
          if (ruta == rutaActual) continue;
          // Ya estaba en la cola: se mueve justo después de la actual.
          final destino = i < cur ? cur + colocadas : cur + 1 + colocadas;
          if (destino != i) {
            await _player.moveAudioSource(i, destino);
            final t = _pistas.removeAt(i);
            _pistas.insert(destino, t);
          }
          colocadas++;
        } else {
          final nueva = porRuta[ruta];
          if (nueva == null) continue;
          final destino = cur + 1 + colocadas;
          await _player.insertAudioSource(destino, _construirFuente(nueva, artUri));
          _pistas.insert(destino, nueva);
          colocadas++;
        }
      }
      _aviso(
        colocadas == 1
            ? 'Sonará a continuación.'
            : '$colocadas canciones sonarán a continuación.',
      );
    }

    await _guardarPersistencia();
    if (mounted) setState(() {});
    if (widget.ajustes.descargarCaratulas) {
      unawaited(_descargarCaratulasFaltantes());
    }
  }

  Future<void> _quitarPista(String ruta) async {
    final idx = _pistas.indexWhere((e) => e.ruta == ruta);
    if (idx < 0) return;
    // Primero la lista local (síncrono): Dismissible lo exige.
    _pistas.removeAt(idx);
    _duraciones.remove(ruta);
    if (_pistas.isEmpty) _tituloApp = 'Play.py';
    if (mounted) setState(() {});

    await _player.removeAudioSourceAt(idx);
    await _guardarPersistencia();
  }

  Future<void> _reordenar(int viejo, int nuevo) async {
    if (nuevo > viejo) nuevo -= 1;
    if (viejo == nuevo) return;
    final t = _pistas.removeAt(viejo);
    _pistas.insert(nuevo, t);
    if (mounted) setState(() {});

    await _player.moveAudioSource(viejo, nuevo);
    await _guardarPersistencia();
  }

  Future<void> _moverAlFinal(_Pista pista) async {
    if (_player.shuffleModeEnabled) {
      _aviso('Desactiva el aleatorio para cambiar el orden de la cola.');
      return;
    }
    final idx = _pistas.indexWhere((e) => e.ruta == pista.ruta);
    if (idx < 0 || idx == _pistas.length - 1) return;
    await _reordenar(idx, _pistas.length); // _reordenar ajusta el índice final
  }

  Future<void> _restaurarCola() async {
    setState(() => _cargando = true);
    try {
      await _obtenerPortadaDefaultUri();
      final prefs = await SharedPreferences.getInstance();
      final guardadas = prefs.getStringList(_kRutasKey) ?? const <String>[];
      final tituloGuardado = prefs.getString(_kTituloKey);

      final validas = guardadas.where((r) => File(r).existsSync()).toList();

      if (validas.isEmpty) {
        if (guardadas.isNotEmpty) await prefs.remove(_kRutasKey);
        return;
      }

      // Ubicar la pista que sonaba (por ruta, por si faltan archivos).
      final indiceGuardado = prefs.getInt(_kIndiceKey) ?? 0;
      final rutaActual = (indiceGuardado >= 0 && indiceGuardado < guardadas.length)
          ? guardadas[indiceGuardado]
          : null;
      var indice = rutaActual != null ? validas.indexOf(rutaActual) : 0;
      var posMs = prefs.getInt(_kPosKey) ?? 0;
      if (indice < 0) {
        indice = 0;
        posMs = 0;
      }

      final titulo = tituloGuardado ?? p.basename(p.dirname(validas.first));
      await _reemplazarCola(
        validas,
        titulo: titulo,
        indice: indice,
        posicion: Duration(milliseconds: posMs),
      );

      // Modos de repetición y aleatorio.
      final loopIdx = (prefs.getInt(_kLoopKey) ?? 0).clamp(0, LoopMode.values.length - 1);
      await _player.setLoopMode(LoopMode.values[loopIdx]);
      if (prefs.getBool(_kShuffleKey) ?? false) {
        await _player.shuffle();
        await _player.setShuffleModeEnabled(true);
      }

      if (validas.length != guardadas.length) await _guardarPersistencia();
    } catch (e) {
      debugPrint('Error al restaurar cola: $e');
    } finally {
      _restaurando = false;
      if (mounted) {
        setState(() {
          _cargando = false;
          _cargaTexto = null;
          _progreso = null;
        });
      }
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
      String? ruta;
      var noResoluble = false;

      if (Platform.isAndroid) {
        // El selector SAF del canal nativo devuelve una carpeta del proveedor
        // de almacenamiento externo; se resuelve a ruta local y se escanea
        // con dart:io usando READ_MEDIA_AUDIO. Si el proveedor no se puede
        // resolver (nube, volumen no soportado) o el listado falla, se cae a
        // la selección múltiple de pistas.
        try {
          ruta = await _kDirChannel.invokeMethod<String>('elegirDirectorio');
        } on PlatformException catch (e) {
          if (e.code == 'busy') {
            if (mounted) setState(() => _cargando = false);
            return;
          }
          debugPrint('Selector de carpeta Android: ${e.code} ${e.message}');
          noResoluble = true;
        } on MissingPluginException {
          noResoluble = true;
        }
        if (!mounted) return;
        if (ruta == null && !noResoluble) return; // canceló el selector
      } else {
        // pickDirectory() reemplaza a getDirectoryPath() (deprecado en
        // file_picker 13). En iOS/macOS devuelve un Uri de archivo (`file://`).
        final uri = await FilePicker.pickDirectory();
        if (uri == null || !mounted) return;
        ruta = uri.scheme == 'file' ? uri.toFilePath() : null;
      }

      if (ruta != null) {
        final dir = Directory(ruta);
        if (dir.existsSync()) {
          try {
            final encontradas = <String>[];
            await for (final entity in dir.list(
              recursive: true,
              followLinks: false,
            )) {
              if (entity is File &&
                  _extensiones.contains(
                    p.extension(entity.path).toLowerCase(),
                  )) {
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
              await _reemplazarCola(encontradas, titulo: p.basename(ruta));
              return;
            }
          } on FileSystemException {
            // Caer al respaldo si la plataforma no permite listar la carpeta.
          }
        }
      }

      if (mounted) setState(() => _cargando = false);
      _aviso(
        'Este sistema no permite escanear esa carpeta directo; selecciona las pistas de la carpeta.',
      );
      await _seleccionarArchivos();
    } on PlatformException {
      if (mounted) setState(() => _cargando = false);
      _aviso(
        'No se pudo abrir el selector de carpeta; selecciona las pistas de la carpeta.',
      );
      await _seleccionarArchivos();
    } catch (e) {
      _aviso('Error al leer la carpeta: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _cargaTexto = null;
          _progreso = null;
        });
      }
    }
  }

  Future<void> _seleccionarArchivos({
    _ModoAgregar modo = _ModoAgregar.reemplazar,
  }) async {
    if (!await _pedirPermiso()) return;

    setState(() => _cargando = true);
    try {
      final archivos = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: _extensiones.map((e) => e.substring(1)).toList(),
      );
      if (archivos.isEmpty || !mounted) return;

      final seleccionadas = archivos
          .map((archivo) => archivo.path)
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

      switch (modo) {
        case _ModoAgregar.reemplazar:
          await _reemplazarCola(
            seleccionadas,
            titulo: p.basename(p.dirname(seleccionadas.first)),
          );
        case _ModoAgregar.alFinal:
          await _agregarRutas(seleccionadas, siguiente: false);
        case _ModoAgregar.siguiente:
          await _agregarRutas(seleccionadas, siguiente: true);
      }
    } catch (e) {
      _aviso('Error al cargar los archivos: $e');
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _cargaTexto = null;
          _progreso = null;
        });
      }
    }
  }

  Future<void> _limpiarCola() async {
    _generacionDescarga++;
    _descargaPendiente = false;
    await _player.stop();
    await _player.clearAudioSources();
    _pistas.clear();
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

  // ======================= Hojas de opciones =======================

  Future<void> _mostrarHoja({
    String? titulo,
    required List<_OpcionHoja> opciones,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final oscuro = Theme.of(context).brightness == Brightness.dark;

    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: _a(scheme.scrim, oscuro ? 0.55 : 0.28),
      builder: (ctx) {
        final tema = Theme.of(ctx);
        final texto = tema.textTheme;

        final lista = Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _AsaHoja(),
            if (titulo != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Espacios.lg,
                  Espacios.xxs,
                  Espacios.lg,
                  Espacios.sm,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texto.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            for (final o in opciones)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Espacios.xs,
                  vertical: 2,
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(Radios.md),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: Espacios.sm,
                    vertical: 2,
                  ),
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: o.destructiva
                          ? scheme.errorContainer
                          : _a(scheme.primary, oscuro ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(Radios.sm),
                    ),
                    child: Icon(
                      _icono(ctx, o.material, o.cupertino),
                      size: 20,
                      color: o.destructiva
                          ? scheme.onErrorContainer
                          : scheme.primary,
                    ),
                  ),
                  title: Text(
                    o.texto,
                    style: texto.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: o.destructiva ? scheme.error : scheme.onSurface,
                    ),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    o.alElegir();
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Espacios.xs,
                Espacios.xs,
                Espacios.xs,
                0,
              ),
              child: SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radios.md),
                    ),
                    foregroundColor: scheme.onSurfaceVariant,
                    textStyle: texto.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: const Text('Cancelar'),
                ),
              ),
            ),
            const SizedBox(height: Espacios.xs),
          ],
        );

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Espacios.sm,
              0,
              Espacios.sm,
              Espacios.sm,
            ),
            child: _SuperficieHoja(child: lista),
          ),
        );
      },
    );
  }

  // ---------- Hoja de tema y apariencia ----------
  void _alFallarVisualizador(String codigo) {
    if (!mounted) return;
    unawaited(widget.ajustes.establecerVisualizador(false));
    if (codigo == 'permiso') {
      _aviso(
        'Se requiere permiso de micrófono para el visualizador; quedó desactivado.',
        abrirAjustes: true,
      );
    } else {
      _aviso(
        'Este dispositivo no pudo iniciar el visualizador de audio; quedó desactivado.',
      );
    }
  }

  Future<void> _cambiarVisualizador(bool activo) async {
    if (!activo) {
      await widget.ajustes.establecerVisualizador(false);
      return;
    }
    if (Theme.of(context).platform != TargetPlatform.android) {
      await widget.ajustes.establecerVisualizador(true);
      return;
    }

    var estado = await Permission.microphone.status;
    if (estado.isPermanentlyDenied) {
      if (!mounted) return;
      _aviso(
        'Permiso de micrófono bloqueado. Actívalo en Ajustes para usar el visualizador.',
        abrirAjustes: true,
      );
      return;
    }
    if (!estado.isGranted) {
      if (!mounted) return;
      final acepta = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radios.xl),
          ),
          title: const Text('Visualizador de audio'),
          content: const Text(
            'Android pide permiso de micrófono para leer el espectro del audio que está sonando. Play.py no graba ni guarda sonido: solo dibuja las barras mientras la app está abierta. Puedes apagarlo cuando quieras o revocar el permiso en Ajustes de Android.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continuar'),
            ),
          ],
        ),
      );
      if (acepta != true) return;
      estado = await Permission.microphone.request();
      if (!estado.isGranted) {
        if (!mounted) return;
        if (estado.isPermanentlyDenied) {
          _aviso(
            'Permiso de micrófono bloqueado. Actívalo en Ajustes para usar el visualizador.',
            abrirAjustes: true,
          );
        } else {
          _aviso(
            'Sin permiso de micrófono no se puede activar el visualizador.',
          );
        }
        return;
      }
    }
    await widget.ajustes.establecerVisualizador(true);
  }

  Future<void> _cambiarDescargaCaratulas(bool activo) async {
    if (!activo) {
      _generacionDescarga++;
      _descargaPendiente = false;
      await widget.ajustes.establecerDescargarCaratulas(false);
      return;
    }
    if (!mounted) return;
    final acepta = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radios.xl),
        ),
        title: const Text('Descargar carátulas'),
        content: const Text(
          'Play.py buscará las carátulas que falten en el catálogo público de Deezer usando el artista y el álbum de tus pistas. Esos datos se envían a Deezer; tus archivos de audio no se suben. Necesita conexión a internet y puedes apagarlo cuando quieras.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
    if (acepta != true) return;
    _caratulasIntentadas.clear();
    await widget.ajustes.establecerDescargarCaratulas(true);
    unawaited(_descargarCaratulasFaltantes());
  }

  Future<void> _abrirAjustes() {
    final scheme = Theme.of(context).colorScheme;
    final oscuro = Theme.of(context).brightness == Brightness.dark;

    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      barrierColor: _a(scheme.scrim, oscuro ? 0.55 : 0.28),
      builder: (ctx) {
        return AnimatedBuilder(
          animation: widget.ajustes,
          builder: (c, _) {
            final tema = Theme.of(c);
            final scheme = tema.colorScheme;
            final texto = tema.textTheme;
            final oscuro = tema.brightness == Brightness.dark;

            Widget opcionModo({
              required ThemeMode modo,
              required String etiqueta,
              required IconData material,
              required IconData cupertino,
            }) {
              final activo = widget.ajustes.modo == modo;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Semantics(
                    button: true,
                    selected: activo,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(Radios.md),
                        onTap: () => widget.ajustes.establecerModo(modo),
                        child: AnimatedContainer(
                          duration: Movimiento.media,
                          curve: Movimiento.curva,
                          padding: const EdgeInsets.symmetric(
                            vertical: Espacios.sm,
                          ),
                          decoration: BoxDecoration(
                            color: activo
                                ? scheme.primaryContainer
                                : _a(scheme.onSurface, oscuro ? 0.06 : 0.04),
                            borderRadius: BorderRadius.circular(Radios.md),
                            border: Border.all(
                              color: activo
                                  ? _a(scheme.primary, 0.45)
                                  : _a(scheme.outlineVariant, 0.5),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _icono(c, material, cupertino),
                                size: 22,
                                color: activo
                                    ? scheme.onPrimaryContainer
                                    : scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: Espacios.xs),
                              Text(
                                etiqueta,
                                style: texto.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: activo
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            Widget opcionAcento(AcentoTema acento) {
              final activo = widget.ajustes.acento == acento;
              final previa = _esquema(Brightness.light, acento);
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: activo,
                  label: 'Color ${acento.nombre}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(Radios.md),
                    onTap: () => widget.ajustes.establecerAcento(acento),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: Espacios.xs,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: Movimiento.media,
                            curve: Movimiento.curva,
                            width: 52,
                            height: 52,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: activo
                                    ? scheme.primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [acento.semilla, previa.tertiary],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: _a(acento.semilla, 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: activo
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 22,
                                      color: previa.onPrimary,
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: Espacios.xs),
                          Text(
                            acento.nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: texto.labelSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: activo
                                  ? scheme.onSurface
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            Widget opcionEstilo(EstiloPortada estilo) {
              final activo = widget.ajustes.estiloPortada == estilo;
              const ejemplo = _Pista(
                ruta: 'demo',
                titulo: 'Play.py',
                artista: 'Play.py',
                album: 'Play.py',
              );
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Semantics(
                    button: true,
                    selected: activo,
                    label: 'Estilo ${estilo.nombre}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radios.md),
                      onTap: () =>
                          widget.ajustes.establecerEstiloPortada(estilo),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: Espacios.xs,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: Movimiento.media,
                              curve: Movimiento.curva,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(Radios.md),
                                border: Border.all(
                                  color: activo
                                      ? scheme.primary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                                color: activo
                                    ? _a(scheme.primary, oscuro ? 0.18 : 0.08)
                                    : null,
                              ),
                              child: _PortadaGenerativa(
                                pista: ejemplo,
                                tam: 46,
                                estilo: estilo,
                              ),
                            ),
                            const SizedBox(height: Espacios.xs),
                            Text(
                              estilo.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: texto.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: activo
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Espacios.sm,
                  0,
                  Espacios.sm,
                  Espacios.sm,
                ),
                child: _SuperficieHoja(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(c).height * 0.85,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Center(child: _AsaHoja()),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              Espacios.lg,
                              Espacios.xxs,
                              Espacios.lg,
                              Espacios.sm,
                            ),
                            child: Text(
                              'Ajustes',
                              style: texto.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.lg,
                        ),
                        child: Text(
                          'Apariencia',
                          style: texto.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: Espacios.xs),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.sm,
                        ),
                        child: Row(
                          children: [
                            opcionModo(
                              modo: ThemeMode.system,
                              etiqueta: 'Sistema',
                              material: Icons.brightness_auto_rounded,
                              cupertino: CupertinoIcons.brightness,
                            ),
                            opcionModo(
                              modo: ThemeMode.light,
                              etiqueta: 'Claro',
                              material: Icons.light_mode_rounded,
                              cupertino: CupertinoIcons.sun_max,
                            ),
                            opcionModo(
                              modo: ThemeMode.dark,
                              etiqueta: 'Oscuro',
                              material: Icons.dark_mode_rounded,
                              cupertino: CupertinoIcons.moon,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Espacios.lg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.lg,
                        ),
                        child: Text(
                          'Color de acento',
                          style: texto.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: Espacios.xs),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.sm,
                        ),
                        child: Row(
                          children: [
                            for (final a in AcentoTema.values) opcionAcento(a),
                          ],
                        ),
                      ),
                      const SizedBox(height: Espacios.lg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Portadas generativas',
                                    style: texto.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Arte único cuando una pista no tiene carátula.',
                                    style: texto.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Espacios.sm),
                            Switch.adaptive(
                              value: widget.ajustes.portadasGenerativas,
                              onChanged: (v) => widget.ajustes
                                  .establecerPortadasGenerativas(v),
                            ),
                          ],
                        ),
                      ),
                      AnimatedOpacity(
                        duration: Movimiento.media,
                        curve: Movimiento.curva,
                        opacity: widget.ajustes.portadasGenerativas ? 1 : 0.45,
                        child: IgnorePointer(
                          ignoring: !widget.ajustes.portadasGenerativas,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              Espacios.sm,
                              Espacios.sm,
                              Espacios.sm,
                              0,
                            ),
                            child: Row(
                              children: [
                                for (final e in EstiloPortada.values)
                                  opcionEstilo(e),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: Espacios.lg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Visualizador',
                                    style: texto.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Barras reactivas al audio. En Android usa el espectro real y pide permiso de micrófono solo al activarlo; en iOS es una animación. Consume batería.',
                                    style: texto.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Espacios.sm),
                            Switch.adaptive(
                              value: widget.ajustes.visualizadorActivo,
                              onChanged: _cambiarVisualizador,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Espacios.lg),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Espacios.lg,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Descargar carátulas',
                                    style: texto.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Busca carátulas faltantes en Deezer (envía artista y álbum). Requiere internet.',
                                    style: texto.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Espacios.sm),
                            Switch.adaptive(
                              value: widget.ajustes.descargarCaratulas,
                              onChanged: _cambiarDescargaCaratulas,
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          Espacios.xs,
                          Espacios.sm,
                          Espacios.xs,
                          0,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: TextButton(
                            onPressed: () => Navigator.pop(c),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(0, 48),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(Radios.md),
                              ),
                              foregroundColor: scheme.primary,
                              textStyle: texto.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            child: const Text('Listo'),
                          ),
                        ),
                      ),
                      const SizedBox(height: Espacios.xs),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
      },
    );
  }

  void _menuAgregar() {
    _mostrarHoja(
      titulo: 'Agregar canciones',
      opciones: [
        _OpcionHoja(
          Icons.playlist_add_rounded,
          CupertinoIcons.add_circled,
          'Agregar al final de la cola',
          () => _seleccionarArchivos(modo: _ModoAgregar.alFinal),
        ),
        _OpcionHoja(
          Icons.queue_play_next_rounded,
          CupertinoIcons.arrow_turn_down_right,
          'Reproducir a continuación',
          () => _seleccionarArchivos(modo: _ModoAgregar.siguiente),
        ),
      ],
    );
  }

  void _opcionesPista(_Pista pista) {
    _mostrarHoja(
      titulo: pista.titulo,
      opciones: [
        _OpcionHoja(
          Icons.queue_play_next_rounded,
          CupertinoIcons.arrow_turn_down_right,
          'Reproducir a continuación',
          () => _agregarRutas([pista.ruta], siguiente: true),
        ),
        _OpcionHoja(
          Icons.vertical_align_bottom_rounded,
          CupertinoIcons.arrow_down,
          'Mover al final de la cola',
          () => _moverAlFinal(pista),
        ),
        _OpcionHoja(
          Icons.delete_rounded,
          CupertinoIcons.trash,
          'Quitar de la cola',
          () => _quitarPista(pista.ruta),
          destructiva: true,
        ),
      ],
    );
  }

  // ======================= UI =======================

  @override
  Widget build(BuildContext context) {
    final tieneCola = _pistas.isNotEmpty;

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
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_cargando,
              child: AnimatedSwitcher(
                duration: Movimiento.media,
                switchInCurve: Movimiento.curva,
                switchOutCurve: Movimiento.curva,
                child: _cargando
                    ? _capaCarga()
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Capa de carga (tarjeta con progreso) ----------
  Widget _capaCarga() {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);
    final mensaje = _cargaTexto ?? 'Preparando tu música…';
    final progreso = _progreso;

    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _a(scheme.primary, oscuro ? 0.22 : 0.12),
              ),
              child: Icon(
                _icono(context, Icons.graphic_eq_rounded, CupertinoIcons.waveform),
                size: 18,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: Espacios.sm),
            Expanded(
              child: Text(
                mensaje,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: texto.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Espacios.md),
        ClipRRect(
          borderRadius: BorderRadius.circular(Radios.pastilla),
          child: LinearProgressIndicator(
            value: progreso,
            minHeight: 6,
            color: scheme.primary,
            backgroundColor: _a(scheme.onSurface, 0.10),
          ),
        ),
      ],
    );

    final Widget tarjeta;
    if (ios) {
      tarjeta = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radios.xxl),
          boxShadow: [
            BoxShadow(
              color: _a(scheme.shadow, oscuro ? 0.45 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: GlassBox(
          radius: Radios.xxl,
          blur: Cristal.blur,
          padding: const EdgeInsets.all(Espacios.lg),
          child: contenido,
        ),
      );
    } else {
      tarjeta = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radios.xxl),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.surfaceContainerHigh, scheme.surfaceContainer],
          ),
          border: Border.all(
            color: _a(scheme.outlineVariant, oscuro ? 0.45 : 0.65),
          ),
          boxShadow: [
            BoxShadow(
              color: _a(scheme.shadow, oscuro ? 0.45 : 0.16),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(Radios.xxl),
          child: Padding(
            padding: const EdgeInsets.all(Espacios.lg),
            child: contenido,
          ),
        ),
      );
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ModalBarrier(
          dismissible: false,
          color: _a(scheme.scrim, oscuro ? 0.32 : 0.14),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Espacios.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: tarjeta,
            ),
          ),
        ),
      ],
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
        padding: const EdgeInsets.only(left: Espacios.xs),
        child: GlassBox(
          radius: Radios.control,
          blur: Cristal.blurControl,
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
      padding: const EdgeInsets.only(left: Espacios.xs),
      child: IconButton.filledTonal(
        tooltip: tip,
        icon: Icon(material, size: 21),
        style: IconButton.styleFrom(fixedSize: const Size(44, 44)),
        onPressed: onPressed,
      ),
    );
  }

  // ---------- Encabezado de la cola ----------
  Widget _encabezadoCola({required bool aleatorio}) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final cantidad = _pistas.length;
    final etiqueta = cantidad == 1 ? '1 canción' : '$cantidad canciones';

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Espacios.lg,
        0,
        Espacios.lg,
        Espacios.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tituloApp,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: texto.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: Espacios.xxs),
          Row(
            children: [
              Icon(
                _icono(
                  context,
                  Icons.queue_music_rounded,
                  CupertinoIcons.music_note_list,
                ),
                size: 16,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                etiqueta,
                style: texto.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          if (aleatorio) ...[
            const SizedBox(height: Espacios.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: Espacios.sm,
                vertical: Espacios.xs,
              ),
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(Radios.md),
              ),
              child: Row(
                children: [
                  Icon(
                    _icono(
                      context,
                      Icons.shuffle_rounded,
                      CupertinoIcons.shuffle,
                    ),
                    size: 16,
                    color: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: Espacios.xs),
                  Expanded(
                    child: Text(
                      'Aleatorio activo: desactívalo para reordenar la cola.',
                      style: texto.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- Contenido principal (encabezado + cola) ----------
  Widget _contenido(SequenceState? estado) {
    final tieneCola = _pistas.isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final ios = _ios(context);
    final bottomSafe = MediaQuery.of(context).padding.bottom;

    final aleatorio = estado?.shuffleModeEnabled ?? false;
    final tagActual = estado?.currentSource?.tag;
    final rutaActual = tagActual is MediaItem ? tagActual.id : null;

    // Con aleatorio se muestra el orden de reproducción real; sin él, el
    // orden de la cola (editable con arrastre).
    final mapa = {for (final pi in _pistas) pi.ruta: pi};
    final visibles = <_Pista>[];
    if (aleatorio && estado != null) {
      for (final s in estado.effectiveSequence) {
        final t = s.tag;
        if (t is MediaItem && mapa[t.id] != null) visibles.add(mapa[t.id]!);
      }
    } else {
      visibles.addAll(_pistas);
    }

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
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: ios ? -0.6 : -0.2,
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
                _menuAgregar,
              ),
            if (tieneCola)
              _accion(
                Icons.clear_all_rounded,
                CupertinoIcons.trash,
                'Limpiar cola',
                _limpiarCola,
              ),
            _accion(
              Icons.settings_outlined,
              CupertinoIcons.settings,
              'Ajustes',
              _abrirAjustes,
            ),
            const SizedBox(width: Espacios.sm),
          ],
        ),
        if (!tieneCola && (_cargando || _restaurando))
          const SliverFillRemaining(
            hasScrollBody: false,
            child: _EsqueletoCola(),
          )
        else if (!tieneCola)
          SliverFillRemaining(hasScrollBody: false, child: _vacio(scheme))
        else ...[
          SliverToBoxAdapter(
            child: _encabezadoCola(aleatorio: aleatorio),
          ),
          if (aleatorio)
            SliverList.builder(
              itemCount: visibles.length,
              itemBuilder: (context, i) => _itemCola(
                visibles[i],
                i,
                actual: visibles[i].ruta == rutaActual,
                reordenable: false,
              ),
            )
          else
            SliverReorderableList(
              itemCount: visibles.length,
              onReorder: _reordenar,
              // Durante el arrastre la fila sale del Scaffold y se dibuja en
              // el Overlay: el Material transparente conserva el tema.
              proxyDecorator: (child, index, animation) {
                return AnimatedBuilder(
                  animation: animation,
                  builder: (context, c) {
                    final t = Movimiento.curva.transform(animation.value);
                    return Transform.scale(
                      scale: 1 + 0.025 * t,
                      child: Material(type: MaterialType.transparency, child: c),
                    );
                  },
                  child: child,
                );
              },
              itemBuilder: (context, i) => _itemCola(
                visibles[i],
                i,
                actual: visibles[i].ruta == rutaActual,
                reordenable: true,
              ),
            ),
          SliverToBoxAdapter(
            child: SizedBox(
              height:
                  _kAlturaPanel +
                  (widget.ajustes.visualizadorActivo && !_pantallaCompleta
                      ? _kAlturaVisualizador
                      : 0) +
                  bottomSafe,
            ),
          ),
        ],
      ],
    );
  }

  // ---------- Estado vacío ----------
  Widget _vacio(ColorScheme scheme) {
    final tema = Theme.of(context);
    final texto = tema.textTheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);
    final icono = Icon(
      _icono(context, Icons.library_music_rounded, CupertinoIcons.music_note_list),
      size: 52,
      color: ios ? scheme.primary : scheme.onPrimaryContainer,
    );

    final Widget medallon;
    if (ios) {
      medallon = GlassBox(
        radius: 44,
        padding: const EdgeInsets.all(Espacios.xxl),
        child: icono,
      );
    } else {
      medallon = Container(
        width: 132,
        height: 132,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(44),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primaryContainer, scheme.tertiaryContainer],
          ),
          border: Border.all(color: _a(Colors.white, oscuro ? 0.12 : 0.55)),
          boxShadow: [
            BoxShadow(
              color: _a(scheme.primary, oscuro ? 0.30 : 0.18),
              blurRadius: 32,
              offset: const Offset(0, 16),
            ),
          ],
        ),
        child: Center(child: icono),
      );
    }

    final arte = Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 190,
          height: 190,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                _a(scheme.primary, oscuro ? 0.28 : 0.16),
                _a(scheme.primary, 0),
              ],
            ),
          ),
        ),
        medallon,
        Positioned(
          top: 10,
          right: 4,
          child: _BurbujaIcono(
            color: scheme.secondaryContainer,
            iconColor: scheme.onSecondaryContainer,
            icono: _icono(
              context,
              Icons.music_note_rounded,
              CupertinoIcons.music_note,
            ),
          ),
        ),
        Positioned(
          bottom: 16,
          left: 4,
          child: _BurbujaIcono(
            color: scheme.tertiaryContainer,
            iconColor: scheme.onTertiaryContainer,
            icono: _icono(
              context,
              Icons.play_arrow_rounded,
              CupertinoIcons.play_fill,
            ),
          ),
        ),
      ],
    );

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Espacios.xxl,
          Espacios.md,
          Espacios.xxl,
          Espacios.xxl,
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Movimiento.lenta,
          curve: Movimiento.curva,
          builder: (context, t, hijo) => Opacity(
            opacity: t,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - t)),
              child: hijo,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              arte,
              const SizedBox(height: Espacios.xl),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Column(
                  children: [
                    Text(
                      'Tu música, sin conexión',
                      textAlign: TextAlign.center,
                      style: texto.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                      ),
                    ),
                    const SizedBox(height: Espacios.xs),
                    Text(
                      'Elige una carpeta de tu teléfono y empieza a escuchar.',
                      textAlign: TextAlign.center,
                      style: texto.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Espacios.xl),
              FilledButton.icon(
                onPressed: _elegirCarpetaInteligente,
                icon: Icon(
                  _icono(context, Icons.folder_open_rounded, CupertinoIcons.folder),
                  size: 20,
                ),
                label: const Text('Elegir carpeta de música'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------- Carátula (la de la pista, generativa o por defecto) ----------
  Widget _caratula(double tam, {String? portada, _Pista? pista}) {
    final scheme = Theme.of(context).colorScheme;
    final radio = BorderRadius.circular(tam * 0.28);
    final generada = (pista != null && widget.ajustes.portadasGenerativas)
        ? _PortadaGenerativa(
            pista: pista,
            tam: tam,
            estilo: widget.ajustes.estiloPortada,
          )
        : null;

    final rutaPortada = portada ?? pista?.portada;
    final tieneArchivo =
        rutaPortada != null && File(rutaPortada).existsSync();
    if (!tieneArchivo && generada != null) return generada;

    final respaldo =
        generada ??
        Container(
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

    final porDefecto =
        generada ??
        Image.asset(
          _kPortadaAsset,
          fit: BoxFit.cover,
          cacheWidth: (tam * 3).round(),
          errorBuilder: (c, e, s) => respaldo,
        );

    final Widget imagen = !tieneArchivo
        ? porDefecto
        : Image.file(
            File(rutaPortada),
            fit: BoxFit.cover,
            cacheWidth: (tam * 3).round(),
            errorBuilder: (c, e, s) => porDefecto,
          );

    return ClipRRect(
      borderRadius: radio,
      child: SizedBox(width: tam, height: tam, child: imagen),
    );
  }

  // ---------- Elemento de la cola ----------
  Widget _itemCola(
    _Pista pista,
    int i, {
    required bool actual,
    required bool reordenable,
  }) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);

    final duracion = _duraciones[pista.ruta] ?? pista.duracion;
    final textoDuracion = duracion != null ? _fmt(duracion) : '--:--';

    final colorFondo = actual
        ? (ios
              ? _a(scheme.primary, oscuro ? 0.24 : 0.14)
              : scheme.secondaryContainer)
        : (ios
              ? _a(
                  Colors.white,
                  oscuro ? Cristal.tinteFilaOscuro : Cristal.tinteFilaClaro,
                )
              : scheme.surfaceContainerHigh);

    final colorBorde = actual
        ? _a(scheme.primary, oscuro ? 0.55 : 0.35)
        : _a(scheme.outlineVariant, oscuro ? 0.45 : 0.60);

    final colorTitulo = actual
        ? (ios ? scheme.primary : scheme.onSecondaryContainer)
        : scheme.onSurface;

    final colorSecundario = actual
        ? (ios
              ? _a(scheme.primary, 0.85)
              : _a(scheme.onSecondaryContainer, 0.78))
        : scheme.onSurfaceVariant;

    const tamMiniatura = 50.0;
    final radioFila = BorderRadius.circular(ios ? Radios.lg : Radios.xl);
    final radioMiniatura = BorderRadius.circular(tamMiniatura * 0.28);

    final artista = pista.artista?.trim() ?? '';
    final album = pista.album?.trim() ?? '';
    final tieneSubtitulo = artista.isNotEmpty || album.isNotEmpty;

    // Miniatura: carátula real, generativa o icono; ecualizador si está activa.
    final Widget leading;
    if (pista.portada != null) {
      leading = Stack(
        children: [
          _caratula(tamMiniatura, portada: pista.portada, pista: pista),
          if (actual)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: radioMiniatura,
                child: ColoredBox(
                  color: _a(scheme.scrim, 0.48),
                  child: const Center(
                    child: _Ecualizador(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (widget.ajustes.portadasGenerativas) {
      leading = Stack(
        children: [
          _PortadaGenerativa(
            pista: pista,
            tam: tamMiniatura,
            estilo: widget.ajustes.estiloPortada,
          ),
          if (actual)
            Positioned.fill(
              child: ClipRRect(
                borderRadius: radioMiniatura,
                child: ColoredBox(
                  color: _a(scheme.scrim, 0.48),
                  child: const Center(
                    child: _Ecualizador(color: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      );
    } else {
      leading = Container(
        width: tamMiniatura,
        height: tamMiniatura,
        decoration: BoxDecoration(
          borderRadius: radioMiniatura,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: actual
                ? [scheme.primary, scheme.tertiary]
                : [
                    _a(scheme.primary, oscuro ? 0.32 : 0.14),
                    _a(scheme.tertiary, oscuro ? 0.22 : 0.12),
                  ],
          ),
          border: actual
              ? null
              : Border.all(
                  color: _a(scheme.primary, oscuro ? 0.18 : 0.10),
                ),
        ),
        child: Icon(
          actual
              ? _icono(context, Icons.graphic_eq_rounded, CupertinoIcons.waveform)
              : _icono(context, Icons.music_note_rounded, CupertinoIcons.music_note),
          color: actual ? scheme.onPrimary : scheme.primary,
          size: 24,
        ),
      );
    }

    final fondoEliminar = Container(
      color: scheme.error,
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.only(right: Espacios.lg),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Quitar',
            style: texto.labelLarge?.copyWith(
              color: scheme.onError,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: Espacios.xs),
          Icon(
            _icono(context, Icons.delete_rounded, CupertinoIcons.trash),
            color: scheme.onError,
            size: 22,
          ),
        ],
      ),
    );

    return Padding(
      key: ValueKey(pista.ruta),
      padding: const EdgeInsets.symmetric(
        horizontal: Espacios.md,
        vertical: 3,
      ),
      child: ClipRRect(
        borderRadius: radioFila,
        child: Dismissible(
          key: ValueKey('d_${pista.ruta}'),
          direction: DismissDirection.endToStart,
          background: fondoEliminar,
          onDismissed: (_) => _quitarPista(pista.ruta),
          child: Material(
            color: colorFondo,
            shape: RoundedRectangleBorder(
              borderRadius: radioFila,
              side: BorderSide(color: colorBorde),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                final idx = _pistas.indexWhere((e) => e.ruta == pista.ruta);
                if (idx >= 0) {
                  await _player.seek(Duration.zero, index: idx);
                  _player.play();
                }
              },
              onLongPress: () => _opcionesPista(pista),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 4, 9),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: Movimiento.media,
                      curve: Movimiento.curva,
                      width: 3,
                      height: 34,
                      decoration: BoxDecoration(
                        color: actual ? scheme.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(Radios.pastilla),
                      ),
                    ),
                    const SizedBox(width: Espacios.xs),
                    leading,
                    const SizedBox(width: Espacios.sm),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pista.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: texto.titleMedium?.copyWith(
                              color: colorTitulo,
                              fontWeight: actual
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                          if (tieneSubtitulo) ...[
                            const SizedBox(height: 2),
                            Text.rich(
                              TextSpan(
                                children: [
                                  if (artista.isNotEmpty)
                                    TextSpan(
                                      text: artista,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  if (artista.isNotEmpty && album.isNotEmpty)
                                    const TextSpan(text: '  ·  '),
                                  if (album.isNotEmpty) TextSpan(text: album),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: texto.bodySmall?.copyWith(
                                color: colorSecundario,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: Espacios.xs),
                    Text(
                      textoDuracion,
                      style: texto.labelSmall?.copyWith(
                        color: actual
                            ? (ios ? scheme.primary : scheme.onSecondaryContainer)
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (reordenable)
                      ReorderableDragStartListener(
                        index: i,
                        child: SizedBox(
                          width: 36,
                          height: 44,
                          child: Center(
                            child: Icon(
                              _icono(
                                context,
                                Icons.drag_handle_rounded,
                                CupertinoIcons.line_horizontal_3,
                              ),
                              size: 20,
                              color: _a(scheme.onSurfaceVariant, 0.75),
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: Espacios.sm),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Panel flotante "Reproduciendo" ----------
  // ---------- Pantalla completa "Ahora suena" ----------
  Future<void> _abrirReproductorCompleto() async {
    if (_pantallaCompleta) return;
    setState(() => _pantallaCompleta = true);
    try {
      await Navigator.of(context).push(
        PageRouteBuilder<void>(
          transitionDuration: Movimiento.media,
          reverseTransitionDuration: Movimiento.media,
          pageBuilder: (context, animation, secondaryAnimation) =>
              _PantallaAhoraSuena(
                player: _player,
                ajustes: widget.ajustes,
                pistas: _pistas,
              ),
          transitionsBuilder:
              (context, animation, secondaryAnimation, child) {
                final curva = CurvedAnimation(
                  parent: animation,
                  curve: Movimiento.curva,
                  reverseCurve: Curves.easeInCubic,
                );
                return FadeTransition(
                  opacity: curva,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.08),
                      end: Offset.zero,
                    ).animate(curva),
                    child: child,
                  ),
                );
              },
        ),
      );
    } finally {
      if (mounted) setState(() => _pantallaCompleta = false);
    }
  }

  Widget _panel(SequenceState? estado) {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);

    final tag = estado?.currentSource?.tag;
    final item = tag is MediaItem ? tag : null;
    final portada = item?.extras?['portada'] as String?;
    _Pista? pistaActual;
    if (item != null) {
      for (final p in _pistas) {
        if (p.ruta == item.id) {
          pistaActual = p;
          break;
        }
      }
    }
    final subtitulo = [
      item?.artist,
      item?.album,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

    const tamCaratula = 56.0;
    final radioPanel = BorderRadius.circular(Radios.panel);
    final rellenoPanel = const EdgeInsets.fromLTRB(
      Espacios.lg,
      Espacios.md,
      Espacios.lg,
      Espacios.sm,
    );

    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          button: true,
          label: 'Abrir reproductor en pantalla completa',
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(Radios.lg),
              onTap: _abrirReproductorCompleto,
              child: Row(
                children: [
                  DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(tamCaratula * 0.28),
                boxShadow: [
                  BoxShadow(
                    color: _a(scheme.shadow, oscuro ? 0.40 : 0.18),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: _caratula(
                tamCaratula,
                portada: portada,
                pista: pistaActual,
              ),
            ),
            const SizedBox(width: Espacios.md),
            Expanded(
              child: AnimatedSwitcher(
                duration: Movimiento.media,
                switchInCurve: Movimiento.curva,
                switchOutCurve: Movimiento.curva,
                layoutBuilder: (actual, anteriores) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...anteriores, ?actual],
                ),
                transitionBuilder: (hijo, animacion) => FadeTransition(
                  opacity: animacion,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.18),
                      end: Offset.zero,
                    ).animate(animacion),
                    child: hijo,
                  ),
                ),
                child: Column(
                  key: ValueKey(item?.id ?? 'sin-pista'),
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item?.title ?? 'Nada en reproducción',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: texto.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (subtitulo.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: texto.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
                    const SizedBox(width: Espacios.xs),
                    Icon(
                      _icono(
                        context,
                        Icons.keyboard_arrow_up_rounded,
                        CupertinoIcons.chevron_up,
                      ),
                      size: 20,
                      color: _a(scheme.onSurfaceVariant, 0.8),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: Espacios.xs),
        if (widget.ajustes.visualizadorActivo && !_pantallaCompleta) ...[
          _VisualizadorAudio(
            player: _player,
            ios: ios,
            onFallo: _alFallarVisualizador,
          ),
          const SizedBox(height: Espacios.xs),
        ],
        _barraProgreso(),
        _botones(),
      ],
    );

    if (ios) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radioPanel,
          boxShadow: [
            BoxShadow(
              color: _a(scheme.shadow, oscuro ? 0.45 : 0.14),
              blurRadius: 28,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        child: GlassBox(
          radius: Radios.panel,
          blur: Cristal.blurPanel,
          padding: rellenoPanel,
          child: contenido,
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radioPanel,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.surfaceContainerHigh, scheme.surfaceContainer],
        ),
        border: Border.all(
          color: _a(scheme.outlineVariant, oscuro ? 0.45 : 0.65),
        ),
        boxShadow: [
          BoxShadow(
            color: _a(scheme.shadow, oscuro ? 0.45 : 0.16),
            blurRadius: 32,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radioPanel,
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: rellenoPanel, child: contenido),
        ),
      ),
    );
  }

  // ---------- Barra de progreso ----------
  Widget _barraProgreso() {
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final texto = tema.textTheme;

    return StreamBuilder<Duration?>(
      stream: _player.durationStream,
      builder: (context, durSnap) {
        final total = durSnap.data ?? Duration.zero;
        return StreamBuilder<Duration>(
          stream: _player.positionStream,
          builder: (context, posSnap) {
            var pos = posSnap.data ?? Duration.zero;
            if (pos > total) pos = total;
            final estiloTiempo = texto.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            return Column(
              children: [
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: scheme.primary,
                    inactiveTrackColor: _a(scheme.onSurface, 0.12),
                    thumbColor: scheme.primary,
                    overlayColor: _a(scheme.primary, 0.14),
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                      elevation: 0,
                      pressedElevation: 2,
                    ),
                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
                    trackShape: const RoundedRectSliderTrackShape(),
                  ),
                  child: Slider(
                    value: pos.inMilliseconds.toDouble(),
                    max: total.inMilliseconds.toDouble().clamp(1, double.infinity),
                    onChanged: (v) =>
                        _player.seek(Duration(milliseconds: v.round())),
                    semanticFormatterCallback: (v) =>
                        _fmt(Duration(milliseconds: v.round())),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Espacios.xs),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _fmt(pos),
                        style: estiloTiempo?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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
    final tema = Theme.of(context);
    final scheme = tema.colorScheme;
    final oscuro = tema.brightness == Brightness.dark;
    final ios = _ios(context);
    const tamPlay = 64.0;

    Widget botonSecundario({
      required bool activo,
      required IconData icono,
      required String tip,
      required VoidCallback onPressed,
    }) {
      return IconButton(
        tooltip: tip,
        iconSize: 22,
        style: IconButton.styleFrom(
          fixedSize: const Size(44, 44),
          foregroundColor: activo ? scheme.primary : scheme.onSurfaceVariant,
          backgroundColor: activo
              ? _a(scheme.primary, oscuro ? 0.22 : 0.12)
              : Colors.transparent,
        ),
        icon: Icon(icono),
        onPressed: onPressed,
      );
    }

    Widget botonPlay({
      required Widget hijo,
      required VoidCallback? onPressed,
    }) {
      if (ios) {
        return DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _a(scheme.primary, oscuro ? 0.45 : 0.30),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: GlassBox(
            radius: tamPlay / 2,
            blur: Cristal.blurControl,
            tinte: _a(scheme.primary, 0.92),
            child: SizedBox(
              width: tamPlay,
              height: tamPlay,
              child: IconButton(
                iconSize: 30,
                color: scheme.onPrimary,
                icon: hijo,
                onPressed: onPressed,
              ),
            ),
          ),
        );
      }
      return IconButton.filled(
        style: IconButton.styleFrom(
          fixedSize: const Size(tamPlay, tamPlay),
          shape: const CircleBorder(),
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          disabledBackgroundColor: scheme.primary,
          disabledForegroundColor: scheme.onPrimary,
          elevation: 4,
          shadowColor: _a(scheme.primary, 0.55),
          iconSize: 32,
        ),
        icon: hijo,
        onPressed: onPressed,
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        // Aleatorio
        StreamBuilder<bool>(
          stream: _player.shuffleModeEnabledStream,
          builder: (context, snap) {
            final activo = snap.data ?? false;
            return botonSecundario(
              activo: activo,
              tip: 'Aleatorio',
              icono: _icono(context, Icons.shuffle_rounded, CupertinoIcons.shuffle),
              onPressed: () async {
                if (!activo) await _player.shuffle();
                await _player.setShuffleModeEnabled(!activo);
              },
            );
          },
        ),
        // Anterior
        IconButton(
          tooltip: 'Anterior',
          iconSize: 30,
          style: IconButton.styleFrom(
            fixedSize: const Size(48, 48),
            foregroundColor: scheme.onSurface,
          ),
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
            final cargando = procesando == ProcessingState.loading ||
                procesando == ProcessingState.buffering;
            if (cargando) {
              return botonPlay(
                onPressed: null,
                hijo: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: scheme.onPrimary,
                    backgroundColor: _a(scheme.onPrimary, 0.25),
                  ),
                ),
              );
            }
            final sonando = st?.playing ?? false;
            final icono = ios
                ? (sonando ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill)
                : (sonando ? Icons.pause_rounded : Icons.play_arrow_rounded);
            return botonPlay(
              onPressed: sonando ? _player.pause : _player.play,
              hijo: AnimatedSwitcher(
                duration: Movimiento.rapida,
                switchInCurve: Movimiento.curva,
                transitionBuilder: (hijo, animacion) => FadeTransition(
                  opacity: animacion,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.85, end: 1).animate(animacion),
                    child: hijo,
                  ),
                ),
                child: Icon(icono, key: ValueKey(sonando)),
              ),
            );
          },
        ),
        // Siguiente
        IconButton(
          tooltip: 'Siguiente',
          iconSize: 30,
          style: IconButton.styleFrom(
            fixedSize: const Size(48, 48),
            foregroundColor: scheme.onSurface,
          ),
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
            final activo = modo != LoopMode.off;
            final iconoModo = modo == LoopMode.one
                ? _icono(context, Icons.repeat_one_rounded, CupertinoIcons.repeat_1)
                : _icono(context, Icons.repeat_rounded, CupertinoIcons.repeat);
            return botonSecundario(
              activo: activo,
              tip: 'Repetir',
              icono: iconoModo,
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