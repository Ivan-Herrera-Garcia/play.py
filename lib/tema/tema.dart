// TODO: migrar a package:material_ui cuando toda la app migre.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

// ======================= Utilidades de estilo =======================

bool esIos(BuildContext c) => Theme.of(c).platform == TargetPlatform.iOS;

Color conAlfa(Color c, double opacidad) =>
    c.withAlpha((opacidad.clamp(0.0, 1.0) * 255).round());

IconData iconoPlataforma(BuildContext c, IconData material, IconData cupertino) =>
    esIos(c) ? cupertino : material;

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

ColorScheme construirEsquema(Brightness brillo, AcentoTema acento) {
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

ThemeData construirTema(Brightness brillo, AcentoTema acento) {
  final scheme = construirEsquema(brillo, acento);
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
      linearTrackColor: conAlfa(scheme.onSurface, 0.08),
      circularTrackColor: conAlfa(scheme.onSurface, 0.08),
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
      inactiveTrackColor: conAlfa(scheme.onSurface, 0.12),
      thumbColor: scheme.primary,
      overlayColor: conAlfa(scheme.primary, 0.12),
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
