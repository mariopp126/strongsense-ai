import '../json/json_utils.dart';
import 'enums.dart';

/// Optional one-rep max estimates captured on the strength branch.
///
/// A missing lift is expected for beginners: the generator then uses a
/// conservative default instead of an empty bar.
class LiftMaxes {
  const LiftMaxes({this.squatKg, this.benchKg, this.deadliftKg});

  factory LiftMaxes.fromJson(Map<String, dynamic> json) {
    final maxes = LiftMaxes(
      squatKg: json.optDouble('squatKg'),
      benchKg: json.optDouble('benchKg'),
      deadliftKg: json.optDouble('deadliftKg'),
    );
    maxes.validate();
    return maxes;
  }

  final double? squatKg;
  final double? benchKg;
  final double? deadliftKg;

  bool get isEmpty => squatKg == null && benchKg == null && deadliftKg == null;

  /// The configured max for a catalog main-lift id, if any.
  double? forExercise(String exerciseId) {
    switch (exerciseId) {
      case 'ex-squat':
        return squatKg;
      case 'ex-bench':
        return benchKg;
      case 'ex-deadlift':
        return deadliftKg;
      default:
        return null;
    }
  }

  void validate() {
    for (final entry in <String, double?>{
      'squatKg': squatKg,
      'benchKg': benchKg,
      'deadliftKg': deadliftKg,
    }.entries) {
      final value = entry.value;
      if (value != null && (value <= 0 || value > 1000)) {
        throw ArgumentError(
          '${entry.key} must be between 0 and 1000 kg, got $value',
        );
      }
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'squatKg': squatKg,
    'benchKg': benchKg,
    'deadliftKg': deadliftKg,
  };

  LiftMaxes copyWith({
    double? squatKg,
    double? benchKg,
    double? deadliftKg,
    bool clearSquat = false,
    bool clearBench = false,
    bool clearDeadlift = false,
  }) {
    return LiftMaxes(
      squatKg: clearSquat ? null : (squatKg ?? this.squatKg),
      benchKg: clearBench ? null : (benchKg ?? this.benchKg),
      deadliftKg: clearDeadlift ? null : (deadliftKg ?? this.deadliftKg),
    );
  }
}

/// The validated Smart Start onboarding answers, persisted with the settings.
///
/// The profile is a value object: it never stores weight-log entries. The
/// current body weight stays in [AppSettings.bodyWeightKg].
class OnboardingProfile {
  const OnboardingProfile({
    required this.goal,
    required this.experience,
    required this.daysPerWeek,
    required this.sessionMinutes,
    required this.equipment,
    this.bodyCompositionDirection,
    this.targetWeightKg,
    this.rateKgPerWeek,
    this.liftMaxKg = const LiftMaxes(),
    this.priorityMuscles = const <MuscleGroup>[],
    this.equipmentPreference = EquipmentPreference.noPreference,
    this.weakestLift,
    this.painAreas = const <PainArea>[],
    this.meetDate,
    this.completedAt,
    this.generatedProgramId,
    this.generatedProgramHash,
  });

