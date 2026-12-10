import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../core/database/app_database.dart';
import '../../core/providers/data_providers.dart';
import '../../core/providers/settings_providers.dart';
import '../../core/services/backup_service.dart';
import '../../core/services/file_io.dart';
import '../../core/services/notification_service.dart';
import '../../core/services/pwa_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/utils/formatters.dart';
import '../../shared/share/share_file.dart';
import '../../shared/widgets/action_sheet.dart';
import '../../shared/widgets/grouped_list.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../../shared/widgets/segmented_control.dart';
import '../history/providers/history_providers.dart';
import '../routines/providers/routine_providers.dart';
import '../workout/providers/rest_timer_provider.dart';
import '../workout/providers/workout_providers.dart';

String restLabel(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '$m:${s.toString().padLeft(2, '0')}';
}

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  void _snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleNotifications(
      BuildContext context, WidgetRef ref, bool value) async {
    if (value) {
      final granted = await WebNotificationService.requestPermission();
      if (!granted) {
        if (context.mounted) {
          _snack(context, 'El navegador ha denegado el permiso de avisos');
        }
        return;
      }
    }
    await ref.read(settingsProvider.notifier).setRestNotificationsEnabled(value);
  }

  Future<void> _exportSessions(BuildContext context, WidgetRef ref) async {
    try {
      final n = await ref.read(csvExportServiceProvider).exportSessions();
      if (context.mounted) _snack(context, '$n series exportadas');
    } catch (e) {
      if (context.mounted) _snack(context, 'No se pudo exportar: $e');
    }
  }

  Future<void> _exportBodyweight(BuildContext context, WidgetRef ref) async {
    try {
      final n = await ref.read(csvExportServiceProvider).exportBodyweight();
      if (context.mounted) _snack(context, '$n registros exportados');
    } catch (e) {
      if (context.mounted) _snack(context, 'No se pudo exportar: $e');
    }
  }

  Future<void> _generateDemo(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Generar datos de prueba',
      message:
          'Se añadirán 90 días de entrenamientos, 3 rutinas y registros de peso para ver la app con uso real.',
      confirmLabel: 'Generar',
    );
    if (!ok) return;
    final r = await ref.read(demoDataServiceProvider).generate(days: 90);
    if (context.mounted) {
      _snack(context,
          '${r.sessions} entrenamientos, ${r.routines} rutinas y ${r.bodyweightEntries} pesos añadidos');
    }
  }

  Future<void> _clearAll(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Borrar todos los datos',
      message:
          'Se eliminarán entrenamientos, rutinas, registros de peso, sueño y agua. El catálogo de ejercicios y los ajustes se conservan. No se puede deshacer.',
      confirmLabel: 'Borrar todo',
      destructive: true,
    );
    if (!ok) return;
    ref.read(restTimerProvider.notifier).skip();
    await ref.read(backupServiceProvider).clearAllData();
    ref.read(selectedDayProvider.notifier).state = null;
    ref.invalidate(routineByIdProvider);
    ref.invalidate(previousExerciseSetsProvider);
    if (context.mounted) _snack(context, 'Datos borrados');
  }

  Future<void> _removeDemo(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Quitar datos de prueba',
      message: 'Se borrarán solo los entrenamientos, rutinas y pesos generados de prueba. Tus datos reales no se tocan.',
      confirmLabel: 'Quitar',
      destructive: true,
    );
    if (!ok) return;
    final r = await ref.read(demoDataServiceProvider).removeDemoData();
    if (context.mounted) {
      _snack(context, '${r.sessions} entrenamientos de prueba quitados');
    }
  }

  Future<void> _exportBackup(BuildContext context, WidgetRef ref) async {
    final json = await ref.read(backupServiceProvider).exportJson();
    if (!context.mounted) return;
    final fileName = BackupService.fileNameFor(DateTime.now());
    final kb = (utf8.encode(json).length / 1024).ceil();
    await showGlassSheet<void>(
      context: context,
      builder: (sheetContext) => _BackupReadySheet(
        fileName: fileName,
        sizeKb: kb,
        onSave: () async {
          // Primero la hoja de compartir (en iPhone: Guardar en Archivos);
          // si el navegador no la tiene, descarga normal.
          final outcome = await shareTextFile(fileName: fileName, content: json);
          if (outcome == ShareOutcome.cancelled) return;
          if (outcome == ShareOutcome.unavailable) {
            await saveTextFile(fileName: fileName, content: json);
          }
          await ref.read(settingsProvider.notifier).recordBackupExported();
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
          if (context.mounted) _snack(context, 'Copia de seguridad guardada');
        },
      ),
    );
  }

  Future<void> _restoreBackup(BuildContext context, WidgetRef ref) async {
    // El selector de archivos tiene que abrirse dentro del propio toque.
    final content = await pickTextFile();
    if (content == null || !context.mounted) return;
    final service = ref.read(backupServiceProvider);
    final BackupSummary preview;
    try {
      preview = service.previewJson(content);
    } on BackupFormatException catch (e) {
      _snack(context, e.message);
      return;
    }
    final when = preview.exportedAt == null
        ? ''
        : ' de ${relativeDayLabel(preview.exportedAt!, DateTime.now()).toLowerCase()}';
    final ok = await confirmAction(
      context,
      title: 'Restaurar copia$when',
      message:
          'Contiene ${preview.sessions} entrenamientos, ${preview.routines} rutinas y '
          '${preview.bodyweightEntries} registros de peso. Sustituirá todos los datos '
          'y ajustes actuales.',
      confirmLabel: 'Restaurar',
      destructive: true,
    );
    if (!ok) return;
    try {
      ref.read(restTimerProvider.notifier).skip();
      final r = await service.importJson(content);
      ref.read(selectedDayProvider.notifier).state = null;
      ref.invalidate(routineByIdProvider);
      ref.invalidate(previousExerciseSetsProvider);
      if (context.mounted) {
        _snack(context,
            'Copia restaurada: ${r.sessions} entrenamientos, ${r.routines} rutinas y ${r.bodyweightEntries} pesos');
      }
    } on BackupFormatException catch (e) {
      if (context.mounted) _snack(context, e.message);
    } catch (e) {
      if (context.mounted) _snack(context, 'No se pudo restaurar: $e');
    }
  }

  void _pickScreenAwake(BuildContext context, WidgetRef ref) {
    final current = ref.read(settingsProvider).screenAwake;
    final notifier = ref.read(settingsProvider.notifier);
    const subtitles = {
      ScreenAwakeMode.rest: 'Mientras corre la cuenta atrás',
      ScreenAwakeMode.workout: 'Desde que empiezas hasta que terminas; gasta más batería',
      ScreenAwakeMode.off: 'Se apaga cuando lo diga el iPhone',
    };
    showActionSheet(
      context,
      title: 'Pantalla encendida',
      actions: [
        for (final mode in const [
          ScreenAwakeMode.rest,
          ScreenAwakeMode.workout,
          ScreenAwakeMode.off,
        ])
          SheetAction(
            label: mode.label,
            subtitle: subtitles[mode],
            icon: mode == current ? Icons.check_rounded : null,
            onSelected: () => notifier.setScreenAwake(mode),
          ),
      ],
    );
  }

  void _offlineInfo(BuildContext context, OfflineState state) {
    final body = switch (state) {
      OfflineState.ready =>
        'La app está guardada en este dispositivo: se abre aunque no haya '
            'cobertura en el gimnasio. Con conexión, al abrirla se pone al día '
            'sola.',
      OfflineState.preparing =>
        'Se guarda la primera vez que abres la app con conexión; tarda unos '
            'segundos. Ábrela con cobertura y vuelve a mirar aquí.',
      OfflineState.unsupported =>
        'Este navegador no permite guardar la app para usarla sin conexión. '
            'En iPhone, ábrela desde Safari y añádela a la pantalla de inicio.',
    };
    showGlassSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Uso sin conexión', style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(body,
                  style: Theme.of(sheetContext)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: AppColors.label2)),
            ],
          ),
        ),
      ),
    );
  }

  void _storageInfo(BuildContext context, StorageStatus? status) {
    final String body;
    if (status == null) {
      body = 'Comprobando dónde se guardan tus datos…';
    } else if (status.isVolatile) {
      body = 'Este navegador no está guardando los datos (¿modo privado?). '
          'Todo se perderá al cerrar la app. Exporta una copia ahora.';
    } else if (status.isPersisted == true) {
      body = 'Tus datos están en ${status.implementationLabel.toLowerCase()} y '
          'el navegador no los borrará automáticamente. Aun así, guarda una '
          'copia de vez en cuando por si cambias de móvil.';
    } else {
      body = 'Tus datos están en ${status.implementationLabel.toLowerCase()}, '
          'pero el sistema podría borrarlos si se queda sin espacio o si '
          'quitas la app de la pantalla de inicio. Exporta copias a menudo.';
    }
    showGlassSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Almacenamiento', style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(body,
                  style: Theme.of(sheetContext)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: AppColors.label2)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final overrides = settings.exerciseRestSeconds;
    final storage = ref.watch(storageStatusProvider).valueOrNull;
    final hasDemo = ref.watch(hasDemoDataProvider).valueOrNull ?? false;
    final offline = PwaService.offlineState;

    return LargeTitlePage(
      showBack: true,
      title: 'Ajustes',
      slivers: [
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Entrenamiento',
            children: [
              _RestRow(
                seconds: settings.defaultRestSeconds,
                onChanged: notifier.setDefaultRestSeconds,
              ),
              GroupedTile(
                icon: Icons.notifications_rounded,
                iconColor: AppColors.red,
                title: 'Aviso al terminar el descanso',
                subtitle: WebNotificationService.isSupported
                    ? 'Notificación si la app está en segundo plano'
                    : 'No disponible en este navegador',
                trailing: Switch.adaptive(
                  value: settings.restNotificationsEnabled,
                  activeTrackColor: AppColors.green,
                  onChanged: WebNotificationService.isSupported
                      ? (v) => _toggleNotifications(context, ref, v)
                      : null,
                ),
              ),
              GroupedTile(
                icon: Icons.light_mode_rounded,
                iconColor: AppColors.orange,
                title: 'Pantalla encendida',
                subtitle: PwaService.canKeepScreenOn
                    ? settings.screenAwake.label
                    : 'No disponible en este navegador',
                onTap: () => _pickScreenAwake(context, ref),
              ),
              if (overrides.isNotEmpty)
                GroupedTile(
                  icon: Icons.tune_rounded,
                  iconColor: AppColors.gray,
                  title: 'Descansos por ejercicio',
                  value: '${overrides.length}',
                  onTap: () => _showOverrides(context),
                ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Unidades',
            footer: 'Los pesos se guardan siempre en kilos; cambiar la unidad solo cambia cómo se muestran e introducen.',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SegmentedControl<WeightUnit>(
                  segments: const {
                    WeightUnit.kg: 'Kilogramos',
                    WeightUnit.lbs: 'Libras',
                  },
                  selected: settings.weightUnit,
                  onChanged: notifier.setWeightUnit,
                ),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Apariencia',
            footer: settings.appearanceMode == AppearanceMode.mono
                ? 'Blanco sobre negro. El color queda para los datos: récords, salud y músculos.'
                : 'Usa un color de acento en botones y gráficos.',
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: _ThemeOption(
                        label: 'Monocromo',
                        accent: AppColors.label,
                        onAccent: AppColors.background,
                        selected: settings.appearanceMode == AppearanceMode.mono,
                        onTap: () => notifier.setAppearanceMode(AppearanceMode.mono),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ThemeOption(
                        label: 'Color',
                        accent: AppTheme.systemAccentNamed(settings.accentColor.name),
                        onAccent: Colors.white,
                        selected: settings.appearanceMode == AppearanceMode.color,
                        onTap: () => notifier.setAppearanceMode(AppearanceMode.color),
                      ),
                    ),
                  ],
                ),
              ),
              if (settings.appearanceMode == AppearanceMode.color)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final a in AccentColor.values)
                        _Swatch(
                          color: AppTheme.systemAccentNamed(a.name),
                          label: a.label,
                          selected: settings.accentColor == a,
                          onTap: () => notifier.setAccentColor(a),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Accesibilidad',
            footer: 'Safari no comunica a las apps web estos ajustes de iOS, así que se activan aquí. «Reducir movimiento» de iOS sí se respeta automáticamente.',
            children: [
              GroupedTile(
                icon: Icons.blur_off_rounded,
                iconColor: AppColors.blue,
                title: 'Reducir transparencia',
                subtitle: 'Cambia el cristal por superficies opacas',
                trailing: Switch.adaptive(
                  value: settings.reduceTransparency,
                  activeTrackColor: AppColors.green,
                  onChanged: notifier.setReduceTransparency,
                ),
              ),
              GroupedTile(
                icon: Icons.contrast_rounded,
                iconColor: AppColors.gray,
                title: 'Aumentar contraste',
                subtitle: 'Texto secundario y bordes más visibles',
                trailing: Switch.adaptive(
                  value: settings.increaseContrast,
                  activeTrackColor: AppColors.green,
                  onChanged: notifier.setIncreaseContrast,
                ),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Copia de seguridad',
            footer: 'Tus datos solo están en este dispositivo. Guarda una copia en Archivos o iCloud Drive de vez en cuando.',
            children: [
              GroupedTile(
                icon: Icons.ios_share_rounded,
                iconColor: AppColors.blue,
                title: 'Exportar copia',
                subtitle: settings.lastBackupAt == null
                    ? 'Nunca has hecho una copia'
                    : 'Última: ${relativeDayLabel(settings.lastBackupAt!, DateTime.now()).toLowerCase()}',
                onTap: () => _exportBackup(context, ref),
              ),
              GroupedTile(
                icon: Icons.settings_backup_restore_rounded,
                iconColor: AppColors.green,
                title: 'Restaurar copia',
                subtitle: 'Sustituye los datos actuales',
                onTap: () => _restoreBackup(context, ref),
              ),
              GroupedTile(
                icon: storage?.isAtRisk == true
                    ? Icons.warning_amber_rounded
                    : Icons.lock_rounded,
                iconColor: storage?.isAtRisk == true ? AppColors.orange : AppColors.gray,
                title: 'Almacenamiento',
                value: storage == null
                    ? '…'
                    : storage.isVolatile
                        ? 'Temporal'
                        : storage.isPersisted == true
                            ? 'Protegido'
                            : storage.isPersisted == false
                                ? 'Sin proteger'
                                : 'Local',
                onTap: () => _storageInfo(context, storage),
              ),
              GroupedTile(
                icon: offline == OfflineState.ready
                    ? Icons.download_done_rounded
                    : Icons.wifi_off_rounded,
                iconColor:
                    offline == OfflineState.ready ? AppColors.green : AppColors.gray,
                title: 'Uso sin conexión',
                value: switch (offline) {
                  OfflineState.ready => 'Listo',
                  OfflineState.preparing => 'Preparando',
                  OfflineState.unsupported => 'No disponible',
                },
                onTap: () => _offlineInfo(context, offline),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Exportar',
            children: [
              GroupedTile(
                icon: Icons.table_chart_rounded,
                iconColor: AppColors.green,
                title: 'Entrenamientos (CSV)',
                subtitle: 'Todas las series, para Excel o Numbers',
                onTap: () => _exportSessions(context, ref),
              ),
              GroupedTile(
                icon: Icons.monitor_weight_rounded,
                iconColor: AppColors.purple,
                title: 'Peso corporal (CSV)',
                onTap: () => _exportBodyweight(context, ref),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            header: 'Datos de prueba',
            children: [
              GroupedTile(
                icon: Icons.auto_awesome_rounded,
                iconColor: AppColors.indigo,
                title: 'Generar datos de prueba',
                subtitle: '90 días de entrenamientos, rutinas y peso',
                onTap: () => _generateDemo(context, ref),
              ),
              if (hasDemo)
                GroupedTile(
                  icon: Icons.layers_clear_rounded,
                  iconColor: AppColors.gray,
                  title: 'Quitar datos de prueba',
                  subtitle: 'Conserva tus datos reales',
                  onTap: () => _removeDemo(context, ref),
                ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: GroupedSection(
            children: [
              GroupedTile(
                icon: Icons.delete_rounded,
                title: 'Borrar todos los datos',
                destructive: true,
                onTap: () => _clearAll(context, ref),
              ),
            ],
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 28),
            child: Text(
              'Gym Tracker · tus datos se guardan en este dispositivo',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.label3,
                  ),
            ),
          ),
        ),
      ],
    );
  }

  void _showOverrides(BuildContext context) {
    showGlassSheet<void>(
      context: context,
      builder: (_) => const _OverridesSheet(),
    );
  }
}

class _RestRow extends StatelessWidget {
  const _RestRow({required this.seconds, required this.onChanged});

  final int seconds;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.orange,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.timer_rounded, size: 18, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text('Descanso por defecto', style: text.bodyLarge)),
              Text(restLabel(seconds),
                  style: text.bodyLarge?.tabular.copyWith(color: AppColors.label2)),
            ],
          ),
          Slider(
            value: seconds.toDouble().clamp(30, 300),
            min: 30,
            max: 300,
            divisions: (300 - 30) ~/ 15,
            label: restLabel(seconds),
            onChanged: (v) => onChanged(v.round()),
          ),
        ],
      ),
    );
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.accent,
    required this.onAccent,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color accent;
  final Color onAccent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return GlassPress(
      onTap: onTap,
      pressedScale: 1.03,
      semanticLabel: label,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 92,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? accent : AppColors.separator,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppColors.label2,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 70,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppColors.label4,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const Spacer(),
                Container(
                  height: 22,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  alignment: Alignment.center,
                  child: Container(
                    width: 30,
                    height: 4,
                    decoration: BoxDecoration(
                      color: onAccent.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 18,
                color: selected ? accent : AppColors.label3,
              ),
              const SizedBox(width: 6),
              Text(label, style: text.bodyMedium),
            ],
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final Color color;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassPress(
      onTap: onTap,
      pressedScale: 1.12,
      semanticLabel: label,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? color : Colors.transparent,
            width: 2,
          ),
        ),
        padding: const EdgeInsets.all(3),
        child: Container(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: selected
              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
              : null,
        ),
      ),
    );
  }
}

