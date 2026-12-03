import 'dart:async';

import 'package:flutter/material.dart';

/// Cronómetro que se actualiza cada segundo ("12:34" o "1:02:03").
class ElapsedTimer extends StatefulWidget {
  const ElapsedTimer({
    super.key,
    required this.startedAt,
    this.style,
  });

  final DateTime startedAt;
  final TextStyle? style;

  static String format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (h > 0) return '$h:$m:$s';
    return '$m:$s';
  }

  @override
  State<ElapsedTimer> createState() => _ElapsedTimerState();
}

class _ElapsedTimerState extends State<ElapsedTimer> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = DateTime.now().difference(widget.startedAt);
    final safe = elapsed.isNegative ? Duration.zero : elapsed;
    return Text(ElapsedTimer.format(safe), style: widget.style);
  }
}