  factory OnboardingProfile.fromJson(Map<String, dynamic> json) {
    final profile = OnboardingProfile(
      goal: TrainingGoal.fromWire(json.requireString('goal')),
      bodyCompositionDirection:
          json.optString('bodyCompositionDirection') == null
          ? null
          : BodyCompositionDirection.fromWire(
              json.requireString('bodyCompositionDirection'),
            ),
      experience: ExperienceLevel.fromWire(json.requireString('experience')),
      daysPerWeek: json.requireInt('daysPerWeek'),
      sessionMinutes: json.requireInt('sessionMinutes'),
      equipment: EquipmentAccess.fromWire(json.requireString('equipment')),
      targetWeightKg: json.optDouble('targetWeightKg'),
      rateKgPerWeek: json.optDouble('rateKgPerWeek'),
      liftMaxKg: json.optMap('liftMaxKg') == null
          ? const LiftMaxes()
          : LiftMaxes.fromJson(json.requireMap('liftMaxKg')),
      priorityMuscles: json
          .optStringList('priorityMuscles')
          .map(MuscleGroup.fromWire)
          .toList(growable: false),
      equipmentPreference: json.optString('equipmentPreference') == null
          ? EquipmentPreference.noPreference
          : EquipmentPreference.fromWire(
              json.requireString('equipmentPreference'),
            ),
      weakestLift: json.optString('weakestLift') == null
          ? null
          : MainLift.fromWire(json.requireString('weakestLift')),
      painAreas: json
          .optStringList('painAreas')
          .map(PainArea.fromWire)
          .toList(growable: false),
      meetDate: json.optString('meetDate') == null
          ? null
          : parseDateOnly(json.requireString('meetDate'), field: 'meetDate'),
      completedAt: json.optString('completedAt') == null
          ? null
          : _parseTimestamp(json.requireString('completedAt')),
      generatedProgramId: json.optString('generatedProgramId'),
      generatedProgramHash: json.optString('generatedProgramHash'),
    );
    profile.validate();
    return profile;
  }

  /// The profile synthesized for users who completed the old single-page
  /// onboarding. It deliberately describes the seeded 3-day program and never
  /// changes that program.
  factory OnboardingProfile.legacy() => const OnboardingProfile(
    goal: TrainingGoal.strength,
    experience: ExperienceLevel.intermediate,
    daysPerWeek: 3,
    sessionMinutes: 45,
    equipment: EquipmentAccess.fullGym,
  );

  final TrainingGoal goal;
  final BodyCompositionDirection? bodyCompositionDirection;
  final ExperienceLevel experience;

  /// Training days per week, 2..6.
  final int daysPerWeek;

  /// Session length in minutes: 30, 45, 60 or 90.
  final int sessionMinutes;
  final EquipmentAccess equipment;
  final double? targetWeightKg;
  final double? rateKgPerWeek;
  final LiftMaxes liftMaxKg;

  /// At most four muscle groups, ordered by priority.
  final List<MuscleGroup> priorityMuscles;

  /// Free-weight versus machine preference (hypertrophy branch).
  final EquipmentPreference equipmentPreference;

  /// The lift the athlete considers weakest (strength branch).
  final MainLift? weakestLift;
  final List<PainArea> painAreas;
  final DateTime? meetDate;
  final DateTime? completedAt;

  /// The last program produced by the generator, used to detect manual edits.
  final String? generatedProgramId;
  final String? generatedProgramHash;

  bool get isBodyComposition => goal == TrainingGoal.bodyComposition;

