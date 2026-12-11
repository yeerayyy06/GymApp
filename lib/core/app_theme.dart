import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Familias de Archivo empaquetadas en la app (ver pubspec.yaml).
abstract final class AppFonts {
  /// Texto corrido, botones y etiquetas (anchura normal).
  static const text = 'Archivo';

  /// Titulares en mayúsculas (anchura extendida, 125).
  static const display = 'ArchivoExpanded';

  /// Cifras: pesos, series, tiempos (anchura estrecha, 75).
  static const numbers = 'ArchivoCondensed';
}

/// Paleta basada en los colores de sistema de iOS en modo oscuro.
/// Todo el color de la app sale de aquí: superficies neutras y un
/// único acento, más colores semánticos reservados para datos.
abstract final class AppColors {
  // Fondos y superficies (grouped background de iOS).
  static const background = Color(0xFF000000);
  static const surface1 = Color(0xFF1C1C1E);
  static const surface2 = Color(0xFF2C2C2E);
  static const surface3 = Color(0xFF3A3A3C);

  /// Panel de contenido sobre el negro: casi negro con un filete.
  static const panel = Color(0xFF0E0E10);

  /// Control dentro de un panel (pasos de peso, campos).
  static const panelControl = Color(0xFF1A1A1D);

  static Color get hairline =>
      highContrast ? const Color(0x38FFFFFF) : const Color(0x14FFFFFF);

  // Brillo de estado: el color dice cómo vas.
  /// Listo para entrenar (verde azulado).
  static const ready = Color(0xFF14D2B4);
  static const readyText = Color(0xFF5FE3CC);
  static const onReady = Color(0xFF00261F);

  /// Entrenando (naranja).
  static const active = Color(0xFFFF5B2E);
  static const activeText = Color(0xFFFF8A63);
  static const activeWarm = Color(0xFFFFB340);

  /// Récord (lima).
  static const onRecord = Color(0xFF1A2500);
  /// Contraste aumentado (Ajustes › Accesibilidad). Safari no informa a
  /// las apps web del ajuste de iOS, así que la app tiene el suyo propio.
  /// Se fija antes de construir el tema (ver [AppTheme]).
  static bool highContrast = false;

  static Color get separator =>
      highContrast ? const Color(0xFF636366) : const Color(0xFF38383A);

  // Jerarquía de texto (label, secondaryLabel, tertiaryLabel...).
  static const label = Color(0xFFFFFFFF);
  static Color get label2 =>
      highContrast ? const Color(0xD9EBEBF5) : const Color(0x99EBEBF5);
  static Color get label3 =>
      highContrast ? const Color(0x99EBEBF5) : const Color(0x4DEBEBF5);
  static Color get label4 =>
      highContrast ? const Color(0x66EBEBF5) : const Color(0x29EBEBF5);

  // Rellenos translúcidos para controles.
  static Color get fill1 =>
      highContrast ? const Color(0x7A787880) : const Color(0x5C787880);
  static Color get fill2 =>
      highContrast ? const Color(0x70787880) : const Color(0x52787880);
  static Color get fill3 =>
      highContrast ? const Color(0x5C767680) : const Color(0x3D767680);
  static Color get fill4 =>
      highContrast ? const Color(0x4D767680) : const Color(0x2E767680);

  // Colores de sistema (variante oscura).
  static const red = Color(0xFFFF453A);
  static const orange = Color(0xFFFF9F0A);
  static const yellow = Color(0xFFFFD60A);
  static const green = Color(0xFF30D158);
  static const mint = Color(0xFF63E6E2);
  static const teal = Color(0xFF40C8E0);
  static const cyan = Color(0xFF64D2FF);
  static const blue = Color(0xFF0A84FF);
  static const indigo = Color(0xFF5E5CE6);
  static const purple = Color(0xFFBF5AF2);
  static const pink = Color(0xFFFF375F);
  static const gray = Color(0xFF8E8E93);

  // Semánticos de la app.
  static const record = Color(0xFFC8F560); // récords (lima)
  static const positive = green;
  static const negative = red;
  static const sleep = indigo;
  static const water = cyan;
  static const training = green;
}

