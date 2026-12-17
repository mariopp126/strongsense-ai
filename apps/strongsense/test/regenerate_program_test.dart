import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strongsense/core/theme/ss_theme.dart';
import 'package:strongsense/data/local/app_database.dart';
import 'package:strongsense/data/repositories/program_repository.dart';
import 'package:strongsense/data/repositories/session_repository.dart';
import 'package:strongsense/data/repositories/settings_repository.dart';
import 'package:strongsense/features/onboarding/onboarding_screen.dart';
import 'package:strongsense/features/settings/settings_screen.dart';
import 'package:strongsense/l10n/app_localizations.dart';
import 'package:strongsense/state/providers.dart';
import 'package:strongsense_core/strongsense_core.dart';

class _Harness {
  _Harness({
    required this.database,
    required this.container,
    required this.settings,
    required this.profile,
    required this.program,
    required this.sessionCount,
  });

  final AppDatabase database;
  final ProviderContainer container;
  final AppSettings settings;
  final OnboardingProfile profile;
  final TrainingProgram program;
  final int sessionCount;
}

Future<_Harness> _harness(
  WidgetTester tester, {
  bool manualEdit = false,
}) async {
  final database = await AppDatabase.memory();
  const baseProfile = OnboardingProfile(
    goal: TrainingGoal.hypertrophy,
    experience: ExperienceLevel.intermediate,
    daysPerWeek: 3,
    sessionMinutes: 60,
    equipment: EquipmentAccess.fullGym,
    priorityMuscles: <MuscleGroup>[MuscleGroup.chest],
  );
  final generated = ProgramGenerator.generate(
    profile: baseProfile,
    current: ProgramSeed.powerbuilding(),
    increments: const Increments(),
  );
  final profile = baseProfile.copyWith(
    completedAt: DateTime.utc(2026, 12, 1),
    generatedProgramId: generated.id,
    generatedProgramHash: ProgramFingerprint.of(generated),
  );
  final program = manualEdit
      ? generated.copyWith(name: 'My edited program')
      : generated;
  final settings = AppSettings(
    userName: 'Mario',
    onboardingComplete: true,
    onboardingProfile: profile,
  );

  final session = Session(
    id: 'session-1',
    dayId: generated.days.first.id,
    date: DateTime(2026, 11, 30),
    startedAt: DateTime.utc(2026, 11, 30, 10),
    status: SessionStatus.completed,
    checkIn: const CheckIn(
      sleepQuality: 4,
      sleepHours: 7.5,
      energy: 4,
      motivation: 4,
      soreness: 2,
      stress: 2,
      painSeverity: 0,
      timeAvailableMin: 60,
    ),
    setLogs: const <SetLog>[],
    completedAt: DateTime.utc(2026, 11, 30, 11),
  );

  await tester.runAsync(() async {
    await SettingsRepository(database).save(settings);
    await ProgramRepository(database).save(program);
    await SessionRepository(database).save(session);
  });

  final container = ProviderContainer(
    overrides: <Override>[
      appDatabaseProvider.overrideWithValue(database),
      initialSettingsProvider.overrideWithValue(settings),
      initialProgramProvider.overrideWithValue(program),
      initialActiveSessionProvider.overrideWithValue(null),
    ],
  );
  return _Harness(
    database: database,
    container: container,
    settings: settings,
    profile: profile,
    program: program,
    sessionCount: 1,
  );
}

Widget _settingsApp(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.delegates,
      theme: SsTheme.light(),
      home: const SettingsScreen(),
    ),
  );
}

