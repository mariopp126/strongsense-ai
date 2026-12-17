import 'dart:convert';
import 'dart:io';

import 'package:strongsense_core/strongsense_core.dart';
import 'package:test/test.dart';

OnboardingProfile _profile({
  TrainingGoal goal = TrainingGoal.strength,
  ExperienceLevel experience = ExperienceLevel.intermediate,
  int days = 4,
  int minutes = 60,
  EquipmentAccess equipment = EquipmentAccess.fullGym,
  List<MuscleGroup> priorityMuscles = const <MuscleGroup>[],
  EquipmentPreference equipmentPreference = EquipmentPreference.noPreference,
  MainLift? weakestLift,
  LiftMaxes liftMaxes = const LiftMaxes(),
}) {
  return OnboardingProfile(
    goal: goal,
    bodyCompositionDirection: goal == TrainingGoal.bodyComposition
        ? BodyCompositionDirection.lose
        : null,
    experience: experience,
    daysPerWeek: days,
    sessionMinutes: minutes,
    equipment: equipment,
    priorityMuscles: priorityMuscles,
    equipmentPreference: equipmentPreference,
    weakestLift: weakestLift,
    liftMaxKg: liftMaxes,
  );
}

ProgramGenerationResult _generate(
  OnboardingProfile profile, {
  String locale = 'en',
  TrainingProgram? current,
}) {
  return ProgramGenerator.generateResult(
    profile: profile,
    current: current ?? ProgramSeed.powerbuilding(),
    increments: const Increments(),
    locale: locale,
  );
}