abstract final class AppRadii {
  static const card = 22.0;
  static const tile = 16.0;
  static const control = 12.0;
  static const sheet = 30.0;
}

abstract final class AppSpace {
  /// Margen horizontal de página (como las listas agrupadas de iOS).
  static const page = 16.0;
  static const gap = 12.0;
  static const section = 28.0;
}

extension TextStyleTabular on TextStyle {
  /// Cifras de ancho fijo: imprescindible en temporizadores y tablas.
  TextStyle get tabular =>
      copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Cifras en Archivo estrecha y de ancho fijo (pesos, series, tiempos).
  TextStyle get numeric => copyWith(
        fontFamily: AppFonts.numbers,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// Estilos propios del diseño que no encajan en la escala de Material.
abstract final class AppText {
  /// Titular de pantalla: Archivo extendida en mayúsculas. El texto se
  /// pasa a mayúsculas al pintarlo (ver [LargeTitlePage]).
  static const headline = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 34,
    height: 1.04,
    fontWeight: FontWeight.w800,
    color: AppColors.label,
  );

  /// Título de sección o de panel ("PUSH A", "RÉCORDS").
  static const section = TextStyle(
    fontFamily: AppFonts.display,
    fontSize: 17,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    color: AppColors.label,
  );

  /// Frase con datos bajo el titular.
  static TextStyle get lede => TextStyle(
        fontFamily: AppFonts.text,
        fontSize: 17,
        height: 1.38,
        fontWeight: FontWeight.w400,
        color: AppColors.label2,
      );
}

class AppTheme {
  AppTheme._();

  /// Identidad por defecto: blanco sobre negro.
  static ThemeData mono({bool highContrast = false}) => _build(
        accent: AppColors.label,
        onAccent: AppColors.background,
        highContrast: highContrast,
      );

  /// Variante con acento de color elegido por el usuario.
  static ThemeData colored(Color accent, {bool highContrast = false}) => _build(
        accent: accent,
        onAccent: accent.computeLuminance() > 0.55
            ? AppColors.background
            : AppColors.label,
        highContrast: highContrast,
      );

  /// Traduce el nombre del acento elegido en Ajustes a un color de
  /// sistema de iOS, para no depender de tonos arbitrarios.
  static Color systemAccentNamed(String name) {
    switch (name) {
      case 'violet':
        return AppColors.purple;
      case 'green':
        return AppColors.green;
      case 'orange':
        return AppColors.orange;
      case 'blue':
        return AppColors.blue;
      case 'pink':
        return AppColors.pink;
      case 'indigo':
      default:
        return AppColors.indigo;
    }
  }

