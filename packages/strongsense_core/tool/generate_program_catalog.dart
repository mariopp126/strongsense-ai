import 'dart:convert';
import 'dart:io';

import 'package:strongsense_core/strongsense_core.dart';

/// Writes the shared program catalog fixture used by the Dart tests and the
/// Python coach server contract tests.
///
/// Run from `packages/strongsense_core`:
///   dart run tool/generate_program_catalog.dart
void main() {
  final payload = <String, Object?>{
    'version': ExerciseCatalog.version,
    'exercises': <Object?>[
      for (final exercise in ExerciseCatalog.all)
        <String, Object?>{
          'id': exercise.id,
          'name': exercise.name,
          'nameEs': exercise.nameEs,
          'primaryMuscle': exercise.primaryMuscle.wire,
          'secondaryMuscles': exercise.secondaryMuscles
              .map((muscle) => muscle.wire)
              .toList(growable: false),
          'equipment': exercise.equipment
              .map((equipment) => equipment.wire)
              .toList(growable: false),
          'isCompound': exercise.isCompound,
          'isBodyweight': exercise.isBodyweight,
          'defaultLoadKg': exercise.defaultLoadKg,
        },
    ],
    'archetypes': <Object?>[
      for (final archetype in ProgramArchetypes.all)
        <String, Object?>{
          'id': archetype.id,
          'name': archetype.name,
          'goals': archetype.goals
              .map((goal) => goal.wire)
              .toList(growable: false),
          'minDays': archetype.minDays,
          'maxDays': archetype.maxDays,
          'templateId': archetype.templateId,
        },
    ],
  };

  final file = File('../../docs/contract/program-catalog.json');
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
  );
  stdout.writeln('Wrote ${file.path}');
}
