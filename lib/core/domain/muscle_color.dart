import 'package:flutter/material.dart';

import '../app_theme.dart';
import 'muscle_group.dart';

/// Regiones de entrenamiento: cada una tiene un único color de sistema,
/// en lugar de un tono distinto por músculo.
enum MuscleRegion {
  push('Empuje', AppColors.orange),
  pull('Tirón', AppColors.blue),
  legs('Piernas', AppColors.green),
  core('Core', AppColors.purple),
  other('Otros', AppColors.gray);

  const MuscleRegion(this.label, this.color);
  final String label;
  final Color color;
}

extension MuscleColorX on MuscleGroup {
  MuscleRegion get region {
    switch (this) {
      case MuscleGroup.chest:
      case MuscleGroup.frontDelts:
      case MuscleGroup.sideDelts:
      case MuscleGroup.triceps:
        return MuscleRegion.push;
      case MuscleGroup.upperBack:
      case MuscleGroup.lats:
      case MuscleGroup.traps:
      case MuscleGroup.rearDelts:
      case MuscleGroup.biceps:
      case MuscleGroup.forearms:
        return MuscleRegion.pull;
      case MuscleGroup.glutes:
      case MuscleGroup.quads:
      case MuscleGroup.hamstrings:
      case MuscleGroup.calves:
      case MuscleGroup.adductors:
      case MuscleGroup.abductors:
        return MuscleRegion.legs;
      case MuscleGroup.abs:
      case MuscleGroup.obliques:
      case MuscleGroup.lowerBack:
        return MuscleRegion.core;
      case MuscleGroup.neck:
        return MuscleRegion.other;
    }
  }

  /// Color del músculo: el de su región.
  Color get brandColor => region.color;
}
