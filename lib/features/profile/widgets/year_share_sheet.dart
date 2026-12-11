import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/app_theme.dart';
import '../../../core/domain/year_review.dart';
import '../../../core/services/file_io.dart';
import '../../../core/services/settings_service.dart';
import '../../../core/utils/weight_format.dart';
import '../../../shared/date_labels.dart';
import '../../../shared/share/share_file.dart';
import '../../../shared/widgets/app_logo.dart';
import '../../../shared/widgets/liquid_glass.dart';
import '../year_review_screen.dart';

/// Hoja con la tarjeta del año lista para compartir como imagen.
Future<void> showYearShareSheet(
  BuildContext context, {
  required YearReview review,
  required WeightUnit unit,
  required DateTime now,
}) {
  return showGlassSheet<void>(
    context: context,
    builder: (_) => _YearShareSheet(review: review, unit: unit, now: now),
  );
}

class _YearShareSheet extends StatefulWidget {
  const _YearShareSheet({
    required this.review,
    required this.unit,
    required this.now,
  });

  final YearReview review;
  final WeightUnit unit;
  final DateTime now;

  @override
  State<_YearShareSheet> createState() => _YearShareSheetState();
}

class _YearShareSheetState extends State<_YearShareSheet> {
  final _boundary = GlobalKey();
  Uint8List? _png;
  String? _status;

  @override
  void initState() {
    super.initState();
    // La imagen se prepara ya: Safari solo deja compartir durante el toque,
    // sin esperas.
    WidgetsBinding.instance.addPostFrameCallback((_) => _render());
  }

  Future<void> _render() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null || !mounted) return;
    final image = await boundary.toImage(
      pixelRatio: YearShareCard.exportWidth / YearShareCard.width,
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (!mounted || data == null) return;
    setState(() => _png = data.buffer.asUint8List());
  }

  Future<void> _share() async {
    final png = _png;
    if (png == null) return;
    final name = 'gym-tracker-${widget.review.year}.png';
    final outcome = await shareBinaryFile(
      fileName: name,
      bytes: png,
      mimeType: 'image/png',
    );
    if (outcome != ShareOutcome.unavailable) return;
    // Sin hoja de compartir (navegador de escritorio): se descarga.
    await saveBinaryFile(fileName: name, bytes: png, mimeType: 'image/png');
    if (mounted) setState(() => _status = 'Imagen descargada');
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Compartir tu ${widget.review.year}', style: text.titleMedium),
            const SizedBox(height: 14),
            SizedBox(
              width: 272,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: FittedBox(
                  child: RepaintBoundary(
                    key: _boundary,
                    child: YearShareCard(
                      review: widget.review,
                      unit: widget.unit,
                      now: widget.now,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: GlassButton(
                label: _png == null ? 'Preparando imagen…' : 'Compartir imagen',
                icon: Icons.ios_share_rounded,
                prominent: true,
                onPressed: _png == null ? null : _share,
              ),
            ),
            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(_status!, style: text.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// Tarjeta del año (4:5). Se dibuja a [width] × [height] puntos y se
/// exporta a [exportWidth] píxeles de ancho.
class YearShareCard extends StatelessWidget {
  const YearShareCard({
    super.key,
    required this.review,
    required this.unit,
    required this.now,
  });

  final YearReview review;
  final WeightUnit unit;
  final DateTime now;

  static const width = 320.0;
  static const height = 400.0;
  static const exportWidth = 1080.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = review;
    final top = r.exercises.isEmpty ? null : r.exercises.first;
    TextStyle? style(TextStyle? base, double size, {Color? color, FontWeight? weight}) =>
        base?.copyWith(fontSize: size, color: color, fontWeight: weight, height: 1.1);

    Widget tile(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: const Color(0x14FFFFFF),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: style(text.titleLarge, 22, weight: FontWeight.w700)?.tabular),
                const SizedBox(height: 3),
                Text(label, style: style(text.labelMedium, 11.5, color: const Color(0x99EBEBF5))),
              ],
            ),
          ),
        );

    final until = r.isComplete
        ? '${r.year}'
        : '1 ene – ${now.day} ${monthName(now.month).substring(0, 3)} ${r.year}';

    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF232326), Color(0xFF050505)],
          ),
        ),
        child: Stack(
          children: [
            // Brillo cálido arriba a la derecha.
            Positioned(
              top: -120,
              right: -100,
              child: Container(
                width: 300,
                height: 300,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [Color(0x40FF9F0A), Color(0x00FF9F0A)],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const AppMark(size: 24),
                      const SizedBox(width: 8),
                      Text('Gym Tracker', style: style(text.labelLarge, 13, weight: FontWeight.w600)),
                      const Spacer(),
                      Text(until, style: style(text.labelMedium, 11.5, color: const Color(0x99EBEBF5))),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'MI ${r.year} EN EL GIMNASIO',
                    style: style(text.labelSmall, 11, color: const Color(0x99EBEBF5), weight: FontWeight.w600)
                        ?.copyWith(letterSpacing: 1.1),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    thousands(r.workouts),
                    style: style(text.displayLarge, 78, weight: FontWeight.w800)?.copyWith(height: 1),
                  ),
                  Text(
                    r.workouts == 1 ? 'entrenamiento' : 'entrenamientos',
                    style: style(text.titleMedium, 17, color: const Color(0xCCEBEBF5)),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      tile(hoursLabel(r.timeTrained), 'entrenando'),
                      const SizedBox(width: 8),
                      tile(formatVolumeInUnit(r.volumeKg, unit), 'levantados'),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      tile(thousands(r.prs), r.prs == 1 ? 'récord personal' : 'récords personales'),
                      const SizedBox(width: 8),
                      tile(
                        thousands(r.bestStreak),
                        r.bestStreak == 1 ? 'semana de racha' : 'semanas seguidas',
                      ),
                    ],
                  ),
                  if (top != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(Icons.fitness_center_rounded, size: 14, color: AppColors.orange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Lo que más hice: ${top.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style(text.bodyMedium, 12.5, color: const Color(0xCCEBEBF5)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
