import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../shared/widgets/large_title_page.dart';
import '../../shared/widgets/skeleton.dart';
import 'active_session_view.dart';
import 'providers/workout_providers.dart';
import 'today_view.dart';

/// Pestaña Hoy: lo que toca entrenar o, con un entreno abierto, el
/// entreno en curso.
class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(bootstrapProvider);
    return bootstrap.when(
      loading: () => const _WorkoutSkeleton(),
      error: (error, _) => LargeTitlePage(
        title: 'Hoy',
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.page),
              child: Text('No se pudo abrir la base de datos.\n$error'),
            ),
          ),
        ],
      ),
      data: (_) {
        final session = ref.watch(activeSessionProvider);
        return session.when(
          loading: () => const _WorkoutSkeleton(),
          error: (error, _) => const _WorkoutSkeleton(),
          data: (s) =>
              s == null ? const TodayView() : ActiveSessionView(session: s),
        );
      },
    );
  }
}

class _WorkoutSkeleton extends StatelessWidget {
  const _WorkoutSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LargeTitlePage(
      title: 'Hoy',
      slivers: [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: AppSpace.page),
          sliver: SliverToBoxAdapter(
            child: Column(
              children: [
                SizedBox(height: 8),
                SkeletonCard(height: 260),
                SizedBox(height: 24),
                SkeletonCard(height: 90),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
