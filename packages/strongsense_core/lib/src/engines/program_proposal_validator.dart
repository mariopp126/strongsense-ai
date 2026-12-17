import '../json/json_utils.dart';
import '../models/enums.dart';
import '../models/onboarding_profile.dart';
import '../models/program.dart';
import 'exercise_catalog.dart';
import 'training_math.dart';

/// Outcome of validating an AI program proposal.
class ProgramProposalResult {
  const ProgramProposalResult({required this.program, required this.issues});

  /// Null when the proposal must not be applied.
  final TrainingProgram? program;
  final List<String> issues;

  bool get isValid => program != null;
}

/// Defensive client-side validation for `POST /v1/coach/program` output.
///
/// The server already validates proposals, but the app never trusts the wire:
/// unknown catalog ids, equipment mismatches, duplicate ids and out-of-range
/// values are rejected, while numeric loads are clamped to the profile max.
abstract final class ProgramProposalValidator {
  static const int minDays = 2;
  static const int maxDays = 6;
  static const int maxExercisesPerDay = 8;
  static const int maxSetsPerExercise = 20;

  static ProgramProposalResult validate(
    Map<String, dynamic> json, {
    required OnboardingProfile profile,
    String programId = 'program-ai',
    String locale = 'en',
  }) {
    final issues = <String>[];
    TrainingProgram? program;
    try {
      program = _parse(
        json,
        profile: profile,
        programId: programId,
        locale: locale,
        issues: issues,
      );
    } on FormatException catch (error) {
      issues.add(error.message);
    } catch (error) {
      issues.add('Invalid program proposal: $error');
    }
    if (issues.isNotEmpty) {
      return ProgramProposalResult(
        program: null,
        issues: List<String>.unmodifiable(issues),
      );
    }
    return ProgramProposalResult(program: program, issues: const <String>[]);
  }

  static TrainingProgram? _parse(
    Map<String, dynamic> json, {
    required OnboardingProfile profile,
    required String programId,
    required String locale,
    required List<String> issues,
  }) {
    final name = json.requireString('name').trim();
    if (name.isEmpty) {
      issues.add('program.name cannot be empty');
    }
    final daysJson = json.requireMapList('days');
    if (daysJson.length < minDays || daysJson.length > maxDays) {
      issues.add(
        'program.days must contain between $minDays and $maxDays days',
      );
    }
    if (daysJson.length != profile.daysPerWeek) {
      issues.add(
        'program.days must match the profile day count '
        '(${profile.daysPerWeek})',
      );
    }

    final days = <ProgramDay>[];
    final dayIds = <String>{};
    for (var dayIndex = 0; dayIndex < daysJson.length; dayIndex++) {
      final rawDay = daysJson[dayIndex];
      final dayId = rawDay.requireString('id').trim();
      if (dayId.isEmpty) {
        issues.add('program.days[$dayIndex].id cannot be empty');
      } else if (!dayIds.add(dayId)) {
        issues.add('program.days[$dayIndex].id "$dayId" is duplicated');
      }
      final title = rawDay.requireString('title').trim();
      if (title.isEmpty) {
        issues.add('program.days[$dayIndex].title cannot be empty');
      }
      final focus = rawDay.optString('focus') ?? '';
      final exercisesJson = rawDay.requireMapList('exercises');
      if (exercisesJson.isEmpty || exercisesJson.length > maxExercisesPerDay) {
        issues.add(
          'program.days[$dayIndex].exercises must contain between 1 and '
          '$maxExercisesPerDay exercises',
        );
      }

      final exercises = <ProgramExercise>[];
      final exerciseIds = <String>{};
      for (
        var exerciseIndex = 0;
        exerciseIndex < exercisesJson.length;
        exerciseIndex++
      ) {
        final rawExercise = exercisesJson[exerciseIndex];
        final id = rawExercise.requireString('id').trim();
        final definition = ExerciseCatalog.byId(id);
        if (definition == null) {
          issues.add(
            'program.days[$dayIndex].exercises[$exerciseIndex] has unknown '
            'catalog id "$id"',
          );
          continue;
        }
        if (!definition.availableFor(profile.equipment)) {
          issues.add(
            'exercise "$id" is not available with ${profile.equipment.wire}',
          );
          continue;
        }
        if (!exerciseIds.add(id)) {
          issues.add(
            'program.days[$dayIndex] contains duplicate exercise id "$id"',
          );
          continue;
        }
        final role = ExerciseRole.fromWire(rawExercise.requireString('role'));
        final targetsJson = rawExercise.optMapList('setTargets');
        if (targetsJson.length > maxSetsPerExercise) {
          issues.add('exercise "$id" has more than $maxSetsPerExercise sets');
          continue;
        }
        final targetList = <SetTarget>[];
        for (
          var targetIndex = 0;
          targetIndex < targetsJson.length;
          targetIndex++
        ) {
          final rawTarget = targetsJson[targetIndex];
          final reps = TrainingMath.clampInt(
            rawTarget.requireInt('reps'),
            1,
            100,
          );
          final rawRepsMax = rawTarget.optInt('repsMax');
          final repsMax = rawRepsMax == null
              ? null
              : TrainingMath.clampInt(
                  rawRepsMax < reps ? reps : rawRepsMax,
                  reps,
                  100,
                );
          final rawLoad = rawTarget.optDouble('loadKg');
          final loadCap = _loadCap(id, profile);
          final load = rawLoad == null
              ? null
              : TrainingMath.clamp(rawLoad, 0, loadCap);
          final rawRpe = rawTarget.optDouble('rpeCap');
          final rpe = rawRpe == null ? null : TrainingMath.clamp(rawRpe, 1, 10);
          targetList.add(
            SetTarget(reps: reps, repsMax: repsMax, loadKg: load, rpeCap: rpe),
          );
        }
        exercises.add(
          ProgramExercise(
            id: id,
            // Canonicalize the display name: the model cannot rename a lift and
            // the app keeps the name localized even if the model ignored locale.
            name: definition.nameFor(locale),
            role: role,
            setTargets: targetList,
            notes: rawExercise.optString('notes'),
          ),
        );
      }
      if (profile.goal == TrainingGoal.strength &&
          !exercises.any((exercise) => exercise.role == ExerciseRole.main)) {
        issues.add(
          'program.days[$dayIndex] must contain a main lift for a strength goal',
        );
      }
      days.add(
        ProgramDay(id: dayId, title: title, focus: focus, exercises: exercises),
      );
    }

    if (issues.isNotEmpty) {
      return null;
    }
    return TrainingProgram(id: programId, name: name, days: days);
  }

  static double _loadCap(String exerciseId, OnboardingProfile profile) =>
      profile.liftMaxKg.forExercise(exerciseId) ?? 1000;
}
