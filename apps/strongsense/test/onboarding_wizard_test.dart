import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strongsense/app.dart';
import 'package:strongsense/data/local/app_database.dart';
import 'package:strongsense/state/providers.dart';
import 'package:strongsense_core/strongsense_core.dart';

Future<ProviderContainer> _container() async {
  final database = await AppDatabase.memory();
  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(database),
      initialSettingsProvider.overrideWithValue(const AppSettings()),
      initialProgramProvider.overrideWithValue(ProgramSeed.powerbuilding()),
      initialActiveSessionProvider.overrideWithValue(null),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await database.close();
  });
  return container;
}

Future<void> _pumpApp(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const StrongSenseApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey<String>(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _continue(WidgetTester tester) => _tap(tester, 'wizard-continue');

Future<void> _reachSchedule(WidgetTester tester) async {
  await _continue(tester); // account -> goal
  await _tap(tester, 'goal-hypertrophy');
  await _continue(tester); // goal -> experience
  await _tap(tester, 'experience-intermediate');
  await _continue(tester); // experience -> schedule
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('hypertrophy branch saves a generated program', (tester) async {
    final container = await _container();
    await _pumpApp(tester, container);

    expect(find.text('Train smart,\nnot just hard'), findsOneWidget);
    await _reachSchedule(tester);
    await _continue(tester); // schedule -> hypertrophy follow-up
    await _tap(tester, 'priority-chest');
    await _tap(tester, 'preference-machines');
    await _continue(tester); // follow-up -> review
    await _tap(tester, 'wizard-finish');

    final settings = container.read(settingsControllerProvider);
    final profile = settings.onboardingProfile!;
    expect(settings.onboardingComplete, isTrue);
    expect(profile.goal, TrainingGoal.hypertrophy);
    expect(profile.experience, ExperienceLevel.intermediate);
    expect(profile.daysPerWeek, 3);
    expect(profile.sessionMinutes, 45);
    expect(profile.equipment, EquipmentAccess.fullGym);
    expect(profile.priorityMuscles, <MuscleGroup>[MuscleGroup.chest]);
    expect(profile.equipmentPreference, EquipmentPreference.machines);
    expect(profile.completedAt, isNotNull);
    expect(profile.generatedProgramId, isNotNull);
    expect(profile.generatedProgramHash, hasLength(16));

    final program = container.read(programControllerProvider);
    expect(program.id, startsWith('program-gen-hypertrophy'));
    expect(program.days, hasLength(3));
    expect(program.dayById('gen-day-1'), isNotNull);
  });

  testWidgets(
    'strength branch persists maxes and trains the weakest lift first',
    (tester) async {
      final container = await _container();
      await _pumpApp(tester, container);

      await _continue(tester); // account -> goal
      await _tap(tester, 'goal-strength');
      await _continue(tester);
      await _tap(tester, 'experience-advanced');
      await _continue(tester);
      await _tap(tester, 'days-4');
      await _tap(tester, 'minutes-60');
      await _tap(tester, 'equipment-barbell_only');
      await _continue(tester); // schedule -> strength follow-up
      await tester.enterText(
        find.byKey(const ValueKey<String>('max-squat')),
        '140',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('max-bench')),
        '100',
      );
      await tester.enterText(
        find.byKey(const ValueKey<String>('max-deadlift')),
        '180',
      );
      await _tap(tester, 'weakest-bench');
      await _continue(tester);
      await _tap(tester, 'wizard-finish');

      final profile = container
          .read(settingsControllerProvider)
          .onboardingProfile!;
      expect(profile.goal, TrainingGoal.strength);
      expect(profile.daysPerWeek, 4);
      expect(profile.sessionMinutes, 60);
      expect(profile.equipment, EquipmentAccess.barbellOnly);
      expect(profile.liftMaxKg.squatKg, 140);
      expect(profile.liftMaxKg.benchKg, 100);
      expect(profile.liftMaxKg.deadliftKg, 180);
      expect(profile.weakestLift, MainLift.bench);

      final program = container.read(programControllerProvider);
      expect(program.days, hasLength(4));
      expect(program.days.first.mainExercises.first.id, contains('ex-bench'));
      for (final day in program.days) {
        expect(day.mainExercises, isNotEmpty);
        for (final exercise in day.exercises) {
          final definition = ExerciseCatalog.forProgramExerciseId(exercise.id)!;
          expect(definition.availableFor(EquipmentAccess.barbellOnly), isTrue);
        }
      }
    },
  );

  testWidgets('body-composition branch saves direction, target and rate', (
    tester,
  ) async {
    final container = await _container();
    await _pumpApp(tester, container);

    await _continue(tester); // account -> goal
    await _tap(tester, 'goal-body_composition');
    await _continue(tester);
    await _tap(tester, 'experience-beginner');
    await _continue(tester);
    await _tap(tester, 'days-3');
    await _tap(tester, 'minutes-30');
    await _tap(tester, 'equipment-home_basics');
    await _continue(tester); // schedule -> body composition follow-up
    await _tap(tester, 'direction-lose');
    await tester.enterText(
      find.byKey(const ValueKey<String>('target-weight')),
      '75',
    );
    await tester.enterText(find.byKey(const ValueKey<String>('rate')), '0.5');
    await _continue(tester);
    await _tap(tester, 'wizard-finish');

    final profile = container
        .read(settingsControllerProvider)
        .onboardingProfile!;
    expect(profile.goal, TrainingGoal.bodyComposition);
    expect(profile.bodyCompositionDirection, BodyCompositionDirection.lose);
    expect(profile.targetWeightKg, 75);
    expect(profile.rateKgPerWeek, -0.5);
    expect(profile.experience, ExperienceLevel.beginner);

    final program = container.read(programControllerProvider);
    expect(program.days, hasLength(3));
    expect(program.name, contains('Body composition'));
    for (final day in program.days) {
      for (final exercise in day.exercises) {
        final definition = ExerciseCatalog.forProgramExerciseId(exercise.id)!;
        expect(definition.availableFor(EquipmentAccess.homeBasics), isTrue);
      }
    }
  });

  testWidgets('validation blocks the goal and experience steps', (
    tester,
  ) async {
    final container = await _container();
    await _pumpApp(tester, container);

    await _continue(tester); // account -> goal
    expect(find.text('What is your main goal?'), findsOneWidget);
    await _continue(tester); // no goal selected
    expect(find.byKey(const ValueKey<String>('wizard-error')), findsOneWidget);
    expect(find.text('What is your main goal?'), findsOneWidget);

    await _tap(tester, 'goal-strength');
    await _continue(tester);
    expect(find.text('How much experience do you have?'), findsOneWidget);
    await _continue(tester); // no experience selected
    expect(find.byKey(const ValueKey<String>('wizard-error')), findsOneWidget);
    expect(find.text('How much experience do you have?'), findsOneWidget);
  });

  testWidgets('back keeps earlier answers', (tester) async {
    final container = await _container();
    await _pumpApp(tester, container);

    await _continue(tester); // account -> goal
    await _tap(tester, 'goal-hypertrophy');
    await _continue(tester); // -> experience
    await _tap(tester, 'wizard-back');
    expect(find.text('What is your main goal?'), findsOneWidget);
    await _continue(tester); // should not show a validation error
    expect(find.byKey(const ValueKey<String>('wizard-error')), findsNothing);
    expect(find.text('How much experience do you have?'), findsOneWidget);
  });

  testWidgets('wizard has no overflow on a 320dp-wide screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = await _container();
    await _pumpApp(tester, container);
    expect(tester.takeException(), isNull);

    await _continue(tester); // account -> goal
    expect(tester.takeException(), isNull);
    await _tap(tester, 'goal-hypertrophy');
    await _continue(tester); // -> experience
    await _tap(tester, 'experience-intermediate');
    await _continue(tester); // -> schedule
    expect(tester.takeException(), isNull);
    await _continue(tester); // -> hypertrophy follow-up
    expect(tester.takeException(), isNull);
    await _continue(tester); // -> review
    expect(tester.takeException(), isNull);
    await _tap(tester, 'wizard-finish');
    expect(tester.takeException(), isNull);
  });
}
