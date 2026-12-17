import '../models/coach_context.dart';
import '../models/enums.dart';
import '../models/onboarding_profile.dart';
import '../models/program.dart';
import 'exercise_catalog.dart';
import 'program_seed.dart';
import 'training_math.dart';

/// A goal-aware program archetype. Templates and generated programs share this
/// metadata so the UI can explain which goals an archetype supports.
class ProgramArchetype {
  const ProgramArchetype({
    required this.id,
    required this.name,
    required this.goals,
    required this.minDays,
    required this.maxDays,
    this.experienceLevels = const <ExperienceLevel>{
      ExperienceLevel.beginner,
      ExperienceLevel.intermediate,
      ExperienceLevel.advanced,
    },
    this.equipment = const <EquipmentAccess>{
      EquipmentAccess.fullGym,
      EquipmentAccess.homeBasics,
      EquipmentAccess.barbellOnly,
    },
    this.templateId,
  });

  final String id;
  final String name;
  final Set<TrainingGoal> goals;
  final int minDays;
  final int maxDays;
  final Set<ExperienceLevel> experienceLevels;
  final Set<EquipmentAccess> equipment;

  /// Non-null when this archetype is also a selectable [ProgramTemplates] entry.
  final String? templateId;

  bool supports(OnboardingProfile profile) =>
      goals.contains(profile.goal) &&
      profile.daysPerWeek >= minDays &&
      profile.daysPerWeek <= maxDays &&
      experienceLevels.contains(profile.experience) &&
      equipment.contains(profile.equipment);
}

/// Registry of generator archetypes plus the shipped templates tagged by goal.
abstract final class ProgramArchetypes {
  static const String strengthFoundationId = 'strength_foundation';
  static const String hypertrophyFullBodyId = 'hypertrophy_full_body';
  static const String hypertrophyUpperLowerId = 'hypertrophy_upper_lower';
  static const String hypertrophyPplId = 'hypertrophy_ppl';
  static const String bodyCompositionFullBodyId = 'body_composition_full_body';
  static const String bodyCompositionSplitId = 'body_composition_split';
  static const String bodyCompositionUpperLowerId =
      'body_composition_upper_lower';

  static const List<ProgramArchetype> all = <ProgramArchetype>[
    ProgramArchetype(
      id: strengthFoundationId,
      name: 'Strength foundation',
      goals: <TrainingGoal>{TrainingGoal.strength},
      minDays: 2,
      maxDays: 6,
    ),
    ProgramArchetype(
      id: hypertrophyFullBodyId,
      name: 'Hypertrophy full body',
      goals: <TrainingGoal>{TrainingGoal.hypertrophy},
      minDays: 2,
      maxDays: 2,
    ),
    ProgramArchetype(
      id: hypertrophyUpperLowerId,
      name: 'Hypertrophy upper/lower',
      goals: <TrainingGoal>{TrainingGoal.hypertrophy},
      minDays: 3,
      maxDays: 4,
    ),
    ProgramArchetype(
      id: hypertrophyPplId,
      name: 'Hypertrophy push/pull/legs',
      goals: <TrainingGoal>{TrainingGoal.hypertrophy},
      minDays: 5,
      maxDays: 6,
    ),
    ProgramArchetype(
      id: bodyCompositionFullBodyId,
      name: 'Body composition full body',
      goals: <TrainingGoal>{TrainingGoal.bodyComposition},
      minDays: 2,
      maxDays: 2,
    ),
    ProgramArchetype(
      id: bodyCompositionSplitId,
      name: 'Body composition split',
      goals: <TrainingGoal>{TrainingGoal.bodyComposition},
      minDays: 3,
      maxDays: 5,
    ),
    ProgramArchetype(
      id: bodyCompositionUpperLowerId,
      name: 'Body composition upper/lower',
      goals: <TrainingGoal>{TrainingGoal.bodyComposition},
      minDays: 6,
      maxDays: 6,
    ),
    // Shipped templates, tagged for the goal they serve.
    ProgramArchetype(
      id: '5_3_1',
      name: '5/3/1',
      goals: <TrainingGoal>{TrainingGoal.strength},
      minDays: 4,
      maxDays: 4,
      equipment: <EquipmentAccess>{
        EquipmentAccess.fullGym,
        EquipmentAccess.barbellOnly,
      },
      templateId: '5_3_1',
    ),
    ProgramArchetype(
      id: 'gzclp',
      name: 'GZCLP',
      goals: <TrainingGoal>{TrainingGoal.strength},
      minDays: 4,
      maxDays: 4,
      equipment: <EquipmentAccess>{
        EquipmentAccess.fullGym,
        EquipmentAccess.barbellOnly,
      },
      templateId: 'gzclp',
    ),
    ProgramArchetype(
      id: 'block_periodization',
      name: 'Block Periodization',
      goals: <TrainingGoal>{TrainingGoal.strength},
      minDays: 4,
      maxDays: 4,
      equipment: <EquipmentAccess>{
        EquipmentAccess.fullGym,
        EquipmentAccess.barbellOnly,
      },
      templateId: 'block_periodization',
    ),
  ];

