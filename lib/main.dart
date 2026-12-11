import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_theme.dart';
import 'core/providers/settings_providers.dart';
import 'core/router/app_router.dart';
import 'core/services/settings_service.dart';
import 'features/workout/widgets/screen_awake_controller.dart';
import 'shared/accessibility.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Archivo va dentro de la app: su licencia OFL aparece en Licencias.
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Archivo'], text);
  });
  final prefs = await SharedPreferences.getInstance();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF000000),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.error_outline, color: Colors.redAccent, size: 36),
                const SizedBox(height: 12),
                const Text(
                  'Algo ha fallado al renderizar',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  details.exceptionAsString(),
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
                if (kDebugMode && details.stack != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    details.stack.toString(),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontFamily: 'monospace',
                      fontSize: 10,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  };

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const GymTrackerApp(),
    ),
  );
}

class GymTrackerApp extends ConsumerWidget {
  const GymTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    final appearance = ref.watch(
      settingsProvider.select((s) => s.appearanceMode),
    );
    final accent = ref.watch(
      settingsProvider.select((s) => s.accentColor),
    );
    final contrast = ref.watch(
      settingsProvider.select((s) => s.increaseContrast),
    );
    final reduceTransparency = ref.watch(
      settingsProvider.select((s) => s.reduceTransparency),
    );
    final theme = appearance == AppearanceMode.mono
        ? AppTheme.mono(highContrast: contrast)
        : AppTheme.colored(
            AppTheme.systemAccentNamed(accent.name),
            highContrast: contrast,
          );
    return MaterialApp.router(
      title: 'Gym Tracker',
      theme: theme,
      themeMode: ThemeMode.dark,
      locale: const Locale('es', 'ES'),
      supportedLocales: const [Locale('es', 'ES'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        Widget result = AppAccessibility(
          reduceMotion: reduceMotion,
          reduceTransparency: reduceTransparency,
          child: ScreenAwakeController(
            child: child ?? const SizedBox.shrink(),
          ),
        );
        if (reduceMotion) {
          const fade = FadePageTransitionsBuilder();
          result = Theme(
            data: Theme.of(context).copyWith(
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: {
                  TargetPlatform.iOS: fade,
                  TargetPlatform.android: fade,
                  TargetPlatform.macOS: fade,
                  TargetPlatform.linux: fade,
                  TargetPlatform.windows: fade,
                  TargetPlatform.fuchsia: fade,
                },
              ),
            ),
            child: result,
          );
        }
        return result;
      },
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
