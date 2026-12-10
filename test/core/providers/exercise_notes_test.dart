import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gym_tracker/core/providers/exercise_notes_provider.dart';
import 'package:gym_tracker/core/providers/settings_providers.dart';
import 'package:gym_tracker/core/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'training.exerciseNote.bench': '  Asiento en 4  ',
      'training.exerciseNote.blank': '   ',
      'settings.weightUnit': 'kg',
    });
    prefs = await SharedPreferences.getInstance();
    container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
  });

  tearDown(() => container.dispose());

  test('carga las notas guardadas (sin espacios, sin las vacías)', () {
    expect(container.read(exerciseNotesProvider), {'bench': 'Asiento en 4'});
  });

  test('guardar recorta y persiste; vacía la borra', () async {
    final notes = container.read(exerciseNotesProvider.notifier);
    await notes.setNote('squat', '  Barra alta, talones elevados ');
    expect(container.read(exerciseNotesProvider)['squat'],
        'Barra alta, talones elevados');
    expect(prefs.getString('training.exerciseNote.squat'),
        'Barra alta, talones elevados');

    await notes.setNote('squat', '   ');
    expect(container.read(exerciseNotesProvider).containsKey('squat'), isFalse);
    expect(prefs.containsKey('training.exerciseNote.squat'), isFalse);

    await notes.setNote('bench', null);
    expect(container.read(exerciseNotesProvider), isEmpty);
  });

  test('las notas largas se cortan al máximo', () async {
    await container
        .read(exerciseNotesProvider.notifier)
        .setNote('row', 'x' * (ExerciseNotesNotifier.maxLength + 50));
    expect(container.read(exerciseNotesProvider)['row']!.length,
        ExerciseNotesNotifier.maxLength);
  });

  test('se recargan al restaurar una copia', () async {
    expect(container.read(exerciseNotesProvider)['bench'], 'Asiento en 4');
    await prefs.setString('training.exerciseNote.bench', 'Asiento en 5');
    container.read(preferencesRevisionProvider.notifier).state++;
    expect(container.read(exerciseNotesProvider)['bench'], 'Asiento en 5');
  });

  test('viajan en las copias de seguridad y se borran con todo', () {
    expect(
      BackupService.preferencePrefixes
          .any(ExerciseNotesNotifier.prefix.startsWith),
      isTrue,
    );
  });
}
