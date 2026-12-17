import 'package:strongsense_core/strongsense_core.dart';
import 'package:test/test.dart';

OnboardingProfile _profile() => OnboardingProfile(
  goal: TrainingGoal.bodyComposition,
  bodyCompositionDirection: BodyCompositionDirection.lose,
  experience: ExperienceLevel.beginner,
  daysPerWeek: 4,
  sessionMinutes: 60,
  equipment: EquipmentAccess.homeBasics,
  targetWeightKg: 78.5,
  rateKgPerWeek: -0.5,
  liftMaxKg: const LiftMaxes(squatKg: 120, benchKg: 80, deadliftKg: 150),
  priorityMuscles: const <MuscleGroup>[MuscleGroup.chest, MuscleGroup.back],
  equipmentPreference: EquipmentPreference.freeWeights,
  painAreas: const <PainArea>[PainArea.knee, PainArea.lowerBack],
  meetDate: DateTime(2027, 3, 20),
  completedAt: DateTime.utc(2026, 12, 2, 9, 30),
  generatedProgramId: 'gen-program-body_composition-4d',
  generatedProgramHash: 'abc123',
);

void main() {
  group('OnboardingProfile', () {
    test('round-trips every field through JSON', () {
      final profile = _profile();
      final decoded = OnboardingProfile.fromJson(profile.toJson());

      expect(decoded.goal, TrainingGoal.bodyComposition);
      expect(decoded.bodyCompositionDirection, BodyCompositionDirection.lose);
      expect(decoded.experience, ExperienceLevel.beginner);
      expect(decoded.daysPerWeek, 4);
      expect(decoded.sessionMinutes, 60);
      expect(decoded.equipment, EquipmentAccess.homeBasics);
      expect(decoded.targetWeightKg, 78.5);
      expect(decoded.rateKgPerWeek, -0.5);
      expect(decoded.liftMaxKg.squatKg, 120);
      expect(decoded.liftMaxKg.benchKg, 80);
      expect(decoded.liftMaxKg.deadliftKg, 150);
      expect(decoded.priorityMuscles, <MuscleGroup>[
        MuscleGroup.chest,
        MuscleGroup.back,
      ]);
      expect(decoded.equipmentPreference, EquipmentPreference.freeWeights);
      expect(decoded.weakestLift, isNull);
      expect(decoded.painAreas, <PainArea>[PainArea.knee, PainArea.lowerBack]);
      expect(decoded.meetDate, DateTime(2027, 3, 20));
      expect(
        decoded.completedAt!.isAtSameMomentAs(DateTime.utc(2026, 12, 2, 9, 30)),
        isTrue,
      );
      expect(decoded.generatedProgramId, 'gen-program-body_composition-4d');
      expect(decoded.generatedProgramHash, 'abc123');
    });

    test('round-trips a minimal strength profile', () {
      const profile = OnboardingProfile(
        goal: TrainingGoal.strength,
        experience: ExperienceLevel.advanced,
        daysPerWeek: 2,
        sessionMinutes: 30,
        equipment: EquipmentAccess.barbellOnly,
      );
      final decoded = OnboardingProfile.fromJson(profile.toJson());

      expect(decoded.targetWeightKg, isNull);
      expect(decoded.rateKgPerWeek, isNull);
      expect(decoded.liftMaxKg.isEmpty, isTrue);
      expect(decoded.priorityMuscles, isEmpty);
      expect(decoded.painAreas, isEmpty);
      expect(decoded.meetDate, isNull);
      expect(decoded.completedAt, isNull);
      expect(decoded.generatedProgramId, isNull);
    });

    test('rejects unknown enum wire values', () {
      final json = _profile().toJson()..['goal'] = 'fat_loss';
      expect(
        () => OnboardingProfile.fromJson(json),
        throwsA(isA<FormatException>()),
      );

      final equipment = _profile().toJson()..['equipment'] = 'machines';
      expect(
        () => OnboardingProfile.fromJson(equipment),
        throwsA(isA<FormatException>()),
      );

      final muscle = _profile().toJson()
        ..['priorityMuscles'] = <String>['neck'];
      expect(
        () => OnboardingProfile.fromJson(muscle),
        throwsA(isA<FormatException>()),
      );

      final preference = _profile().toJson()
        ..['equipmentPreference'] = 'cables';
      expect(
        () => OnboardingProfile.fromJson(preference),
        throwsA(isA<FormatException>()),
      );
    });

    test('strength profile round-trips the weakest lift', () {
      const profile = OnboardingProfile(
        goal: TrainingGoal.strength,
        experience: ExperienceLevel.intermediate,
        daysPerWeek: 4,
        sessionMinutes: 60,
        equipment: EquipmentAccess.fullGym,
        weakestLift: MainLift.bench,
      );
      final decoded = OnboardingProfile.fromJson(profile.toJson());
      expect(decoded.weakestLift, MainLift.bench);
      expect(decoded.equipmentPreference, EquipmentPreference.noPreference);
    });

    test('validates days, session length and priority muscles', () {
      expect(
        () => _profile().copyWith(daysPerWeek: 1).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile().copyWith(daysPerWeek: 7).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile().copyWith(sessionMinutes: 50).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile()
            .copyWith(
              priorityMuscles: const <MuscleGroup>[
                MuscleGroup.chest,
                MuscleGroup.back,
                MuscleGroup.quads,
                MuscleGroup.arms,
                MuscleGroup.core,
              ],
            )
            .validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile()
            .copyWith(
              priorityMuscles: const <MuscleGroup>[
                MuscleGroup.chest,
                MuscleGroup.chest,
              ],
            )
            .validate(),
        throwsArgumentError,
      );
    });

    test('body composition requires a direction and other goals forbid it', () {
      expect(
        () =>
            _profile().copyWith(clearBodyCompositionDirection: true).validate(),
        throwsArgumentError,
      );
      expect(
        () => const OnboardingProfile(
          goal: TrainingGoal.strength,
          bodyCompositionDirection: BodyCompositionDirection.gain,
          experience: ExperienceLevel.beginner,
          daysPerWeek: 3,
          sessionMinutes: 45,
          equipment: EquipmentAccess.fullGym,
        ).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile().copyWith(weakestLift: MainLift.squat).validate(),
        throwsArgumentError,
      );
    });

    test('validates target weight, rate and lift maxes', () {
      expect(
        () => _profile().copyWith(targetWeightKg: 0).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile().copyWith(rateKgPerWeek: 2).validate(),
        throwsArgumentError,
      );
      expect(
        () => _profile()
            .copyWith(liftMaxKg: const LiftMaxes(squatKg: 0))
            .validate(),
        throwsArgumentError,
      );
    });

    test('legacy profile describes the seeded 3-day program', () {
      const profile = OnboardingProfile(
        goal: TrainingGoal.strength,
        experience: ExperienceLevel.intermediate,
        daysPerWeek: 3,
        sessionMinutes: 45,
        equipment: EquipmentAccess.fullGym,
      );
      final legacy = OnboardingProfile.legacy();

      expect(legacy.goal, profile.goal);
      expect(legacy.experience, profile.experience);
      expect(legacy.daysPerWeek, profile.daysPerWeek);
      expect(legacy.sessionMinutes, profile.sessionMinutes);
      expect(legacy.equipment, profile.equipment);
      expect(legacy.completedAt, isNull);
      expect(legacy.generatedProgramId, isNull);
      legacy.validate();
    });
  });

  group('AppSettings onboarding profile', () {
    test('serializes and restores the profile', () {
      final settings = AppSettings(
        onboardingComplete: true,
        onboardingProfile: _profile(),
      );
      final decoded = AppSettings.fromJson(settings.toJson());

      expect(decoded.onboardingComplete, isTrue);
      expect(decoded.onboardingProfile, isNotNull);
      expect(decoded.onboardingProfile!.goal, TrainingGoal.bodyComposition);
      expect(decoded.onboardingProfile!.daysPerWeek, 4);
      expect(decoded.onboardingProfile!.liftMaxKg.deadliftKg, 150);
    });

    test('v1 settings without a profile synthesize the legacy profile', () {
      final decoded = AppSettings.fromJson(<String, dynamic>{
        'unit': 'lb',
        'onboardingComplete': true,
        'userName': 'Mario',
      });

      expect(decoded.onboardingComplete, isTrue);
      expect(decoded.userName, 'Mario');
      final profile = decoded.onboardingProfile!;
      expect(profile.goal, TrainingGoal.strength);
      expect(profile.experience, ExperienceLevel.intermediate);
      expect(profile.daysPerWeek, 3);
      expect(profile.sessionMinutes, 45);
      expect(profile.equipment, EquipmentAccess.fullGym);
    });

    test('users who never onboarded get no profile', () {
      final decoded = AppSettings.fromJson(<String, dynamic>{
        'onboardingComplete': false,
      });
      expect(decoded.onboardingProfile, isNull);
    });

    test('copyWith can set and clear the profile', () {
      final withProfile = const AppSettings().copyWith(
        onboardingProfile: _profile(),
      );
      expect(withProfile.onboardingProfile, isNotNull);
      final cleared = withProfile.copyWith(clearOnboardingProfile: true);
      expect(cleared.onboardingProfile, isNull);
    });
  });

  group('Backup v1 compatibility', () {
    test('a v1 backup without a profile loads for an onboarded user', () {
      final document = BackupDocument(
        exportedAt: DateTime.utc(2026, 11, 26, 12),
        settings: const AppSettings(
          userName: 'Legacy',
          onboardingComplete: true,
        ),
        program: ProgramSeed.powerbuilding(),
        sessions: const <Session>[],
        coachPlans: const <BackupCoachPlan>[],
      );
      final json = document.toJson();
      final settingsJson = Map<String, dynamic>.from(
        json['settings'] as Map<String, dynamic>,
      )..remove('onboardingProfile');
      json['settings'] = settingsJson;

      final decoded = BackupDocument.fromJson(json);
      expect(decoded.settings.onboardingProfile, isNotNull);
      expect(decoded.settings.onboardingProfile!.goal, TrainingGoal.strength);
      expect(decoded.program.id, 'program-powerbuilding-3day');
    });
  });
}