  static ProgramArchetype? forProfile(OnboardingProfile profile) {
    for (final archetype in all) {
      if (archetype.templateId == null && archetype.supports(profile)) {
        return archetype;
      }
    }
    return null;
  }

  static ProgramArchetype? byId(String id) {
    for (final archetype in all) {
      if (archetype.id == id) {
        return archetype;
      }
    }
    return null;
  }

  /// Archetypes that explicitly support a goal (templates included).
  static List<ProgramArchetype> forGoal(TrainingGoal goal) => all
      .where((archetype) => archetype.goals.contains(goal))
      .toList(growable: false);
}

/// Outcome of deterministic generation. [program] is always safe to apply.
class ProgramGenerationResult {
  const ProgramGenerationResult({
    required this.program,
    required this.archetypeId,
    this.fallbackUsed = false,
    this.diagnostics = const <String>[],
  });

  final TrainingProgram program;
  final String archetypeId;
  final bool fallbackUsed;
  final List<String> diagnostics;
}

/// Turns validated onboarding answers into a [TrainingProgram].
///
/// The generator is pure, deterministic and offline. It only uses catalog ids,
/// respects the profile's equipment and time budget, and falls back to
/// [ProgramSeed.powerbuilding] if a valid program cannot be produced.
abstract final class ProgramGenerator {
  static TrainingProgram generate({
    required OnboardingProfile profile,
    required TrainingProgram current,
    required Increments increments,
    String locale = 'en',
  }) => generateResult(
    profile: profile,
    current: current,
    increments: increments,
    locale: locale,
  ).program;

  static ProgramGenerationResult generateResult({
    required OnboardingProfile profile,
    required TrainingProgram current,
    required Increments increments,
    String locale = 'en',
  }) {
    final diagnostics = <String>[];
    try {
      profile.validate();
      final archetype = ProgramArchetypes.forProfile(profile);
      if (archetype == null) {
        return _fallback(
          diagnostics,
          'No archetype supports goal ${profile.goal.wire}, '
          '${profile.daysPerWeek} days and ${profile.equipment.wire}.',
        );
      }

      final maxes = _baseMaxes(profile, current);
      final specs = _daySpecs(profile);
      final days = <ProgramDay>[
        for (var index = 0; index < specs.length; index++)
          _buildDay(
            spec: specs[index],
            dayIndex: index,
            profile: profile,
            maxes: maxes,
            increments: increments,
            locale: locale,
          ),
      ];

      final program = TrainingProgram(
        id: _programId(profile),
        name: _programName(profile, locale),
        days: days,
      );
      final issue = _validationIssue(program, profile);
      if (issue != null) {
        return _fallback(diagnostics, issue);
      }
      // Prove the program round-trips through the persisted wire shape.
      TrainingProgram.fromJson(program.toJson());
      return ProgramGenerationResult(
        program: program,
        archetypeId: archetype.id,
      );
    } catch (error) {
      return _fallback(diagnostics, 'Program generation failed: $error');
    }
  }

  static ProgramGenerationResult _fallback(
    List<String> diagnostics,
    String reason,
  ) {
    diagnostics.add(reason);
    return ProgramGenerationResult(
      program: ProgramSeed.powerbuilding(),
      archetypeId: 'seed_fallback',
      fallbackUsed: true,
      diagnostics: List<String>.unmodifiable(diagnostics),
    );
  }

  static String? _validationIssue(
    TrainingProgram program,
    OnboardingProfile profile,
  ) {
    if (program.days.isEmpty) {
      return 'Generated program has no days.';
    }
    final dayIds = <String>{};
    final exerciseIds = <String>{};
    for (final day in program.days) {
      if (!dayIds.add(day.id)) {
        return 'Generated day id ${day.id} is duplicated.';
      }
      if (day.exercises.isEmpty) {
        return 'Generated day ${day.id} has no exercises.';
      }
      if (profile.goal == TrainingGoal.strength && day.mainExercises.isEmpty) {
        return 'Generated strength day ${day.id} has no main lift.';
      }
      for (final exercise in day.exercises) {
        if (!exerciseIds.add(exercise.id)) {
          return 'Generated exercise id ${exercise.id} is duplicated.';
        }
        for (final target in exercise.setTargets) {
          target.validate();
        }
      }
    }
    return null;
  }

  static Map<String, double> _baseMaxes(
    OnboardingProfile profile,
    TrainingProgram current,
  ) {
    const defaults = <String, double>{
      'ex-squat': 75,
      'ex-bench': 75,
      'ex-deadlift': 80,
      'ex-ohp': 40,
    };
    final result = <String, double>{};
    for (final entry in defaults.entries) {
      final fromProfile = profile.liftMaxKg.forExercise(entry.key);
      final fromProgram = _topLoad(current, entry.key);
      result[entry.key] = fromProfile ?? fromProgram ?? entry.value;
    }
    return result;
  }

  static double? _topLoad(TrainingProgram program, String catalogId) {
    double? top;
    for (final day in program.days) {
      for (final exercise in day.exercises) {
        final definition = ExerciseCatalog.forProgramExerciseId(exercise.id);
        if (definition?.id != catalogId) {
          continue;
        }
        for (final target in exercise.setTargets) {
          final load = target.loadKg;
          if (load != null && (top == null || load > top)) {
            top = load;
          }
        }
      }
    }
    return top;
  }

