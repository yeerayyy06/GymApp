import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:gym_tracker/core/providers/database_provider.dart';
import 'package:gym_tracker/core/providers/settings_providers.dart';
import 'package:gym_tracker/main.dart';

import 'helpers/test_env.dart';

void main() {
  testWidgets('App boots and renders floating navigation', (tester) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({
      'settings.hasCompletedOnboarding': true,
    });
    final prefs = await SharedPreferences.getInstance();
    // Base de datos real (SQLite en memoria): el bootstrap siembra el
    // catálogo y las pantallas leen de verdad, sin stubs de providers.
    final db = newTestDatabase();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWith((ref) {
            ref.onDispose(db.close);
            return db;
          }),
        ],
        child: const GymTrackerApp(),
      ),
    );
    // Frames fijos en lugar de pumpAndSettle: la UI tiene animaciones que no
    // terminan nunca (shimmer, pulsos).
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(tester.takeException(), isNull);
    // La cápsula flotante tiene las tres pestañas (solo iconos, con su
    // nombre para VoiceOver) y al lado el botón de empezar.
    expect(find.bySemanticsLabel('Hoy'), findsOneWidget);
    expect(find.bySemanticsLabel('Progreso'), findsOneWidget);
    expect(find.bySemanticsLabel('Tú'), findsOneWidget);
    expect(find.textContaining('Empezar'), findsWidgets);

    final exercises =
        await tester.runAsync(() => db.select(db.exercises).get());
    expect(exercises, isNotEmpty);

    // Desmonta el árbol (cierra los streams de Drift y la base de datos)
    // antes de que el test compruebe que no quedan timers pendientes.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
    semantics.dispose();
  });
}