  void validate() {
    if (daysPerWeek < 2 || daysPerWeek > 6) {
      throw ArgumentError(
        'daysPerWeek must be between 2 and 6, got $daysPerWeek',
      );
    }
    if (!const <int>{30, 45, 60, 90}.contains(sessionMinutes)) {
      throw ArgumentError(
        'sessionMinutes must be one of 30, 45, 60, 90, got $sessionMinutes',
      );
    }
    if (isBodyComposition && bodyCompositionDirection == null) {
      throw ArgumentError(
        'bodyCompositionDirection is required for a body-composition goal',
      );
    }
    if (!isBodyComposition && bodyCompositionDirection != null) {
      throw ArgumentError(
        'bodyCompositionDirection is only valid for a body-composition goal',
      );
    }
    if (targetWeightKg != null &&
        (targetWeightKg! <= 0 || targetWeightKg! > 500)) {
      throw ArgumentError(
        'targetWeightKg must be between 0 and 500, got $targetWeightKg',
      );
    }
    if (rateKgPerWeek != null &&
        (rateKgPerWeek! < -1.5 || rateKgPerWeek! > 1.5)) {
      throw ArgumentError(
        'rateKgPerWeek must be between -1.5 and 1.5, got $rateKgPerWeek',
      );
    }
    liftMaxKg.validate();
    if (priorityMuscles.length > 4 ||
        priorityMuscles.toSet().length != priorityMuscles.length) {
      throw ArgumentError(
        'priorityMuscles must contain at most 4 unique values',
      );
    }
    if (painAreas.toSet().length != painAreas.length) {
      throw ArgumentError('painAreas must not contain duplicates');
    }
    if (weakestLift != null && goal != TrainingGoal.strength) {
      throw ArgumentError('weakestLift is only valid for a strength goal');
    }
    if (generatedProgramId != null && generatedProgramId!.trim().isEmpty) {
      throw ArgumentError('generatedProgramId cannot be empty when present');
    }
    if (generatedProgramHash != null && generatedProgramHash!.trim().isEmpty) {
      throw ArgumentError('generatedProgramHash cannot be empty when present');
    }
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'goal': goal.wire,
    'bodyCompositionDirection': bodyCompositionDirection?.wire,
    'experience': experience.wire,
    'daysPerWeek': daysPerWeek,
    'sessionMinutes': sessionMinutes,
    'equipment': equipment.wire,
    'targetWeightKg': targetWeightKg,
    'rateKgPerWeek': rateKgPerWeek,
    'liftMaxKg': liftMaxKg.toJson(),
    'priorityMuscles': priorityMuscles
        .map((muscle) => muscle.wire)
        .toList(growable: false),
    'equipmentPreference': equipmentPreference.wire,
    'weakestLift': weakestLift?.wire,
    'painAreas': painAreas.map((area) => area.wire).toList(growable: false),
    'meetDate': meetDate == null ? null : formatDateOnly(meetDate!),
    'completedAt': completedAt == null ? null : formatTimestamp(completedAt!),
    'generatedProgramId': generatedProgramId,
    'generatedProgramHash': generatedProgramHash,
  };

  OnboardingProfile copyWith({
    TrainingGoal? goal,
    BodyCompositionDirection? bodyCompositionDirection,
    bool clearBodyCompositionDirection = false,
    ExperienceLevel? experience,
    int? daysPerWeek,
    int? sessionMinutes,
    EquipmentAccess? equipment,
    double? targetWeightKg,
    bool clearTargetWeight = false,
    double? rateKgPerWeek,
    bool clearRate = false,
    LiftMaxes? liftMaxKg,
    List<MuscleGroup>? priorityMuscles,
    EquipmentPreference? equipmentPreference,
    MainLift? weakestLift,
    bool clearWeakestLift = false,
    List<PainArea>? painAreas,
    DateTime? meetDate,
    bool clearMeetDate = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    String? generatedProgramId,
    bool clearGeneratedProgramId = false,
    String? generatedProgramHash,
    bool clearGeneratedProgramHash = false,
  }) {
    return OnboardingProfile(
      goal: goal ?? this.goal,
      bodyCompositionDirection: clearBodyCompositionDirection
          ? null
          : (bodyCompositionDirection ?? this.bodyCompositionDirection),
      experience: experience ?? this.experience,
      daysPerWeek: daysPerWeek ?? this.daysPerWeek,
      sessionMinutes: sessionMinutes ?? this.sessionMinutes,
      equipment: equipment ?? this.equipment,
      targetWeightKg: clearTargetWeight
          ? null
          : (targetWeightKg ?? this.targetWeightKg),
      rateKgPerWeek: clearRate ? null : (rateKgPerWeek ?? this.rateKgPerWeek),
      liftMaxKg: liftMaxKg ?? this.liftMaxKg,
      priorityMuscles: priorityMuscles ?? this.priorityMuscles,
      equipmentPreference: equipmentPreference ?? this.equipmentPreference,
      weakestLift: clearWeakestLift ? null : (weakestLift ?? this.weakestLift),
      painAreas: painAreas ?? this.painAreas,
      meetDate: clearMeetDate ? null : (meetDate ?? this.meetDate),
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      generatedProgramId: clearGeneratedProgramId
          ? null
          : (generatedProgramId ?? this.generatedProgramId),
      generatedProgramHash: clearGeneratedProgramHash
          ? null
          : (generatedProgramHash ?? this.generatedProgramHash),
    );
  }
}

DateTime _parseTimestamp(String value) {
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw FormatException('Invalid completedAt timestamp: $value');
  }
  return parsed;
}