void main() {
  group('ExerciseCatalog', () {
    test('ids are unique and resolve generated program ids', () {
      final ids = ExerciseCatalog.all.map((exercise) => exercise.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ExerciseCatalog.version, 1);
      expect(ExerciseCatalog.byId('ex-squat')!.name, 'Squat');
      expect(
        ExerciseCatalog.forProgramExerciseId('gen-ex-2-1-ex-squat')!.id,
        'ex-squat',
      );
      expect(ExerciseCatalog.byId('ex-unknown'), isNull);
      expect(ExerciseCatalog.forProgramExerciseId('ex-unknown'), isNull);
    });

    test('equipment filters are conservative', () {
      expect(
        ExerciseCatalog.isAvailable('ex-squat', EquipmentAccess.homeBasics),
        isFalse,
      );
      expect(
        ExerciseCatalog.isAvailable(
          'ex-goblet-squat',
          EquipmentAccess.homeBasics,
        ),
        isTrue,
      );
      expect(
        ExerciseCatalog.isAvailable(
          'ex-leg-press',
          EquipmentAccess.barbellOnly,
        ),
        isFalse,
      );
      expect(
        ExerciseCatalog.isAvailable('ex-bench', EquipmentAccess.barbellOnly),
        isTrue,
      );
    });

    test('shared fixture matches the Dart catalog', () {
      final file = File('../../docs/contract/program-catalog.json');
      expect(
        file.existsSync(),
        isTrue,
        reason: 'missing shared catalog fixture',
      );
      final decoded =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(decoded['version'], ExerciseCatalog.version);
      final exercises = (decoded['exercises'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        exercises.map((exercise) => exercise['id']).toList(),
        ExerciseCatalog.all.map((exercise) => exercise.id).toList(),
      );
      final archetypes = (decoded['archetypes'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        archetypes.map((archetype) => archetype['id']),
        containsAll(<String>[
          'strength_foundation',
          'hypertrophy_upper_lower',
          'body_composition_split',
          '5_3_1',
          'gzclp',
          'block_periodization',
        ]),
      );
    });
  });

  group('ProgramArchetypes and templates', () {
    test('shipped templates remain available and tagged for strength', () {
      expect(ProgramTemplates.all, hasLength(3));
      for (final template in ProgramTemplates.all) {
        expect(template.goals, contains(TrainingGoal.strength));
        expect(template.minDays, 4);
        expect(template.maxDays, 4);
      }
      for (final id in <String>['5_3_1', 'gzclp', 'block_periodization']) {
        final archetype = ProgramArchetypes.byId(id)!;
        expect(archetype.templateId, id);
        expect(archetype.goals, contains(TrainingGoal.strength));
      }
    });

    test('each goal has at least one generator archetype', () {
      for (final goal in TrainingGoal.values) {
        expect(
          ProgramArchetypes.forGoal(goal).where((a) => a.templateId == null),
          isNotEmpty,
          reason: 'no generator archetype for ${goal.wire}',
        );
      }
    });
  });

  group('ProgramGenerator', () {
    test('goal × experience × days × equipment matrix is valid', () {
      for (final goal in TrainingGoal.values) {
        for (final experience in ExperienceLevel.values) {
          for (var days = 2; days <= 6; days++) {
            for (final equipment in EquipmentAccess.values) {
              final profile = _profile(
                goal: goal,
                experience: experience,
                days: days,
                minutes: 60,
                equipment: equipment,
              );
              final result = _generate(profile);
              final reason =
                  '${goal.wire}/${experience.wire}/${days}d/${equipment.wire}';
              expect(result.fallbackUsed, isFalse, reason: reason);
              expect(result.diagnostics, isEmpty, reason: reason);
              final program = result.program;
              expect(program.days, hasLength(days), reason: reason);
              expect(program.id, contains('${days}d'), reason: reason);
              expect(
                jsonEncode(TrainingProgram.fromJson(program.toJson()).toJson()),
                jsonEncode(program.toJson()),
                reason: reason,
              );

              final dayIds = <String>{};
              final exerciseIds = <String>{};
              for (final day in program.days) {
                expect(dayIds.add(day.id), isTrue, reason: reason);
                expect(day.exercises, isNotEmpty, reason: reason);
                if (goal == TrainingGoal.strength) {
                  expect(
                    day.mainExercises,
                    isNotEmpty,
                    reason: '$reason day ${day.id} has no main lift',
                  );
                }
                for (final exercise in day.exercises) {
                  expect(
                    exerciseIds.add(exercise.id),
                    isTrue,
                    reason: '$reason duplicate ${exercise.id}',
                  );
                  final definition = ExerciseCatalog.forProgramExerciseId(
                    exercise.id,
                  );
                  expect(
                    definition,
                    isNotNull,
                    reason: '$reason unknown ${exercise.id}',
                  );
                  expect(
                    definition!.availableFor(equipment),
                    isTrue,
                    reason: '$reason ${exercise.id} not available',
                  );
                  expect(exercise.setTargets, isNotEmpty, reason: reason);
                  for (final target in exercise.setTargets) {
                    target.validate();
                    if (definition.isBodyweight) {
                      expect(target.loadKg, isNull, reason: reason);
                    } else {
                      expect(target.loadKg, isNotNull, reason: reason);
                      expect(target.loadKg, greaterThan(0), reason: reason);
                    }
                  }
                }
              }
            }
          }
        }
      }
    });

    test('30-minute programs have fewer exercises than 90-minute ones', () {
      final short = _generate(
        _profile(goal: TrainingGoal.hypertrophy, days: 4, minutes: 30),
      ).program;
      final long = _generate(
        _profile(goal: TrainingGoal.hypertrophy, days: 4, minutes: 90),
      ).program;

      int total(TrainingProgram program) =>
          program.days.fold<int>(0, (sum, day) => sum + day.exercises.length);
      expect(total(short), lessThan(total(long)));
      expect(short.days.every((day) => day.exercises.length <= 3), isTrue);
      expect(long.days.every((day) => day.exercises.length >= 5), isTrue);
    });

    test('session length trims every goal and equipment matrix', () {
      int total(TrainingProgram program) =>
          program.days.fold<int>(0, (sum, day) => sum + day.exercises.length);
      for (final goal in TrainingGoal.values) {
        for (final equipment in EquipmentAccess.values) {
          for (var days = 2; days <= 6; days++) {
            final short = _generate(
              _profile(
                goal: goal,
                days: days,
                minutes: 30,
                equipment: equipment,
              ),
            ).program;
            final long = _generate(
              _profile(
                goal: goal,
                days: days,
                minutes: 90,
                equipment: equipment,
              ),
            ).program;
            expect(
              total(short),
              lessThan(total(long)),
              reason:
                  '${goal.wire}/${equipment.wire}/${days}d should trim for 30 min',
            );
          }
        }
      }
    });

    test('generation is deterministic', () {
      final profile = _profile(
        goal: TrainingGoal.hypertrophy,
        days: 5,
        minutes: 60,
        equipment: EquipmentAccess.homeBasics,
        priorityMuscles: const <MuscleGroup>[
          MuscleGroup.chest,
          MuscleGroup.arms,
        ],
      );
      final first = _generate(profile).program;
      final second = _generate(profile).program;
      expect(jsonEncode(first.toJson()), jsonEncode(second.toJson()));
    });

    test('locale changes the stored titles', () {
      final english = _generate(
        _profile(goal: TrainingGoal.hypertrophy, days: 3),
      ).program;
      final spanish = _generate(
        _profile(goal: TrainingGoal.hypertrophy, days: 3),
        locale: 'es',
      ).program;

      expect(english.name, contains('Hypertrophy'));
      expect(spanish.name, contains('Hipertrofia'));
      expect(english.days.first.title, 'Push');
      expect(spanish.days.first.title, 'Empuje');
      expect(spanish.days.first.exercises.first.name, 'Press de banca');
    });

    test('experience changes sets and loads', () {
      final beginner = _generate(
        _profile(
          goal: TrainingGoal.strength,
          experience: ExperienceLevel.beginner,
          days: 3,
          liftMaxes: const LiftMaxes(squatKg: 140),
        ),
      ).program;
      final advanced = _generate(
        _profile(
          goal: TrainingGoal.strength,
          experience: ExperienceLevel.advanced,
          days: 3,
          liftMaxes: const LiftMaxes(squatKg: 140),
        ),
      ).program;
      final beginnerSquat = beginner.days.first.exercises.first;
      final advancedSquat = advanced.days.first.exercises.first;

      expect(beginnerSquat.setTargets.length, 3);
      expect(advancedSquat.setTargets.length, 5);
      expect(beginnerSquat.setTargets.first.loadKg, 100); // 70% of 140
      expect(advancedSquat.setTargets.first.loadKg, 110); // 80% of 140
    });

    test('missing maxes use conservative non-empty starting loads', () {
      final program = _generate(
        _profile(goal: TrainingGoal.strength, days: 4),
      ).program;
      for (final day in program.days) {
        for (final exercise in day.mainExercises) {
          expect(exercise.setTargets, isNotEmpty);
          expect(exercise.setTargets.first.loadKg, isNotNull);
          expect(exercise.setTargets.first.loadKg, greaterThan(0));
        }
      }
    });

    test('priority muscles are placed earlier in hypertrophy days', () {
      final program = _generate(
        _profile(
          goal: TrainingGoal.hypertrophy,
          days: 3,
          priorityMuscles: const <MuscleGroup>[MuscleGroup.arms],
        ),
      ).program;
      final push = program.days.first;
      expect(push.exercises.first.role, ExerciseRole.main);
      final firstAccessory = ExerciseCatalog.forProgramExerciseId(
        push.exercises[1].id,
      )!;
      expect(firstAccessory.involves(MuscleGroup.arms), isTrue);
    });

    test('free-weight versus machine preference reorders accessories', () {
      final freeWeights = _generate(
        _profile(
          goal: TrainingGoal.hypertrophy,
          days: 3,
          equipmentPreference: EquipmentPreference.freeWeights,
        ),
      ).program;
      final machines = _generate(
        _profile(
          goal: TrainingGoal.hypertrophy,
          days: 3,
          equipmentPreference: EquipmentPreference.machines,
        ),
      ).program;

      final freeFirst = ExerciseCatalog.forProgramExerciseId(
        freeWeights.days.first.exercises[1].id,
      )!;
      final machineFirst = ExerciseCatalog.forProgramExerciseId(
        machines.days.first.exercises[1].id,
      )!;
      expect(
        freeFirst.equipment,
        anyOf(
          contains(EquipmentAccess.barbellOnly),
          contains(EquipmentAccess.homeBasics),
        ),
      );
      expect(
        machineFirst.id,
        anyOf('ex-cable-lateral-raise', 'ex-triceps-pushdown'),
      );
      expect(freeFirst.id, isNot(machineFirst.id));
    });

    test('the weakest strength lift is trained first', () {
      final program = _generate(
        _profile(
          goal: TrainingGoal.strength,
          days: 4,
          weakestLift: MainLift.bench,
        ),
      ).program;
      expect(program.days.first.mainExercises.first.id, contains('ex-bench'));
      final deadliftFirst = _generate(
        _profile(
          goal: TrainingGoal.strength,
          days: 4,
          weakestLift: MainLift.deadlift,
        ),
      ).program;
      expect(
        deadliftFirst.days.first.mainExercises.first.id,
        contains('ex-deadlift'),
      );
    });

    test(
      'generated days pass readiness, auto-regulation and target resolution',
      () {
        for (final goal in TrainingGoal.values) {
          final program = _generate(
            _profile(
              goal: goal,
              days: 3,
              minutes: 60,
              liftMaxes: const LiftMaxes(
                squatKg: 140,
                benchKg: 100,
                deadliftKg: 180,
              ),
            ),
          ).program;
          for (final day in program.days) {
            const checkIn = CheckIn(
              sleepQuality: 4,
              sleepHours: 7.5,
              energy: 3,
              motivation: 4,
              soreness: 2,
              stress: 2,
              painSeverity: 0,
              timeAvailableMin: 60,
            );
            final context = CoachContext(
              date: DateTime(2026, 12, 2),
              blockWeek: 1,
              programDay: day,
              checkIn: checkIn,
              readiness: ReadinessEngine.compute(checkIn),
              settings: const TrainingSettings(),
            );
            final plan = AutoregulationEngine.evaluate(context).plan;
            final resolved = TargetResolver.resolve(
              context: context,
              plan: plan,
            );
            expect(resolved.exercises, isNotEmpty, reason: goal.wire);
            for (final exercise in resolved.exercises) {
              expect(exercise.sets, isNotEmpty, reason: goal.wire);
              for (final set in exercise.sets) {
                expect(set.reps, greaterThan(0), reason: goal.wire);
                if (set.loadKg != null) {
                  expect(
                    set.loadKg,
                    greaterThanOrEqualTo(0),
                    reason: goal.wire,
                  );
                }
              }
            }
          }
        }
      },
    );

    test('body composition programs add a conditioning note', () {
      final program = _generate(
        _profile(goal: TrainingGoal.bodyComposition, days: 3),
      ).program;
      for (final day in program.days) {
        expect(day.exercises.last.notes, contains('cardio'));
      }
      final short = _generate(
        _profile(goal: TrainingGoal.bodyComposition, days: 3, minutes: 30),
      ).program;
      expect(short.days.first.exercises.last.notes, isNull);
    });

    test('an invalid profile falls back to the seed with a diagnostic', () {
      final result = _generate(_profile(minutes: 50));
      expect(result.fallbackUsed, isTrue);
      expect(result.program.id, ProgramSeed.powerbuilding().id);
      expect(result.diagnostics, isNotEmpty);
    });

    test('generated ids can rebuild a program without losing loads', () {
      final first = _generate(
        _profile(
          goal: TrainingGoal.strength,
          days: 3,
          liftMaxes: const LiftMaxes(
            squatKg: 140,
            benchKg: 100,
            deadliftKg: 180,
          ),
        ),
      ).program;
      final second = _generate(
        _profile(
          goal: TrainingGoal.strength,
          days: 3,
          liftMaxes: const LiftMaxes(
            squatKg: 150,
            benchKg: 100,
            deadliftKg: 180,
          ),
        ),
        current: first,
      ).program;

      final firstSquat = first.days.first.exercises.first;
      final secondSquat = second.days.first.exercises.first;
      expect(
        secondSquat.setTargets.first.loadKg,
        greaterThan(firstSquat.setTargets.first.loadKg!),
      );
    });
  });

  group('ProgramFingerprint', () {
    test('is stable and changes when the program changes', () {
      final program = _generate(
        _profile(goal: TrainingGoal.hypertrophy, days: 4),
      ).program;
      final same = TrainingProgram.fromJson(program.toJson());
      expect(ProgramFingerprint.of(program), ProgramFingerprint.of(same));

      final firstDay = program.days.first;
      final editedDay = firstDay.copyWith(
        exercises: <ProgramExercise>[
          firstDay.exercises.first.copyWith(
            setTargets: <SetTarget>[const SetTarget(reps: 3, loadKg: 50)],
          ),
          ...firstDay.exercises.skip(1),
        ],
      );
      final edited = program.copyWith(
        days: <ProgramDay>[editedDay, ...program.days.skip(1)],
      );
      expect(
        ProgramFingerprint.of(edited),
        isNot(ProgramFingerprint.of(program)),
      );
      expect(ProgramFingerprint.of(program), hasLength(16));
    });
  });
}
