import '../engines/exercise_catalog.dart';
import '../json/json_utils.dart';
import '../models/onboarding_profile.dart';

/// Constraints the app asks the server to respect for a program proposal.
class ProgramConstraints {
  const ProgramConstraints({
    this.minDays = 2,
    this.maxDays = 6,
    this.maxExercisesPerDay = 8,
    this.maxSetsPerExercise = 20,
    this.maxLoadKg = 1000,
  });

  factory ProgramConstraints.fromJson(Map<String, dynamic> json) =>
      ProgramConstraints(
        minDays: json.optInt('minDays') ?? 2,
        maxDays: json.optInt('maxDays') ?? 6,
        maxExercisesPerDay: json.optInt('maxExercisesPerDay') ?? 8,
        maxSetsPerExercise: json.optInt('maxSetsPerExercise') ?? 20,
        maxLoadKg: json.optDouble('maxLoadKg') ?? 1000,
      );

  final int minDays;
  final int maxDays;
  final int maxExercisesPerDay;
  final int maxSetsPerExercise;
  final double maxLoadKg;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'minDays': minDays,
    'maxDays': maxDays,
    'maxExercisesPerDay': maxExercisesPerDay,
    'maxSetsPerExercise': maxSetsPerExercise,
    'maxLoadKg': maxLoadKg,
  };
}

/// Request body of `POST /v1/coach/program` (program contract version 1).
class CoachProgramRequest {
  const CoachProgramRequest({
    required this.profile,
    this.locale = 'en',
    this.catalogVersion = ExerciseCatalog.version,
    this.constraints = const ProgramConstraints(),
  });

  final OnboardingProfile profile;
  final String locale;
  final int catalogVersion;
  final ProgramConstraints constraints;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'contractVersion': 1,
    'locale': locale,
    'profile': <String, dynamic>{
      'goal': profile.goal.wire,
      'bodyCompositionDirection': profile.bodyCompositionDirection?.wire,
      'experience': profile.experience.wire,
      'daysPerWeek': profile.daysPerWeek,
      'sessionMinutes': profile.sessionMinutes,
      'equipment': profile.equipment.wire,
      'targetWeightKg': profile.targetWeightKg,
      'rateKgPerWeek': profile.rateKgPerWeek,
      'liftMaxKg': profile.liftMaxKg.toJson(),
      'priorityMuscles': profile.priorityMuscles
          .map((muscle) => muscle.wire)
          .toList(growable: false),
      'equipmentPreference': profile.equipmentPreference.wire,
      'weakestLift': profile.weakestLift?.wire,
      'painAreas': profile.painAreas
          .map((area) => area.wire)
          .toList(growable: false),
      'meetDate': profile.meetDate == null
          ? null
          : formatDateOnly(profile.meetDate!),
    },
    'catalogVersion': catalogVersion,
    'constraints': constraints.toJson(),
  };
}

/// Provider diagnostics returned with an AI program proposal.
class CoachProgramMeta {
  const CoachProgramMeta({
    this.provider = '',
    this.model = '',
    this.latencyMs = 0,
    this.clamped = false,
    this.droppedExercises = 0,
  });

  factory CoachProgramMeta.fromJson(Map<String, dynamic> json) =>
      CoachProgramMeta(
        provider: json.optString('provider') ?? '',
        model: json.optString('model') ?? '',
        latencyMs: json.optInt('latencyMs') ?? 0,
        clamped: json.optBool('clamped') ?? false,
        droppedExercises: json.optInt('droppedExercises') ?? 0,
      );

  final String provider;
  final String model;
  final int latencyMs;
  final bool clamped;
  final int droppedExercises;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'provider': provider,
    'model': model,
    'latencyMs': latencyMs,
    'clamped': clamped,
    'droppedExercises': droppedExercises,
  };
}

/// Successful response body of `POST /v1/coach/program`.
///
/// [program] stays a raw map until [ProgramProposalValidator] has checked every
/// id, range and equipment constraint.
class CoachProgramResponse {
  const CoachProgramResponse({
    required this.source,
    required this.program,
    required this.meta,
  });

  factory CoachProgramResponse.fromJson(Map<String, dynamic> json) {
    final version = json.requireInt('contractVersion');
    if (version != 1) {
      throw FormatException(
        'Unsupported program contractVersion $version (expected 1)',
      );
    }
    final source = json.requireString('source');
    if (source != 'llm') {
      throw FormatException('Unsupported program source: $source');
    }
    return CoachProgramResponse(
      source: source,
      program: json.requireMap('program'),
      meta: json.optMap('meta') == null
          ? const CoachProgramMeta()
          : CoachProgramMeta.fromJson(json.requireMap('meta')),
    );
  }

  final String source;
  final Map<String, dynamic> program;
  final CoachProgramMeta meta;
}