  static ThemeData _build({
    required Color accent,
    required Color onAccent,
    required bool highContrast,
  }) {
    AppColors.highContrast = highContrast;
    final scheme = const ColorScheme.dark().copyWith(
      primary: accent,
      onPrimary: onAccent,
      primaryContainer: accent.withValues(alpha: 0.18),
      onPrimaryContainer: accent,
      secondary: AppColors.gray,
      onSecondary: AppColors.background,
      secondaryContainer: AppColors.fill3,
      onSecondaryContainer: AppColors.label,
      tertiary: accent,
      onTertiary: onAccent,
      error: AppColors.red,
      onError: AppColors.label,
      surface: AppColors.background,
      onSurface: AppColors.label,
      onSurfaceVariant: const Color(0xFF8D8D93),
      surfaceContainerLowest: const Color(0xFF0B0B0C),
      surfaceContainerLow: const Color(0xFF141415),
      surfaceContainer: AppColors.surface1,
      surfaceContainerHigh: AppColors.surface2,
      surfaceContainerHighest: AppColors.surface3,
      outline: const Color(0xFF48484A),
      outlineVariant: AppColors.separator,
      surfaceTint: Colors.transparent,
      shadow: Colors.black,
      inverseSurface: AppColors.label,
      onInverseSurface: AppColors.background,
    );
    final text = _textTheme();

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: AppFonts.text,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.background,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.white.withValues(alpha: 0.04),
      hoverColor: Colors.white.withValues(alpha: 0.03),
      textTheme: text,
      iconTheme: const IconThemeData(color: AppColors.label, size: 22),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
          TargetPlatform.fuchsia: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: text.titleMedium,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          textStyle: text.labelLarge,
          disabledBackgroundColor: AppColors.fill3,
          disabledForegroundColor: AppColors.label3,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(0, 44),
          foregroundColor: AppColors.label,
          side: BorderSide(color: AppColors.separator),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: const StadiumBorder(),
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: AppColors.label),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: AppColors.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.card)),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: AppColors.separator,
        thickness: 0.5,
        space: 0.5,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surface3,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.label),
        actionTextColor: accent,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 104),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xF22C2C2E),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: AppColors.label2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: const Color(0xFF151517),
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: const Color(0xFF151517),
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: AppColors.label3,
        dragHandleSize: Size(36, 5),
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface2,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black,
        textStyle: text.bodyLarge,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.fill4,
        hintStyle: text.bodyLarge?.copyWith(color: AppColors.label3),
        labelStyle: text.bodyMedium?.copyWith(color: AppColors.label2),
        floatingLabelStyle: text.bodyMedium?.copyWith(color: AppColors.label2),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.control),
          borderSide: BorderSide(
            color: accent.withValues(alpha: 0.7),
            width: 1.2,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16),
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
        iconColor: AppColors.label2,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.green
              : AppColors.fill1,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: accent,
        inactiveTrackColor: AppColors.fill1,
        thumbColor: Colors.white,
        overlayColor: Colors.transparent,
        trackHeight: 4,
        showValueIndicator: ShowValueIndicator.onDrag,
        valueIndicatorColor: AppColors.surface3,
        valueIndicatorTextStyle: text.labelMedium?.copyWith(
          color: AppColors.label,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: AppColors.fill3,
        circularTrackColor: AppColors.fill3,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.surface3,
          borderRadius: BorderRadius.circular(10),
        ),
        textStyle: text.labelMedium?.copyWith(color: AppColors.label),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.fill4,
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium?.copyWith(color: AppColors.label),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.surface1,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.surface1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
    );
  }

  static TextStyle _style(
    double size,
    FontWeight weight, {
    required double height,
    String family = AppFonts.text,
    Color color = AppColors.label,
    bool tabular = false,
  }) {
    return TextStyle(
      fontFamily: family,
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: 0,
      color: color,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  /// Escala tipográfica de iOS mapeada a Material, con Archivo: las
  /// cifras grandes (display y headline medio/pequeño) en la estrecha y
  /// el título de página en la extendida.
  static TextTheme _textTheme() {
    const n = AppFonts.numbers;
    return TextTheme(
      displayLarge: _style(56, FontWeight.w700,
          height: 1.0, family: n, tabular: true),
      displayMedium: _style(44, FontWeight.w700,
          height: 1.04, family: n, tabular: true),
      displaySmall: _style(34, FontWeight.w700,
          height: 1.08, family: n, tabular: true),
      headlineLarge: AppText.headline,
      headlineMedium: _style(28, FontWeight.w700,
          height: 1.14, family: n, tabular: true),
      headlineSmall: _style(22, FontWeight.w700,
          height: 1.2, family: n, tabular: true),
      titleLarge: _style(20, FontWeight.w600, height: 1.25),
      titleMedium: _style(17, FontWeight.w600, height: 1.29),
      titleSmall: _style(15, FontWeight.w600, height: 1.33),
      bodyLarge: _style(17, FontWeight.w400, height: 1.32),
      bodyMedium: _style(15, FontWeight.w400, height: 1.36),
      bodySmall: _style(13, FontWeight.w400,
          height: 1.38, color: AppColors.label2),
      labelLarge: _style(17, FontWeight.w600, height: 1.29),
      labelMedium: _style(13, FontWeight.w500,
          height: 1.38, color: AppColors.label2),
      labelSmall: _style(12, FontWeight.w500,
          height: 1.33, color: AppColors.label2),
    );
  }
}
