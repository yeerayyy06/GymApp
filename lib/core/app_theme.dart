import 'dart:math' as math;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta basada en los colores de sistema de iOS en modo oscuro.
/// Todo el color de la app sale de aquí: superficies neutras y un
/// único acento, más colores semánticos reservados para datos.
abstract final class AppColors {
  // Fondos y superficies (grouped background de iOS).
  static const background = Color(0xFF000000);
  static const surface1 = Color(0xFF1C1C1E);
  static const surface2 = Color(0xFF2C2C2E);
  static const surface3 = Color(0xFF3A3A3C);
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
  static const record = yellow; // PRs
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
        backgroundColor: AppColors.surface1,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: AppColors.surface1,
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

  /// Tracking dinámico de Inter (rsms.me/inter/dynmetrics): el
  /// espaciado se ajusta al tamaño igual que hace SF Pro en iOS.
  static double _tracking(double size) =>
      size * (-0.0223 + 0.185 * math.exp(-0.1745 * size));

  static TextStyle _style(
    double size,
    FontWeight weight, {
    required double height,
    Color color = AppColors.label,
    bool tabular = false,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      height: height,
      letterSpacing: _tracking(size),
      color: color,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  /// Escala tipográfica de iOS (Large Title, Title 1-3, Headline,
  /// Body, Subheadline, Footnote, Caption) mapeada a Material.
  static TextTheme _textTheme() {
    return TextTheme(
      displayLarge: _style(56, FontWeight.w700, height: 1.05, tabular: true),
      displayMedium: _style(44, FontWeight.w700, height: 1.08, tabular: true),
      displaySmall: _style(34, FontWeight.w700, height: 1.12, tabular: true),
      headlineLarge: _style(34, FontWeight.w700, height: 1.2),
      headlineMedium:
          _style(28, FontWeight.w700, height: 1.2, tabular: true),
      headlineSmall:
          _style(22, FontWeight.w700, height: 1.27, tabular: true),
      titleLarge: _style(20, FontWeight.w600, height: 1.25),
      titleMedium: _style(17, FontWeight.w600, height: 1.29),
      titleSmall: _style(15, FontWeight.w600, height: 1.33),
      bodyLarge: _style(17, FontWeight.w400, height: 1.29),
      bodyMedium: _style(15, FontWeight.w400, height: 1.33),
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