  static String _programId(OnboardingProfile profile) =>
      'program-gen-${profile.goal.wire}-${profile.daysPerWeek}d-'
      '${profile.sessionMinutes}m-${profile.equipment.wire}';

  static String _programName(OnboardingProfile profile, String locale) {
    final days = profile.daysPerWeek;
    if (locale.startsWith('es')) {
      return 'Smart Start · ${_goalLabelEs(profile.goal)} · '
          '$days ${days == 1 ? 'día' : 'días'}';
    }
    return 'Smart Start · ${_goalLabelEn(profile.goal)} · '
        '$days ${days == 1 ? 'day' : 'days'}';
  }

  static String _goalLabelEn(TrainingGoal goal) => switch (goal) {
    TrainingGoal.hypertrophy => 'Hypertrophy',
    TrainingGoal.strength => 'Strength',
    TrainingGoal.bodyComposition => 'Body composition',
  };

  static String _goalLabelEs(TrainingGoal goal) => switch (goal) {
    TrainingGoal.hypertrophy => 'Hipertrofia',
    TrainingGoal.strength => 'Fuerza',
    TrainingGoal.bodyComposition => 'Composición corporal',
  };

  static List<_DaySpec> _daySpecs(OnboardingProfile profile) {
    final days = profile.daysPerWeek;
    switch (profile.goal) {
      case TrainingGoal.strength:
        return _prioritizeWeakestLift(
          _strengthSpecs(days),
          profile.weakestLift,
        );
      case TrainingGoal.hypertrophy:
        return _hypertrophySpecs(days);
      case TrainingGoal.bodyComposition:
        return _bodyCompositionSpecs(days);
    }
  }

  static List<_DaySpec> _prioritizeWeakestLift(
    List<_DaySpec> specs,
    MainLift? weakest,
  ) {
    if (weakest == null) {
      return specs;
    }
    final pattern = switch (weakest) {
      MainLift.squat => _Pattern.squat,
      MainLift.bench => _Pattern.horizontalPush,
      MainLift.deadlift => _Pattern.hinge,
      MainLift.overheadPress => _Pattern.verticalPush,
    };
    final index = specs.indexWhere(
      (spec) => spec.mainPatterns.contains(pattern),
    );
    if (index <= 0) {
      return specs;
    }
    final reordered = List<_DaySpec>.of(specs);
    final preferred = reordered.removeAt(index);
    reordered.insert(0, preferred);
    return reordered;
  }