Future<void> _openRegenerate(WidgetTester tester) async {
  final finder = find.byKey(
    const ValueKey<String>('settings-regenerate-program'),
  );
  await tester.scrollUntilVisible(
    finder,
    600,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cancel leaves the profile and program unchanged', (
    tester,
  ) async {
    final harness = await _harness(tester, manualEdit: true);
    addTearDown(() async {
      harness.container.dispose();
      await harness.database.close();
    });
    await tester.pumpWidget(_settingsApp(harness.container));
    await tester.pumpAndSettle();

    await _openRegenerate(tester);
    expect(
      find.byKey(const ValueKey<String>('program-preview')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey<String>('preview-cancel')));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(programControllerProvider).name,
      'My edited program',
    );
    expect(
      harness.container
          .read(settingsControllerProvider)
          .onboardingProfile!
          .generatedProgramId,
      harness.profile.generatedProgramId,
    );
    final storedProgram = await tester.runAsync(
      () => ProgramRepository(harness.database).loadOrSeed(),
    );
    expect(storedProgram!.name, 'My edited program');
  });

  testWidgets('keep current leaves the program unchanged', (tester) async {
    final harness = await _harness(tester, manualEdit: true);
    addTearDown(() async {
      harness.container.dispose();
      await harness.database.close();
    });
    await tester.pumpWidget(_settingsApp(harness.container));
    await tester.pumpAndSettle();

    await _openRegenerate(tester);
    await tester.tap(find.byKey(const ValueKey<String>('preview-keep')));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(programControllerProvider).name,
      'My edited program',
    );
    final stored = await tester.runAsync(
      () => ProgramRepository(harness.database).loadOrSeed(),
    );
    expect(stored!.name, 'My edited program');
  });

  testWidgets('replace applies the generated program and keeps history', (
    tester,
  ) async {
    final harness = await _harness(tester, manualEdit: true);
    addTearDown(() async {
      harness.container.dispose();
      await harness.database.close();
    });
    await tester.pumpWidget(_settingsApp(harness.container));
    await tester.pumpAndSettle();

    await _openRegenerate(tester);
    expect(
      find.text(const AppLocalizations(Locale('en')).previewManualEditWarning),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey<String>('preview-replace')));
    await tester.pumpAndSettle();

    final program = harness.container.read(programControllerProvider);
    expect(program.name, isNot('My edited program'));
    expect(program.id, startsWith('program-gen-hypertrophy'));
    final profile = harness.container
        .read(settingsControllerProvider)
        .onboardingProfile!;
    expect(profile.generatedProgramId, program.id);
    expect(profile.generatedProgramHash, ProgramFingerprint.of(program));

    final storedProgram = await tester.runAsync(
      () => ProgramRepository(harness.database).loadOrSeed(),
    );
    expect(storedProgram!.id, program.id);
    final sessions = await tester.runAsync(
      () => SessionRepository(harness.database).loadAll(),
    );
    expect(sessions, hasLength(harness.sessionCount));
  });

  testWidgets('edit-mode wizard is prefilled, cancel changes nothing', (
    tester,
  ) async {
    final harness = await _harness(tester);
    addTearDown(() async {
      harness.container.dispose();
      await harness.database.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: harness.container,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.delegates,
          theme: SsTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const ValueKey<String>('open-wizard'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<bool>(
                      builder: (routeContext) =>
                          const OnboardingScreen(editMode: true),
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('open-wizard')));
    await tester.pumpAndSettle();

    // Answers are prefilled: continue through the first four steps.
    for (var step = 0; step < 4; step++) {
      await tester.tap(find.byKey(const ValueKey<String>('wizard-continue')));
      await tester.pumpAndSettle();
    }
    expect(find.text('Prioritise your muscles'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('wizard-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('wizard-finish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('preview-cancel')));
    await tester.pumpAndSettle();

    expect(
      harness.container.read(programControllerProvider).id,
      harness.program.id,
    );
    expect(
      harness.container
          .read(settingsControllerProvider)
          .onboardingProfile!
          .daysPerWeek,
      3,
    );
    expect(find.text('Your first program'), findsOneWidget);
  });

  testWidgets('settings retake replaces the program and keeps history', (
    tester,
  ) async {
    final harness = await _harness(tester);
    addTearDown(() async {
      harness.container.dispose();
      await harness.database.close();
    });
    await tester.pumpWidget(_settingsApp(harness.container));
    await tester.pumpAndSettle();

    final retake = find.byKey(
      const ValueKey<String>('settings-retake-onboarding'),
    );
    await tester.scrollUntilVisible(
      retake,
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(retake);
    await tester.pumpAndSettle();

    // Step 0 -> goal -> experience -> schedule.
    for (var step = 0; step < 3; step++) {
      await tester.tap(find.byKey(const ValueKey<String>('wizard-continue')));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey<String>('days-4')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('wizard-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('wizard-continue')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('wizard-finish')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('preview-replace')));
    await tester.pumpAndSettle();

    final program = harness.container.read(programControllerProvider);
    expect(program.days, hasLength(4));
    final profile = harness.container
        .read(settingsControllerProvider)
        .onboardingProfile!;
    expect(profile.daysPerWeek, 4);
    expect(profile.generatedProgramId, program.id);
    final sessions = await tester.runAsync(
      () => SessionRepository(harness.database).loadAll(),
    );
    expect(sessions, hasLength(harness.sessionCount));
  });
}
