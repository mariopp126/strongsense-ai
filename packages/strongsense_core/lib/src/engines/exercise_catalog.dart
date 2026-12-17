import '../models/enums.dart';

/// One canonical exercise the generator and the coach server may reference.
///
/// Ids are stable wire values: they are persisted in programs and sessions, sent
/// to the coach server and returned in AI proposals. Never rename an id.
class ExerciseDefinition {
  const ExerciseDefinition({
    required this.id,
    required this.name,
    required this.nameEs,
    required this.primaryMuscle,
    required this.equipment,
    this.secondaryMuscles = const <MuscleGroup>[],
    this.isCompound = false,
    this.isBodyweight = false,
    this.defaultLoadKg,
  });

  final String id;
  final String name;
  final String nameEs;
  final MuscleGroup primaryMuscle;
  final List<MuscleGroup> secondaryMuscles;

  /// Equipment modes that can perform the exercise. A full gym always can.
  final Set<EquipmentAccess> equipment;
  final bool isCompound;
  final bool isBodyweight;

  /// Conservative starting load for accessories and non-barbell mains.
  final double? defaultLoadKg;

  String nameFor(String locale) => locale.startsWith('es') ? nameEs : name;

  bool availableFor(EquipmentAccess access) => equipment.contains(access);

  bool involves(MuscleGroup muscle) =>
      primaryMuscle == muscle || secondaryMuscles.contains(muscle);
}

const Set<EquipmentAccess> _barbell = <EquipmentAccess>{
  EquipmentAccess.fullGym,
  EquipmentAccess.barbellOnly,
};
const Set<EquipmentAccess> _dumbbell = <EquipmentAccess>{
  EquipmentAccess.fullGym,
  EquipmentAccess.homeBasics,
};
const Set<EquipmentAccess> _bodyweight = <EquipmentAccess>{
  EquipmentAccess.fullGym,
  EquipmentAccess.homeBasics,
};
const Set<EquipmentAccess> _machine = <EquipmentAccess>{
  EquipmentAccess.fullGym,
};

/// Shared, versioned exercise catalog.
///
/// The same ids are mirrored by `docs/contract/program-catalog.json` and by the
/// Python coach server's program validator, so an unknown id can never reach the
/// training math.
abstract final class ExerciseCatalog {
  static const int version = 1;