  static List<_DaySpec> _strengthSpecs(int days) {
    const squat = _DaySpec(
      titleKey: 'strength_squat',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.squat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-leg-press',
        'ex-hamstring-curl',
        'ex-leg-extension',
        'ex-calf-raise',
        'ex-bulgarian-split-squat',
        'ex-glute-bridge',
        'ex-plank',
      ],
    );
    const bench = _DaySpec(
      titleKey: 'strength_bench',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-spoto',
        'ex-barbell-row',
        'ex-chest-supported-row',
        'ex-lat-pulldown',
        'ex-triceps-pushdown',
        'ex-incline-db-press',
        'ex-db-shoulder-press',
        'ex-db-curl',
        'ex-push-up',
        'ex-face-pull',
      ],
    );
    const deadlift = _DaySpec(
      titleKey: 'strength_deadlift',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.hinge],
      accessoryIds: <String>[
        'ex-front-squat',
        'ex-rdl',
        'ex-hamstring-curl',
        'ex-back-extension',
        'ex-plank',
        'ex-farmers-carry',
        'ex-glute-bridge',
        'ex-bulgarian-split-squat',
      ],
    );
    const ohp = _DaySpec(
      titleKey: 'strength_ohp',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.verticalPush],
      accessoryIds: <String>[
        'ex-close-grip-bench',
        'ex-pull-up',
        'ex-cable-lateral-raise',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-db-lateral-raise',
        'ex-push-up',
        'ex-face-pull',
      ],
    );
    const upperBack = _DaySpec(
      titleKey: 'strength_upper_back',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPull],
      accessoryIds: <String>[
        'ex-lat-pulldown',
        'ex-chest-supported-row',
        'ex-face-pull',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-barbell-curl',
        'ex-inverted-row',
        'ex-db-lateral-raise',
      ],
    );
    const lowerAccessory = _DaySpec(
      titleKey: 'strength_lower_accessory',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.frontSquat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-hamstring-curl',
        'ex-leg-extension',
        'ex-calf-raise',
        'ex-bulgarian-split-squat',
        'ex-glute-bridge',
        'ex-plank',
      ],
    );
    switch (days) {
      case 2:
        return <_DaySpec>[
          const _DaySpec(
            titleKey: 'strength_full_a',
            focus: 'full',
            mainPatterns: <_Pattern>[_Pattern.squat, _Pattern.horizontalPush],
            accessoryIds: <String>[
              'ex-rdl',
              'ex-barbell-row',
              'ex-lat-pulldown',
              'ex-triceps-pushdown',
              'ex-ab-wheel',
            ],
          ),
          const _DaySpec(
            titleKey: 'strength_full_b',
            focus: 'full',
            mainPatterns: <_Pattern>[_Pattern.hinge, _Pattern.verticalPush],
            accessoryIds: <String>[
              'ex-front-squat',
              'ex-db-shoulder-press',
              'ex-chest-supported-row',
              'ex-db-curl',
              'ex-calf-raise',
            ],
          ),
        ];
      case 3:
        return <_DaySpec>[squat, bench, deadlift];
      case 4:
        return <_DaySpec>[squat, bench, deadlift, ohp];
      case 5:
        return <_DaySpec>[squat, bench, deadlift, ohp, upperBack];
      default:
        return <_DaySpec>[
          squat,
          bench,
          deadlift,
          ohp,
          upperBack,
          lowerAccessory,
        ];
    }
  }

  static List<_DaySpec> _hypertrophySpecs(int days) {
    const push = _DaySpec(
      titleKey: 'push',
      focus: 'push',
      mainPatterns: <_Pattern>[_Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-incline-db-press',
        'ex-ohp',
        'ex-db-shoulder-press',
        'ex-db-lateral-raise',
        'ex-cable-lateral-raise',
        'ex-triceps-pushdown',
        'ex-close-grip-bench',
        'ex-spoto',
        'ex-barbell-row',
        'ex-barbell-curl',
        'ex-push-up',
      ],
    );
    const pull = _DaySpec(
      titleKey: 'pull',
      focus: 'pull',
      mainPatterns: <_Pattern>[_Pattern.horizontalPull],
      accessoryIds: <String>[
        'ex-lat-pulldown',
        'ex-chest-supported-row',
        'ex-deadlift',
        'ex-rdl',
        'ex-good-morning',
        'ex-pull-up',
        'ex-inverted-row',
        'ex-face-pull',
        'ex-db-curl',
        'ex-barbell-curl',
      ],
    );
    const legs = _DaySpec(
      titleKey: 'legs',
      focus: 'legs',
      mainPatterns: <_Pattern>[_Pattern.squat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-leg-press',
        'ex-leg-extension',
        'ex-hamstring-curl',
        'ex-bulgarian-split-squat',
        'ex-calf-raise',
        'ex-goblet-squat',
        'ex-ab-wheel',
      ],
    );
    const upperA = _DaySpec(
      titleKey: 'upper_a',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-incline-db-press',
        'ex-barbell-row',
        'ex-lat-pulldown',
        'ex-db-shoulder-press',
        'ex-db-lateral-raise',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-face-pull',
      ],
    );
    const lowerA = _DaySpec(
      titleKey: 'lower_a',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.squat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-leg-press',
        'ex-leg-extension',
        'ex-hamstring-curl',
        'ex-calf-raise',
        'ex-bulgarian-split-squat',
        'ex-ab-wheel',
      ],
    );
    const upperB = _DaySpec(
      titleKey: 'upper_b',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPull],
      accessoryIds: <String>[
        'ex-incline-db-press',
        'ex-db-shoulder-press',
        'ex-lat-pulldown',
        'ex-face-pull',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-push-up',
      ],
    );
    const lowerB = _DaySpec(
      titleKey: 'lower_b',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.hinge],
      accessoryIds: <String>[
        'ex-leg-press',
        'ex-leg-extension',
        'ex-hamstring-curl',
        'ex-calf-raise',
        'ex-glute-bridge',
        'ex-hanging-leg-raise',
      ],
    );
    const fullA = _DaySpec(
      titleKey: 'full_a',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.squat, _Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-lat-pulldown',
        'ex-db-shoulder-press',
        'ex-db-curl',
        'ex-ab-wheel',
      ],
    );
    const fullB = _DaySpec(
      titleKey: 'full_b',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.hinge, _Pattern.verticalPush],
      accessoryIds: <String>[
        'ex-leg-press',
        'ex-chest-supported-row',
        'ex-db-lateral-raise',
        'ex-triceps-pushdown',
        'ex-calf-raise',
      ],
    );
    switch (days) {
      case 2:
        return <_DaySpec>[fullA, fullB];
      case 3:
        return <_DaySpec>[push, pull, legs];
      case 4:
        return <_DaySpec>[upperA, lowerA, upperB, lowerB];
      case 5:
        return <_DaySpec>[push, pull, legs, upperA, lowerA];
      default:
        return <_DaySpec>[push, pull, legs, push, pull, legs];
    }
  }

  static List<_DaySpec> _bodyCompositionSpecs(int days) {
    const fullA = _DaySpec(
      titleKey: 'full_a',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.squat, _Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-lat-pulldown',
        'ex-db-shoulder-press',
        'ex-db-curl',
        'ex-ab-wheel',
      ],
    );
    const fullB = _DaySpec(
      titleKey: 'full_b',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.hinge, _Pattern.verticalPush],
      accessoryIds: <String>[
        'ex-leg-press',
        'ex-chest-supported-row',
        'ex-db-lateral-raise',
        'ex-triceps-pushdown',
        'ex-calf-raise',
      ],
    );
    const fullC = _DaySpec(
      titleKey: 'full_c',
      focus: 'full',
      mainPatterns: <_Pattern>[_Pattern.horizontalPull],
      accessoryIds: <String>[
        'ex-goblet-squat',
        'ex-db-shoulder-press',
        'ex-push-up',
        'ex-glute-bridge',
        'ex-plank',
        'ex-farmers-carry',
      ],
    );
    const upperA = _DaySpec(
      titleKey: 'upper_a',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPush],
      accessoryIds: <String>[
        'ex-incline-db-press',
        'ex-barbell-row',
        'ex-lat-pulldown',
        'ex-db-shoulder-press',
        'ex-db-lateral-raise',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-face-pull',
      ],
    );
    const lowerA = _DaySpec(
      titleKey: 'lower_a',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.squat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-leg-press',
        'ex-leg-extension',
        'ex-hamstring-curl',
        'ex-calf-raise',
        'ex-bulgarian-split-squat',
        'ex-ab-wheel',
      ],
    );
    const upperB = _DaySpec(
      titleKey: 'upper_b',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.horizontalPull],
      accessoryIds: <String>[
        'ex-incline-db-press',
        'ex-db-shoulder-press',
        'ex-lat-pulldown',
        'ex-face-pull',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-push-up',
      ],
    );
    const lowerB = _DaySpec(
      titleKey: 'lower_b',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.hinge],
      accessoryIds: <String>[
        'ex-leg-press',
        'ex-leg-extension',
        'ex-hamstring-curl',
        'ex-calf-raise',
        'ex-glute-bridge',
        'ex-hanging-leg-raise',
      ],
    );
    const upperC = _DaySpec(
      titleKey: 'upper_c',
      focus: 'upper',
      mainPatterns: <_Pattern>[_Pattern.verticalPush],
      accessoryIds: <String>[
        'ex-barbell-row',
        'ex-lat-pulldown',
        'ex-db-lateral-raise',
        'ex-triceps-pushdown',
        'ex-db-curl',
        'ex-push-up',
      ],
    );
    const lowerC = _DaySpec(
      titleKey: 'lower_c',
      focus: 'lower',
      mainPatterns: <_Pattern>[_Pattern.frontSquat],
      accessoryIds: <String>[
        'ex-rdl',
        'ex-leg-press',
        'ex-hamstring-curl',
        'ex-calf-raise',
        'ex-bulgarian-split-squat',
        'ex-plank',
      ],
    );
    const conditioning = _DaySpec(
      titleKey: 'conditioning',
      focus: 'conditioning',
      accessoryIds: <String>[
        'ex-front-squat',
        'ex-barbell-row',
        'ex-rdl',
        'ex-push-up',
        'ex-inverted-row',
        'ex-goblet-squat',
        'ex-glute-bridge',
        'ex-plank',
        'ex-farmers-carry',
        'ex-hanging-leg-raise',
      ],
    );
    switch (days) {
      case 2:
        return <_DaySpec>[fullA, fullB];
      case 3:
        return <_DaySpec>[fullA, fullB, fullC];
      case 4:
        return <_DaySpec>[upperA, lowerA, upperB, lowerB];
      case 5:
        return <_DaySpec>[fullA, upperA, lowerA, fullB, conditioning];
      default:
        return <_DaySpec>[upperA, lowerA, upperB, lowerB, upperC, lowerC];
    }
  }

  static ProgramDay _buildDay({
    required _DaySpec spec,
    required int dayIndex,
    required OnboardingProfile profile,
    required Map<String, double> maxes,
    required Increments increments,
    required String locale,
  }) {
    final assignments = <_ExerciseAssignment>[];
    final usedIds = <String>{};
    for (final pattern in spec.mainPatterns) {
      final definition = _mainFor(pattern, profile.equipment);
      if (definition != null && usedIds.add(definition.id)) {
        assignments.add(
          _ExerciseAssignment(definition: definition, role: ExerciseRole.main),
        );
      }
    }

    final target = _exerciseTarget(profile.sessionMinutes);
    final accessorySlots = target - assignments.length;
    if (accessorySlots > 0) {
      final accessories = _orderedAccessories(spec, profile, usedIds);
      for (final definition in accessories) {
        if (assignments.length >= target) {
          break;
        }
        if (usedIds.add(definition.id)) {
          assignments.add(
            _ExerciseAssignment(
              definition: definition,
              role: ExerciseRole.accessory,
            ),
          );
        }
      }
    }

    // A day must always have at least two exercises; fill from the catalog when
    // a narrow equipment filter left too few.
    for (final definition in ExerciseCatalog.availableFor(profile.equipment)) {
      if (assignments.length >= 2) {
        break;
      }
      if (usedIds.add(definition.id)) {
        assignments.add(
          _ExerciseAssignment(
            definition: definition,
            role: ExerciseRole.accessory,
          ),
        );
      }
    }

    final exercises = <ProgramExercise>[
      for (var index = 0; index < assignments.length; index++)
        _buildExercise(
          assignment: assignments[index],
          dayIndex: dayIndex,
          exerciseIndex: index,
          profile: profile,
          maxes: maxes,
          increments: increments,
          locale: locale,
        ),
    ];

    if (profile.goal == TrainingGoal.bodyComposition &&
        profile.sessionMinutes >= 45) {
      if (exercises.isNotEmpty) {
        exercises[exercises.length - 1] = exercises.last.copyWith(
          notes: locale.startsWith('es')
              ? 'Opcional: termina con 10–15 minutos de cardio suave.'
              : 'Optional: finish with 10–15 minutes of easy cardio.',
        );
      }
    }

    return ProgramDay(
      id: 'gen-day-${dayIndex + 1}',
      title: _dayTitle(spec.titleKey, locale),
      focus: spec.focus,
      exercises: exercises,
    );
  }

  static ProgramExercise _buildExercise({
    required _ExerciseAssignment assignment,
    required int dayIndex,
    required int exerciseIndex,
    required OnboardingProfile profile,
    required Map<String, double> maxes,
    required Increments increments,
    required String locale,
  }) {
    final definition = assignment.definition;
    final isMain = assignment.role == ExerciseRole.main;
    final scheme = isMain
        ? _mainScheme(profile.goal, profile.experience)
        : _accessoryScheme(profile.goal, profile.experience);
    final sets = profile.goal == TrainingGoal.strength && isMain
        ? _strengthMainSetTargets(
            definition: definition,
            profile: profile,
            maxes: maxes,
            increments: increments,
            sets: scheme.sets,
            reps: scheme.reps,
            pct: scheme.pct,
          )
        : <SetTarget>[
            for (var index = 0; index < scheme.sets; index++)
              SetTarget(
                reps: scheme.reps,
                repsMax: scheme.repsMax,
                loadKg: _loadFor(
                  definition: definition,
                  profile: profile,
                  isMain: isMain,
                  pct: scheme.pct,
                  maxes: maxes,
                  increments: increments,
                ),
              ),
          ];
    return ProgramExercise(
      id: 'gen-ex-${dayIndex + 1}-${exerciseIndex + 1}-${definition.id}',
      name: definition.nameFor(locale),
      role: assignment.role,
      setTargets: sets,
    );
  }

  static List<SetTarget> _strengthMainSetTargets({
    required ExerciseDefinition definition,
    required OnboardingProfile profile,
    required Map<String, double> maxes,
    required Increments increments,
    required int sets,
    required int reps,
    required double pct,
  }) {
    final load = _loadFor(
      definition: definition,
      profile: profile,
      isMain: true,
      pct: pct,
      maxes: maxes,
      increments: increments,
    );
    return <SetTarget>[
      for (var index = 0; index < sets; index++)
        SetTarget(reps: reps, loadKg: load),
    ];
  }

  static double? _loadFor({
    required ExerciseDefinition definition,
    required OnboardingProfile profile,
    required bool isMain,
    required double pct,
    required Map<String, double> maxes,
    required Increments increments,
  }) {
    if (definition.isBodyweight) {
      return null;
    }
    final increment = increments.forExercise(definition.id, definition.name);
    if (isMain) {
      final max = maxes[definition.id];
      if (max != null) {
        return TrainingMath.roundToIncrement(max * pct / 100, increment);
      }
    }
    final base = definition.defaultLoadKg;
    if (base == null) {
      return null;
    }
    final factor = _loadFactor(profile.goal, profile.experience);
    return TrainingMath.roundToIncrement(base * factor, increment);
  }

  static double _loadFactor(TrainingGoal goal, ExperienceLevel experience) {
    final factors = switch (goal) {
      TrainingGoal.strength => switch (experience) {
        ExperienceLevel.beginner => 0.9,
        ExperienceLevel.intermediate => 1.0,
        ExperienceLevel.advanced => 1.05,
      },
      TrainingGoal.hypertrophy => switch (experience) {
        ExperienceLevel.beginner => 0.9,
        ExperienceLevel.intermediate => 1.0,
        ExperienceLevel.advanced => 1.1,
      },
      TrainingGoal.bodyComposition => switch (experience) {
        ExperienceLevel.beginner => 0.85,
        ExperienceLevel.intermediate => 0.95,
        ExperienceLevel.advanced => 1.05,
      },
    };
    return factors;
  }

  static _Scheme _mainScheme(TrainingGoal goal, ExperienceLevel experience) {
    if (goal == TrainingGoal.strength) {
      return switch (experience) {
        ExperienceLevel.beginner => const _Scheme(
          sets: 3,
          reps: 5,
          pct: 70,
          repsMax: null,
        ),
        ExperienceLevel.intermediate => const _Scheme(
          sets: 4,
          reps: 5,
          pct: 75,
          repsMax: null,
        ),
        ExperienceLevel.advanced => const _Scheme(
          sets: 5,
          reps: 5,
          pct: 80,
          repsMax: null,
        ),
      };
    }
    if (goal == TrainingGoal.hypertrophy) {
      return switch (experience) {
        ExperienceLevel.beginner => const _Scheme(
          sets: 3,
          reps: 8,
          pct: 60,
          repsMax: null,
        ),
        ExperienceLevel.intermediate => const _Scheme(
          sets: 4,
          reps: 8,
          pct: 65,
          repsMax: null,
        ),
        ExperienceLevel.advanced => const _Scheme(
          sets: 4,
          reps: 10,
          pct: 70,
          repsMax: null,
        ),
      };
    }
    return switch (experience) {
      ExperienceLevel.beginner => const _Scheme(
        sets: 3,
        reps: 10,
        pct: 55,
        repsMax: null,
      ),
      ExperienceLevel.intermediate => const _Scheme(
        sets: 4,
        reps: 10,
        pct: 60,
        repsMax: null,
      ),
      ExperienceLevel.advanced => const _Scheme(
        sets: 4,
        reps: 12,
        pct: 65,
        repsMax: null,
      ),
    };
  }

  static _Scheme _accessoryScheme(
    TrainingGoal goal,
    ExperienceLevel experience,
  ) {
    if (goal == TrainingGoal.strength) {
      return switch (experience) {
        ExperienceLevel.beginner => const _Scheme(
          sets: 2,
          reps: 8,
          pct: 0,
          repsMax: 10,
        ),
        ExperienceLevel.intermediate => const _Scheme(
          sets: 3,
          reps: 10,
          pct: 0,
          repsMax: 12,
        ),
        ExperienceLevel.advanced => const _Scheme(
          sets: 4,
          reps: 10,
          pct: 0,
          repsMax: 12,
        ),
      };
    }
    if (goal == TrainingGoal.hypertrophy) {
      return switch (experience) {
        ExperienceLevel.beginner => const _Scheme(
          sets: 3,
          reps: 10,
          pct: 0,
          repsMax: 12,
        ),
        ExperienceLevel.intermediate => const _Scheme(
          sets: 3,
          reps: 12,
          pct: 0,
          repsMax: 15,
        ),
        ExperienceLevel.advanced => const _Scheme(
          sets: 4,
          reps: 12,
          pct: 0,
          repsMax: 15,
        ),
      };
    }
    return switch (experience) {
      ExperienceLevel.beginner => const _Scheme(
        sets: 2,
        reps: 12,
        pct: 0,
        repsMax: 15,
      ),
      ExperienceLevel.intermediate => const _Scheme(
        sets: 3,
        reps: 15,
        pct: 0,
        repsMax: 20,
      ),
      ExperienceLevel.advanced => const _Scheme(
        sets: 4,
        reps: 15,
        pct: 0,
        repsMax: 20,
      ),
    };
  }

  static const List<String> _fallbackAccessoryIds = <String>[
    // Barbell variations.
    'ex-front-squat',
    'ex-rdl',
    'ex-good-morning',
    'ex-barbell-row',
    'ex-close-grip-bench',
    'ex-spoto',
    'ex-ohp',
    'ex-barbell-curl',
    'ex-pause-squat',
    // Dumbbells and bodyweight.
    'ex-goblet-squat',
    'ex-db-rdl',
    'ex-db-bench-press',
    'ex-db-row',
    'ex-db-shoulder-press',
    'ex-db-curl',
    'ex-bulgarian-split-squat',
    'ex-glute-bridge',
    'ex-plank',
    'ex-push-up',
    'ex-inverted-row',
    'ex-pull-up',
    // Machines and cables.
    'ex-leg-press',
    'ex-hamstring-curl',
    'ex-leg-extension',
    'ex-calf-raise',
    'ex-lat-pulldown',
    'ex-chest-supported-row',
    'ex-triceps-pushdown',
    'ex-face-pull',
    'ex-cable-lateral-raise',
  ];

  static int _exerciseTarget(int sessionMinutes) => switch (sessionMinutes) {
    30 => 3,
    45 => 4,
    60 => 5,
    _ => 7,
  };

  static ExerciseDefinition? _mainFor(
    _Pattern pattern,
    EquipmentAccess equipment,
  ) {
    final home = equipment == EquipmentAccess.homeBasics;
    final id = switch (pattern) {
      _Pattern.squat => home ? 'ex-goblet-squat' : 'ex-squat',
      _Pattern.hinge => home ? 'ex-db-rdl' : 'ex-deadlift',
      _Pattern.horizontalPush => home ? 'ex-db-bench-press' : 'ex-bench',
      _Pattern.verticalPush => home ? 'ex-db-shoulder-press' : 'ex-ohp',
      _Pattern.horizontalPull => home ? 'ex-db-row' : 'ex-barbell-row',
      _Pattern.frontSquat => home ? 'ex-goblet-squat' : 'ex-front-squat',
    };
    final definition = ExerciseCatalog.byId(id);
    return definition != null && definition.availableFor(equipment)
        ? definition
        : null;
  }

  static List<ExerciseDefinition> _orderedAccessories(
    _DaySpec spec,
    OnboardingProfile profile,
    Set<String> usedIds,
  ) {
    final indexed = <({int index, ExerciseDefinition definition})>[];
    for (var index = 0; index < spec.accessoryIds.length; index++) {
      final definition = ExerciseCatalog.byId(spec.accessoryIds[index]);
      if (definition == null ||
          !definition.availableFor(profile.equipment) ||
          usedIds.contains(definition.id)) {
        continue;
      }
      indexed.add((index: index, definition: definition));
    }
    indexed.sort((a, b) {
      final priorityA = _priorityIndex(a.definition, profile.priorityMuscles);
      final priorityB = _priorityIndex(b.definition, profile.priorityMuscles);
      if (priorityA != priorityB) {
        return priorityA.compareTo(priorityB);
      }
      final preferenceA = _preferenceRank(
        a.definition,
        profile.equipmentPreference,
      );
      final preferenceB = _preferenceRank(
        b.definition,
        profile.equipmentPreference,
      );
      if (preferenceA != preferenceB) {
        return preferenceA.compareTo(preferenceB);
      }
      return a.index.compareTo(b.index);
    });
    final ordered = indexed
        .map((entry) => entry.definition)
        .toList(growable: false);
    if (ordered.length >= 7) {
      return ordered;
    }
    // Fill a short day (narrow equipment or a small spec list) with safe
    // accessories from the same equipment mode. Main lifts stay mains.
    final result = List<ExerciseDefinition>.of(ordered);
    for (final id in _fallbackAccessoryIds) {
      if (result.length >= 7) {
        break;
      }
      final definition = ExerciseCatalog.byId(id);
      if (definition == null ||
          !definition.availableFor(profile.equipment) ||
          usedIds.contains(definition.id) ||
          result.any((entry) => entry.id == definition.id)) {
        continue;
      }
      result.add(definition);
    }
    return result;
  }

  static int _preferenceRank(
    ExerciseDefinition definition,
    EquipmentPreference preference,
  ) {
    switch (preference) {
      case EquipmentPreference.noPreference:
        return 0;
      case EquipmentPreference.freeWeights:
        if (definition.equipment.contains(EquipmentAccess.barbellOnly) ||
            definition.equipment.contains(EquipmentAccess.homeBasics)) {
          return 0;
        }
        return definition.isBodyweight ? 1 : 2;
      case EquipmentPreference.machines:
        if (definition.isBodyweight) {
          return 1;
        }
        final machineOnly =
            definition.equipment.length == 1 &&
            definition.equipment.contains(EquipmentAccess.fullGym);
        return machineOnly ? 0 : 2;
    }
  }

  static int _priorityIndex(
    ExerciseDefinition definition,
    List<MuscleGroup> priorities,
  ) {
    for (var index = 0; index < priorities.length; index++) {
      if (definition.involves(priorities[index])) {
        return index;
      }
    }
    return priorities.length + 100;
  }

  static String _dayTitle(String key, String locale) {
    const titles = <String, ({String en, String es})>{
      'strength_squat': (
        en: 'Squat & Lower Body',
        es: 'Sentadilla y tren inferior',
      ),
      'strength_bench': (en: 'Bench & Upper Body', es: 'Banca y tren superior'),
      'strength_deadlift': (
        en: 'Deadlift & Shoulders',
        es: 'Peso muerto y hombros',
      ),
      'strength_ohp': (en: 'Overhead Press', es: 'Press militar'),
      'strength_upper_back': (en: 'Upper Back & Arms', es: 'Espalda y brazos'),
      'strength_lower_accessory': (
        en: 'Lower Body Accessories',
        es: 'Accesorios de tren inferior',
      ),
      'strength_full_a': (en: 'Squat & Bench', es: 'Sentadilla y banca'),
      'strength_full_b': (en: 'Deadlift & Press', es: 'Peso muerto y press'),
      'push': (en: 'Push', es: 'Empuje'),
      'pull': (en: 'Pull', es: 'Tirón'),
      'legs': (en: 'Legs', es: 'Piernas'),
      'upper_a': (en: 'Upper A', es: 'Tren superior A'),
      'upper_b': (en: 'Upper B', es: 'Tren superior B'),
      'upper_c': (en: 'Upper C', es: 'Tren superior C'),
      'lower_a': (en: 'Lower A', es: 'Tren inferior A'),
      'lower_b': (en: 'Lower B', es: 'Tren inferior B'),
      'lower_c': (en: 'Lower C', es: 'Tren inferior C'),
      'full_a': (en: 'Full Body A', es: 'Cuerpo completo A'),
      'full_b': (en: 'Full Body B', es: 'Cuerpo completo B'),
      'full_c': (en: 'Full Body C', es: 'Cuerpo completo C'),
      'conditioning': (en: 'Conditioning', es: 'Acondicionamiento'),
    };
    final title = titles[key]!;
    return locale.startsWith('es') ? title.es : title.en;
  }
}

class _DaySpec {
  const _DaySpec({
    required this.titleKey,
    required this.focus,
    this.mainPatterns = const <_Pattern>[],
    this.accessoryIds = const <String>[],
  });

  final String titleKey;
  final String focus;
  final List<_Pattern> mainPatterns;
  final List<String> accessoryIds;
}

enum _Pattern {
  squat,
  hinge,
  horizontalPush,
  verticalPush,
  horizontalPull,
  frontSquat,
}

class _ExerciseAssignment {
  const _ExerciseAssignment({required this.definition, required this.role});

  final ExerciseDefinition definition;
  final ExerciseRole role;
}

class _Scheme {
  const _Scheme({
    required this.sets,
    required this.reps,
    required this.pct,
    this.repsMax,
  });

  final int sets;
  final int reps;
  final double pct;
  final int? repsMax;
}