class _OverridesSheet extends ConsumerWidget {
  const _OverridesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overrides = ref.watch(settingsProvider).exerciseRestSeconds;
    final exercises = ref.watch(exercisesProvider).valueOrNull ?? const <ExerciseRow>[];
    final names = {for (final e in exercises) e.id: e.name};
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Descansos por ejercicio', style: text.titleMedium),
            const SizedBox(height: 4),
            Text('Se usan en lugar del descanso por defecto.', style: text.bodySmall),
            const SizedBox(height: 12),
            for (final e in overrides.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(names[e.key] ?? 'Ejercicio', style: text.bodyLarge),
                    ),
                    Text(restLabel(e.value),
                        style: text.bodyLarge?.tabular.copyWith(color: AppColors.label2)),
                    const SizedBox(width: 8),
                    GlassIconButton(
                      icon: Icons.close_rounded,
                      label: 'Quitar',
                      size: 32,
                      iconSize: 16,
                      onPressed: () => ref
                          .read(settingsProvider.notifier)
                          .setExerciseRestSeconds(e.key, null),
                    ),
                  ],
                ),
              ),
            if (overrides.isEmpty)
              Text('No hay descansos personalizados.', style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _BackupReadySheet extends StatefulWidget {
  const _BackupReadySheet({
    required this.fileName,
    required this.sizeKb,
    required this.onSave,
  });

  final String fileName;
  final int sizeKb;
  final Future<void> Function() onSave;

  @override
  State<_BackupReadySheet> createState() => _BackupReadySheetState();
}

class _BackupReadySheetState extends State<_BackupReadySheet> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.blue.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.inventory_2_rounded, size: 28, color: AppColors.blue),
            ),
            const SizedBox(height: 16),
            Text('Copia preparada', style: text.titleLarge),
            const SizedBox(height: 4),
            Text('${widget.fileName} · ${widget.sizeKb} KB', style: text.labelMedium),
            const SizedBox(height: 10),
            Text(
              'Guárdala en Archivos o en iCloud Drive. Para recuperarla: Ajustes › Restaurar copia.',
              style: text.bodyMedium?.copyWith(color: AppColors.label2),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await widget.onSave();
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
              icon: const Icon(Icons.ios_share_rounded, size: 20),
              label: const Text('Guardar o compartir'),
            ),
          ],
        ),
      ),
    );
  }
}