  static const List<ExerciseDefinition> all = <ExerciseDefinition>[
    // Main barbell lifts.
    ExerciseDefinition(
      id: 'ex-squat',
      name: 'Squat',
      nameEs: 'Sentadilla',
      primaryMuscle: MuscleGroup.quads,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes, MuscleGroup.core],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 75,
    ),
    ExerciseDefinition(
      id: 'ex-bench',
      name: 'Bench Press',
      nameEs: 'Press de banca',
      primaryMuscle: MuscleGroup.chest,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.shoulders, MuscleGroup.arms],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 75,
    ),
    ExerciseDefinition(
      id: 'ex-deadlift',
      name: 'Conventional Deadlift',
      nameEs: 'Peso muerto convencional',
      primaryMuscle: MuscleGroup.hamstrings,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.back, MuscleGroup.glutes],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 80,
    ),
    ExerciseDefinition(
      id: 'ex-ohp',
      name: 'Overhead Press',
      nameEs: 'Press militar',
      primaryMuscle: MuscleGroup.shoulders,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms, MuscleGroup.core],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 40,
    ),
    // Barbell variations and accessories.
    ExerciseDefinition(
      id: 'ex-front-squat',
      name: 'Front Squat',
      nameEs: 'Sentadilla frontal',
      primaryMuscle: MuscleGroup.quads,
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 50,
    ),
    ExerciseDefinition(
      id: 'ex-rdl',
      name: 'Romanian Deadlift',
      nameEs: 'Peso muerto rumano',
      primaryMuscle: MuscleGroup.hamstrings,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 60,
    ),
    ExerciseDefinition(
      id: 'ex-close-grip-bench',
      name: 'Close-Grip Bench Press',
      nameEs: 'Press de banca agarre cerrado',
      primaryMuscle: MuscleGroup.chest,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 50,
    ),
    ExerciseDefinition(
      id: 'ex-barbell-row',
      name: 'Barbell Row',
      nameEs: 'Remo con barra',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _barbell,
      isCompound: true,
      defaultLoadKg: 50,
    ),
    ExerciseDefinition(
      id: 'ex-good-morning',
      name: 'Good Morning',
      nameEs: 'Buenos días',
      primaryMuscle: MuscleGroup.hamstrings,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.back],
      equipment: _barbell,
      defaultLoadKg: 40,
    ),
    ExerciseDefinition(
      id: 'ex-barbell-curl',
      name: 'Barbell Curl',
      nameEs: 'Curl con barra',
      primaryMuscle: MuscleGroup.arms,
      equipment: _barbell,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-pause-squat',
      name: 'Pause Squats',
      nameEs: 'Sentadillas con pausa',
      primaryMuscle: MuscleGroup.quads,
      equipment: _barbell,
      defaultLoadKg: 60,
    ),
    ExerciseDefinition(
      id: 'ex-spoto',
      name: 'Spoto Press',
      nameEs: 'Press Spoto',
      primaryMuscle: MuscleGroup.chest,
      equipment: _barbell,
      defaultLoadKg: 55,
    ),
    // Dumbbell and bodyweight exercises (full gym + home basics).
    ExerciseDefinition(
      id: 'ex-db-bench-press',
      name: 'Dumbbell Bench Press',
      nameEs: 'Press de banca con mancuernas',
      primaryMuscle: MuscleGroup.chest,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.shoulders, MuscleGroup.arms],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-incline-db-press',
      name: 'Incline DB Press',
      nameEs: 'Press inclinado con mancuernas',
      primaryMuscle: MuscleGroup.chest,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.shoulders],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-db-shoulder-press',
      name: 'Seated DB Shoulder Press',
      nameEs: 'Press militar sentado con mancuernas',
      primaryMuscle: MuscleGroup.shoulders,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 15,
    ),
    ExerciseDefinition(
      id: 'ex-db-lateral-raise',
      name: 'Dumbbell Lateral Raises',
      nameEs: 'Elevaciones laterales con mancuernas',
      primaryMuscle: MuscleGroup.shoulders,
      equipment: _dumbbell,
      defaultLoadKg: 7.5,
    ),
    ExerciseDefinition(
      id: 'ex-db-row',
      name: 'One-Arm Dumbbell Row',
      nameEs: 'Remo con mancuerna',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-db-curl',
      name: 'Dumbbell Bicep Curls',
      nameEs: 'Curl de bíceps con mancuernas',
      primaryMuscle: MuscleGroup.arms,
      equipment: _dumbbell,
      defaultLoadKg: 10,
    ),
    ExerciseDefinition(
      id: 'ex-db-rdl',
      name: 'Dumbbell Romanian Deadlift',
      nameEs: 'Peso muerto rumano con mancuernas',
      primaryMuscle: MuscleGroup.hamstrings,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-goblet-squat',
      name: 'Goblet Squats',
      nameEs: 'Sentadilla goblet',
      primaryMuscle: MuscleGroup.quads,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes],
      equipment: _dumbbell,
      isCompound: true,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-bulgarian-split-squat',
      name: 'Bulgarian Split Squat',
      nameEs: 'Sentadilla búlgara',
      primaryMuscle: MuscleGroup.quads,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes],
      equipment: _dumbbell,
      defaultLoadKg: 10,
    ),
    ExerciseDefinition(
      id: 'ex-farmers-carry',
      name: "Farmer's Carry",
      nameEs: 'Paseo del granjero',
      primaryMuscle: MuscleGroup.core,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.back],
      equipment: _dumbbell,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-push-up',
      name: 'Push-Ups',
      nameEs: 'Flexiones',
      primaryMuscle: MuscleGroup.chest,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.shoulders, MuscleGroup.arms],
      equipment: _bodyweight,
      isCompound: true,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-inverted-row',
      name: 'Inverted Row',
      nameEs: 'Remo invertido',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _bodyweight,
      isCompound: true,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-pull-up',
      name: 'Pull-Ups',
      nameEs: 'Dominadas',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _bodyweight,
      isCompound: true,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-glute-bridge',
      name: 'Glute Bridge',
      nameEs: 'Puente de glúteos',
      primaryMuscle: MuscleGroup.glutes,
      equipment: _bodyweight,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-plank',
      name: 'Plank',
      nameEs: 'Plancha',
      primaryMuscle: MuscleGroup.core,
      equipment: _bodyweight,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-hanging-leg-raise',
      name: 'Hanging Leg Raise',
      nameEs: 'Elevación de piernas colgado',
      primaryMuscle: MuscleGroup.core,
      equipment: _bodyweight,
      isBodyweight: true,
    ),
    ExerciseDefinition(
      id: 'ex-back-extension',
      name: 'Back Extension',
      nameEs: 'Extensión lumbar',
      primaryMuscle: MuscleGroup.hamstrings,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.glutes],
      equipment: _bodyweight,
      isBodyweight: true,
    ),
    // Machines and cables (full gym only).
    ExerciseDefinition(
      id: 'ex-leg-press',
      name: 'Leg Press',
      nameEs: 'Prensa de piernas',
      primaryMuscle: MuscleGroup.quads,
      equipment: _machine,
      isCompound: true,
      defaultLoadKg: 90,
    ),
    ExerciseDefinition(
      id: 'ex-leg-extension',
      name: 'Leg Extensions',
      nameEs: 'Extensiones de cuádriceps',
      primaryMuscle: MuscleGroup.quads,
      equipment: _machine,
      defaultLoadKg: 30,
    ),
    ExerciseDefinition(
      id: 'ex-hamstring-curl',
      name: 'Hamstring Curls',
      nameEs: 'Curl femoral',
      primaryMuscle: MuscleGroup.hamstrings,
      equipment: _machine,
      defaultLoadKg: 30,
    ),
    ExerciseDefinition(
      id: 'ex-calf-raise',
      name: 'Calf Raises',
      nameEs: 'Elevación de gemelos',
      primaryMuscle: MuscleGroup.calves,
      equipment: _machine,
      defaultLoadKg: 40,
    ),
    ExerciseDefinition(
      id: 'ex-lat-pulldown',
      name: 'Lat Pulldowns',
      nameEs: 'Jalón al pecho',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _machine,
      isCompound: true,
      defaultLoadKg: 40,
    ),
    ExerciseDefinition(
      id: 'ex-chest-supported-row',
      name: 'Chest-Supported Rows',
      nameEs: 'Remo con apoyo en pecho',
      primaryMuscle: MuscleGroup.back,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.arms],
      equipment: _machine,
      isCompound: true,
      defaultLoadKg: 40,
    ),
    ExerciseDefinition(
      id: 'ex-cable-lateral-raise',
      name: 'Cable Lateral Raises',
      nameEs: 'Elevaciones laterales en polea',
      primaryMuscle: MuscleGroup.shoulders,
      equipment: _machine,
      defaultLoadKg: 7.5,
    ),
    ExerciseDefinition(
      id: 'ex-triceps-pushdown',
      name: 'Triceps Rope Pushdowns',
      nameEs: 'Extensiones de tríceps en polea',
      primaryMuscle: MuscleGroup.arms,
      equipment: _machine,
      defaultLoadKg: 20,
    ),
    ExerciseDefinition(
      id: 'ex-face-pull',
      name: 'Face Pulls',
      nameEs: 'Face pulls',
      primaryMuscle: MuscleGroup.shoulders,
      secondaryMuscles: <MuscleGroup>[MuscleGroup.back],
      equipment: _machine,
      defaultLoadKg: 15,
    ),
    ExerciseDefinition(
      id: 'ex-ab-wheel',
      name: 'Ab Wheel',
      nameEs: 'Rueda abdominal',
      primaryMuscle: MuscleGroup.core,
      equipment: _machine,
      isBodyweight: true,
    ),
  ];

  static final Map<String, ExerciseDefinition> _byId =
      <String, ExerciseDefinition>{
        for (final definition in all) definition.id: definition,
      };

  static ExerciseDefinition? byId(String id) => _byId[id];

  /// Resolve a program exercise id, which may be a generated id that embeds a
  /// catalog id (`gen-ex-2-1-ex-squat`).
  static ExerciseDefinition? forProgramExerciseId(String programExerciseId) {
    final direct = _byId[programExerciseId];
    if (direct != null) {
      return direct;
    }
    for (final definition in all) {
      if (programExerciseId.endsWith('-${definition.id}')) {
        return definition;
      }
    }
    return null;
  }

  static bool isAvailable(String exerciseId, EquipmentAccess equipment) {
    final definition = byId(exerciseId);
    return definition != null && definition.availableFor(equipment);
  }

  static List<ExerciseDefinition> availableFor(EquipmentAccess equipment) => all
      .where((definition) => definition.availableFor(equipment))
      .toList(growable: false);
}
