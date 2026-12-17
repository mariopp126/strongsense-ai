import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:strongsense_core/strongsense_core.dart';

import '../../core/theme/ss_colors.dart';
import '../../core/widgets/ss_card.dart';
import '../../l10n/app_localizations.dart';
import '../../state/providers.dart';
import 'program_preview_dialog.dart';

/// Smart Start: a goal-branching wizard that ends with a generated program.
///
/// In [editMode] the answers are pre-filled and applying a program goes through
/// an explicit replace/keep preview (see [showProgramPreviewDialog]).
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.editMode = false});

  final bool editMode;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  static const int _stepCount = 6;

  late final TextEditingController _nameController;
  late final TextEditingController _weightController;
  late final TextEditingController _squatController;
  late final TextEditingController _benchController;
  late final TextEditingController _deadliftController;
  late final TextEditingController _targetWeightController;
  late final TextEditingController _rateController;

  Unit _unit = Unit.kg;
  TrainingGoal? _goal;
  ExperienceLevel? _experience;
  int _days = 3;
  int _minutes = 45;
  EquipmentAccess _equipment = EquipmentAccess.fullGym;
  final Set<MuscleGroup> _priorityMuscles = <MuscleGroup>{};
  EquipmentPreference _equipmentPreference = EquipmentPreference.noPreference;
  MainLift? _weakestLift;
  DateTime? _meetDate;
  BodyCompositionDirection? _direction;
  final Set<PainArea> _painAreas = <PainArea>{};

  int _step = 0;
  bool _saving = false;
  String? _error;
  TrainingProgram? _refinedProgram;
  String? _aiNotice;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsControllerProvider);
    final profile = settings.onboardingProfile;
    _unit = settings.unit;
    _nameController = TextEditingController(text: settings.userName);
    _weightController = TextEditingController(
      text: _formatOptional(settings.bodyWeightKg),
    );
    _squatController = TextEditingController(
      text: _formatOptional(profile?.liftMaxKg.squatKg),
    );
    _benchController = TextEditingController(
      text: _formatOptional(profile?.liftMaxKg.benchKg),
    );
    _deadliftController = TextEditingController(
      text: _formatOptional(profile?.liftMaxKg.deadliftKg),
    );
    _targetWeightController = TextEditingController(
      text: _formatOptional(profile?.targetWeightKg),
    );
    _rateController = TextEditingController(
      text: profile?.rateKgPerWeek == null
          ? ''
          : _formatOptional(profile!.rateKgPerWeek!.abs()),
    );
    if (profile != null) {
      _goal = profile.goal;
      _experience = profile.experience;
      _days = profile.daysPerWeek;
      _minutes = profile.sessionMinutes;
      _equipment = profile.equipment;
      _priorityMuscles.addAll(profile.priorityMuscles);
      _equipmentPreference = profile.equipmentPreference;
      _weakestLift = profile.weakestLift;
      _meetDate = profile.meetDate;
      _direction = profile.bodyCompositionDirection;
      _painAreas.addAll(profile.painAreas);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _weightController.dispose();
    _squatController.dispose();
    _benchController.dispose();
    _deadliftController.dispose();
    _targetWeightController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  bool get _isBodyComposition => _goal == TrainingGoal.bodyComposition;

  static String _formatOptional(double? value) {
    if (value == null) {
      return '';
    }
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(1);
  }

  static double? _parseOptional(TextEditingController controller) {
    final text = controller.text.trim().replaceAll(',', '.');
    if (text.isEmpty) {
      return null;
    }
    return double.tryParse(text);
  }

  String? _validateStep() {
    final l10n = AppLocalizations.of(context);
    switch (_step) {
      case 0:
        final bodyWeight = _parseOptional(_weightController);
        if (_weightController.text.trim().isNotEmpty &&
            (bodyWeight == null || bodyWeight <= 0)) {
          return l10n.onboardingErrorMax;
        }
        return null;
      case 1:
        return _goal == null ? l10n.onboardingErrorGoal : null;
      case 2:
        return _experience == null ? l10n.onboardingErrorExperience : null;
      case 3:
        return null;
      case 4:
        if (_goal == TrainingGoal.strength) {
          for (final controller in <TextEditingController>[
            _squatController,
            _benchController,
            _deadliftController,
          ]) {
            final value = _parseOptional(controller);
            if (controller.text.trim().isNotEmpty &&
                (value == null || value <= 0)) {
              return l10n.onboardingErrorMax;
            }
          }
        }
        if (_isBodyComposition) {
          if (_direction == null) {
            return l10n.onboardingErrorDirection;
          }
          final target = _parseOptional(_targetWeightController);
          if (_targetWeightController.text.trim().isNotEmpty &&
              (target == null || target <= 0)) {
            return l10n.onboardingErrorTargetWeight;
          }
          final rate = _parseOptional(_rateController);
          if (_rateController.text.trim().isNotEmpty &&
              (rate == null || rate < 0.1 || rate > 1.5)) {
            return l10n.onboardingErrorRate;
          }
        }
        return null;
      default:
        return null;
    }
  }

  void _next() {
    final error = _validateStep();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    setState(() {
      _error = null;
      _aiNotice = null;
      _refinedProgram = null;
      if (_step < _stepCount - 1) {
        _step += 1;
      }
    });
  }

  void _back() {
    if (_step > 0) {
      setState(() {
        _error = null;
        _step -= 1;
      });
      return;
    }
    if (widget.editMode) {
      Navigator.of(context).pop();
    }
  }

  void _nextOrFinish() {
    if (_step == _stepCount - 1) {
      unawaited(_finish());
      return;
    }
    _next();
  }

  OnboardingProfile _buildProfile() {
    final direction = _isBodyComposition ? _direction : null;
    final rate = _parseOptional(_rateController);
    final signedRate = rate == null
        ? null
        : (direction == BodyCompositionDirection.lose
              ? -rate.abs()
              : rate.abs());
    return OnboardingProfile(
      goal: _goal!,
      bodyCompositionDirection: direction,
      experience: _experience!,
      daysPerWeek: _days,
      sessionMinutes: _minutes,
      equipment: _equipment,
      targetWeightKg: _isBodyComposition
          ? _parseOptional(_targetWeightController)
          : null,
      rateKgPerWeek: _isBodyComposition ? signedRate : null,
      liftMaxKg: LiftMaxes(
        squatKg: _parseOptional(_squatController),
        benchKg: _parseOptional(_benchController),
        deadliftKg: _parseOptional(_deadliftController),
      ),
      priorityMuscles: _goal == TrainingGoal.hypertrophy
          ? MuscleGroup.values
                .where(_priorityMuscles.contains)
                .toList(growable: false)
          : const <MuscleGroup>[],
      equipmentPreference: _goal == TrainingGoal.hypertrophy
          ? _equipmentPreference
          : EquipmentPreference.noPreference,
      weakestLift: _goal == TrainingGoal.strength ? _weakestLift : null,
      painAreas: PainArea.values
          .where(_painAreas.contains)
          .toList(growable: false),
      meetDate: _goal == TrainingGoal.strength ? _meetDate : null,
      completedAt: DateTime.now(),
    );
  }

  ProgramGenerationResult _generation() {
    final settings = ref.read(settingsControllerProvider);
    final current = ref.read(programControllerProvider);
    return ProgramGenerator.generateResult(
      profile: _buildProfile(),
      current: current,
      increments: settings.increments,
      locale: settings.language,
    );
  }

  Future<void> _finish() async {
    final error = _validateStep();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final l10n = AppLocalizations.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final settings = ref.read(settingsControllerProvider);
      final currentProgram = ref.read(programControllerProvider);
      final baseProfile = _buildProfile();
      final generated = ProgramGenerator.generateResult(
        profile: baseProfile,
        current: currentProgram,
        increments: settings.increments,
        locale: settings.language,
      );
      final program = _refinedProgram ?? generated.program;
      final bodyWeight = _parseOptional(_weightController);
      final generatedProfile = baseProfile.copyWith(
        generatedProgramId: program.id,
        generatedProgramHash: ProgramFingerprint.of(program),
      );
      final nextSettings = settings.copyWith(
        userName: _nameController.text.trim(),
        unit: _unit,
        bodyWeightKg: bodyWeight,
        clearBodyWeight: bodyWeight == null,
        onboardingComplete: true,
        onboardingProfile: generatedProfile,
      );

      if (!widget.editMode) {
        await ref
            .read(onboardingRepositoryProvider)
            .save(settings: nextSettings, program: program);
        ref.read(settingsControllerProvider.notifier).replace(nextSettings);
        ref.read(programControllerProvider.notifier).replace(program);
        if (mounted) {
          final router = GoRouter.maybeOf(context);
          if (router != null) {
            router.go('/');
          } else {
            Navigator.of(context).maybePop();
          }
        }
        return;
      }

      final previewProfile = settings.onboardingProfile ?? baseProfile;
      if (mounted) {
        setState(() => _saving = false);
      }
      final choice = await showProgramPreviewDialog(
        context,
        program: program,
        current: currentProgram,
        profile: previewProfile,
      );
      if (!mounted || choice == null || choice == ProgramApplyChoice.cancel) {
        if (mounted) {
          setState(() => _saving = false);
        }
        return;
      }

      if (choice == ProgramApplyChoice.replace) {
        await ref
            .read(onboardingRepositoryProvider)
            .save(settings: nextSettings, program: program);
        ref.read(settingsControllerProvider.notifier).replace(nextSettings);
        ref.read(programControllerProvider.notifier).replace(program);
        if (mounted) {
          Navigator.of(context).pop(ProgramApplyChoice.replace);
        }
        return;
      }

      // Keep the current program: save the edited profile but preserve the
      // fingerprint of the program that is still active.
      final keepProfile = baseProfile.copyWith(
        generatedProgramId: settings.onboardingProfile?.generatedProgramId,
        generatedProgramHash: settings.onboardingProfile?.generatedProgramHash,
      );
      final keepSettings = nextSettings.copyWith(
        onboardingProfile: keepProfile,
      );
      await ref.read(onboardingRepositoryProvider).saveSettings(keepSettings);
      ref.read(settingsControllerProvider.notifier).replace(keepSettings);
      if (mounted) {
        Navigator.of(context).pop(ProgramApplyChoice.keep);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '${l10n.previewFailed}: $error';
        });
      }
    }
  }

  Future<void> _improveWithAi() async {
    setState(() {
      _aiNotice = null;
      _saving = true;
    });
    try {
      final settings = ref.read(settingsControllerProvider);
      final current = ref.read(programControllerProvider);
      final profile = _buildProfile();
      final fallback = ProgramGenerator.generate(
        profile: profile,
        current: current,
        increments: settings.increments,
        locale: settings.language,
      );
      final result = await ref
          .read(coachServiceProvider)
          .refineProgram(profile, fallback);
      if (!mounted) {
        return;
      }
      setState(() {
        _saving = false;
        _refinedProgram = result.program;
        _aiNotice = result.aiUsed
            ? AppLocalizations.of(context).onboardingAiImproved
            : AppLocalizations.of(context).onboardingAiUnavailable;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _aiNotice = AppLocalizations.of(context).onboardingAiUnavailable;
        });
      }
    }
  }

  Future<void> _pickMeetDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _meetDate ?? now.add(const Duration(days: 90)),
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      setState(() => _meetDate = picked);
    }
  }

  void _togglePriority(MuscleGroup muscle, bool selected) {
    final l10n = AppLocalizations.of(context);
    if (selected && _priorityMuscles.length >= 4) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.onboardingPriorityLimit)));
      return;
    }
    setState(() {
      if (selected) {
        _priorityMuscles.add(muscle);
      } else {
        _priorityMuscles.remove(muscle);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editMode ? l10n.onboardingEditTitle : l10n.appName),
        leading: (_step > 0 || widget.editMode)
            ? IconButton(
                key: const ValueKey<String>('wizard-close'),
                icon: Icon(_step > 0 ? Icons.arrow_back_rounded : Icons.close),
                onPressed: _saving ? null : _back,
                tooltip: l10n.back,
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            LinearProgressIndicator(
              value: (_step + 1) / _stepCount,
              minHeight: 4,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                SsSpacing.xl,
                SsSpacing.sm,
                SsSpacing.xl,
                0,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l10n.onboardingStepOf(_step + 1, _stepCount),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(SsSpacing.xl),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: SsSpacing.mobileMaxWidth,
                    ),
                    child: _buildStep(l10n, theme, settings),
                  ),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(SsSpacing.xl),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: SsSpacing.mobileMaxWidth,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (_error != null) ...<Widget>[
                        Text(
                          _error!,
                          key: const ValueKey<String>('wizard-error'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: SsSpacing.sm),
                      ],
                      _bottomActions(l10n),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomActions(AppLocalizations l10n) {
    final backVisible = _step > 0 || widget.editMode;
    final stack = backVisible && MediaQuery.sizeOf(context).width < 540;
    if (stack) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _primaryAction(l10n),
          if (backVisible) ...<Widget>[
            const SizedBox(height: SsSpacing.sm),
            _backAction(l10n),
          ],
        ],
      );
    }
    return Row(
      children: <Widget>[
        if (backVisible) ...<Widget>[
          Expanded(child: _backAction(l10n)),
          const SizedBox(width: SsSpacing.md),
        ],
        Expanded(flex: 2, child: _primaryAction(l10n)),
      ],
    );
  }

  Widget _primaryAction(AppLocalizations l10n) {
    return FilledButton(
      key: ValueKey<String>(
        _step == _stepCount - 1 ? 'wizard-finish' : 'wizard-continue',
      ),
      onPressed: _saving ? null : _nextOrFinish,
      child: _saving
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Text(
              _step == _stepCount - 1
                  ? l10n.onboardingFinish
                  : _step == 0
                  ? l10n.onboardingStart
                  : l10n.continueLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
    );
  }

  Widget _backAction(AppLocalizations l10n) {
    return OutlinedButton(
      key: const ValueKey<String>('wizard-back'),
      onPressed: _saving ? null : _back,
      child: Text(
        l10n.back,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
      ),
    );
  }

  Widget _buildStep(
    AppLocalizations l10n,
    ThemeData theme,
    AppSettings settings,
  ) {
    switch (_step) {
      case 0:
        return _accountStep(l10n, theme);
      case 1:
        return _goalStep(l10n, theme);
      case 2:
        return _experienceStep(l10n, theme);
      case 3:
        return _scheduleStep(l10n, theme);
      case 4:
        return _branchStep(l10n, theme);
      default:
        return _reviewStep(l10n, theme, settings);
    }
  }

  Widget _accountStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: SsColors.slate900,
                borderRadius: BorderRadius.circular(SsSpacing.radiusMd),
              ),
              child: const Icon(
                Icons.fitness_center_rounded,
                color: SsColors.emerald400,
              ),
            ),
            const SizedBox(width: SsSpacing.md),
            Expanded(
              child: Text(
                l10n.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: SsSpacing.section),
        Text(
          widget.editMode ? l10n.onboardingEditTitle : l10n.onboardingTitle,
          style: theme.textTheme.displaySmall?.copyWith(height: 1.1),
        ),
        const SizedBox(height: SsSpacing.md),
        Text(
          widget.editMode ? l10n.onboardingEditBody : l10n.onboardingBody,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: SsSpacing.section),
        Text(l10n.onboardingName, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        TextField(
          key: const ValueKey<String>('onboarding-name'),
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: l10n.onboardingNameHint,
            prefixIcon: const Icon(Icons.person_outline_rounded),
          ),
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(l10n.onboardingUnits, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        SegmentedButton<Unit>(
          segments: const <ButtonSegment<Unit>>[
            ButtonSegment<Unit>(
              value: Unit.kg,
              label: Text('kg'),
              icon: Icon(Icons.scale_outlined, size: 16),
            ),
            ButtonSegment<Unit>(
              value: Unit.lb,
              label: Text('lb'),
              icon: Icon(Icons.fitness_center, size: 16),
            ),
          ],
          selected: <Unit>{_unit},
          onSelectionChanged: (selection) =>
              setState(() => _unit = selection.first),
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(l10n.onboardingBodyweight, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        TextField(
          key: const ValueKey<String>('onboarding-bodyweight'),
          controller: _weightController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            hintText: l10n.onboardingBodyweightHint,
            suffixText: _unit.wire,
            prefixIcon: const Icon(Icons.monitor_weight_outlined),
          ),
        ),
      ],
    );
  }

  Widget _goalStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.onboardingGoalTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: SsSpacing.sm),
        Text(
          l10n.onboardingGoalBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.xl),
        _optionTile<TrainingGoal>(
          key: const ValueKey<String>('goal-hypertrophy'),
          value: TrainingGoal.hypertrophy,
          groupValue: _goal,
          title: l10n.goalHypertrophy,
          body: l10n.goalHypertrophyBody,
          icon: Icons.fitness_center_rounded,
          onChanged: (value) => setState(() => _goal = value),
        ),
        _optionTile<TrainingGoal>(
          key: const ValueKey<String>('goal-strength'),
          value: TrainingGoal.strength,
          groupValue: _goal,
          title: l10n.goalStrength,
          body: l10n.goalStrengthBody,
          icon: Icons.bolt_rounded,
          onChanged: (value) => setState(() => _goal = value),
        ),
        _optionTile<TrainingGoal>(
          key: const ValueKey<String>('goal-body_composition'),
          value: TrainingGoal.bodyComposition,
          groupValue: _goal,
          title: l10n.goalBodyComposition,
          body: l10n.goalBodyCompositionBody,
          icon: Icons.monitor_heart_outlined,
          onChanged: (value) => setState(() => _goal = value),
        ),
      ],
    );
  }

  Widget _experienceStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.onboardingExperienceTitle,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: SsSpacing.sm),
        Text(
          l10n.onboardingExperienceBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.xl),
        _optionTile<ExperienceLevel>(
          key: const ValueKey<String>('experience-beginner'),
          value: ExperienceLevel.beginner,
          groupValue: _experience,
          title: l10n.experienceBeginner,
          body: l10n.experienceBeginnerBody,
          icon: Icons.school_outlined,
          onChanged: (value) => setState(() => _experience = value),
        ),
        _optionTile<ExperienceLevel>(
          key: const ValueKey<String>('experience-intermediate'),
          value: ExperienceLevel.intermediate,
          groupValue: _experience,
          title: l10n.experienceIntermediate,
          body: l10n.experienceIntermediateBody,
          icon: Icons.trending_up_rounded,
          onChanged: (value) => setState(() => _experience = value),
        ),
        _optionTile<ExperienceLevel>(
          key: const ValueKey<String>('experience-advanced'),
          value: ExperienceLevel.advanced,
          groupValue: _experience,
          title: l10n.experienceAdvanced,
          body: l10n.experienceAdvancedBody,
          icon: Icons.military_tech_outlined,
          onChanged: (value) => setState(() => _experience = value),
        ),
      ],
    );
  }

  Widget _scheduleStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.onboardingScheduleTitle,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: SsSpacing.xl),
        Text(l10n.onboardingDaysPerWeek, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        Wrap(
          spacing: SsSpacing.sm,
          runSpacing: SsSpacing.sm,
          children: <Widget>[
            for (var days = 2; days <= 6; days++)
              ChoiceChip(
                key: ValueKey<String>('days-$days'),
                label: Text('$days'),
                selected: _days == days,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => setState(() => _days = days),
              ),
          ],
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(l10n.onboardingSessionLength, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        Wrap(
          spacing: SsSpacing.sm,
          runSpacing: SsSpacing.sm,
          children: <Widget>[
            for (final minutes in const <int>[30, 45, 60, 90])
              ChoiceChip(
                key: ValueKey<String>('minutes-$minutes'),
                label: Text(l10n.minutes(minutes)),
                selected: _minutes == minutes,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (_) => setState(() => _minutes = minutes),
              ),
          ],
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(l10n.onboardingEquipment, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        _optionTile<EquipmentAccess>(
          key: const ValueKey<String>('equipment-full_gym'),
          value: EquipmentAccess.fullGym,
          groupValue: _equipment,
          title: l10n.equipmentFullGym,
          body: l10n.equipmentFullGymBody,
          icon: Icons.fitness_center_rounded,
          onChanged: (value) =>
              setState(() => _equipment = value ?? EquipmentAccess.fullGym),
        ),
        _optionTile<EquipmentAccess>(
          key: const ValueKey<String>('equipment-home_basics'),
          value: EquipmentAccess.homeBasics,
          groupValue: _equipment,
          title: l10n.equipmentHomeBasics,
          body: l10n.equipmentHomeBasicsBody,
          icon: Icons.home_outlined,
          onChanged: (value) =>
              setState(() => _equipment = value ?? EquipmentAccess.fullGym),
        ),
        _optionTile<EquipmentAccess>(
          key: const ValueKey<String>('equipment-barbell_only'),
          value: EquipmentAccess.barbellOnly,
          groupValue: _equipment,
          title: l10n.equipmentBarbellOnly,
          body: l10n.equipmentBarbellOnlyBody,
          icon: Icons.straighten_rounded,
          onChanged: (value) =>
              setState(() => _equipment = value ?? EquipmentAccess.fullGym),
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(l10n.onboardingPainAreas, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.xs),
        Text(
          l10n.onboardingPainHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.sm),
        Wrap(
          spacing: SsSpacing.sm,
          runSpacing: SsSpacing.sm,
          children: <Widget>[
            for (final area in PainArea.values)
              FilterChip(
                key: ValueKey<String>('pain-${area.wire}'),
                label: Text(l10n.painAreaLabel(area.wire)),
                selected: _painAreas.contains(area),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (selected) => setState(() {
                  if (selected) {
                    _painAreas.add(area);
                  } else {
                    _painAreas.remove(area);
                  }
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _branchStep(AppLocalizations l10n, ThemeData theme) {
    switch (_goal) {
      case TrainingGoal.hypertrophy:
        return _hypertrophyStep(l10n, theme);
      case TrainingGoal.strength:
        return _strengthStep(l10n, theme);
      case TrainingGoal.bodyComposition:
        return _bodyCompositionStep(l10n, theme);
      case null:
        return const SizedBox.shrink();
    }
  }

  Widget _hypertrophyStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.onboardingHypertrophyFollowUp,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: SsSpacing.sm),
        Text(
          l10n.onboardingHypertrophyFollowUpBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.lg),
        Wrap(
          spacing: SsSpacing.sm,
          runSpacing: SsSpacing.sm,
          children: <Widget>[
            for (final muscle in MuscleGroup.values)
              FilterChip(
                key: ValueKey<String>('priority-${muscle.wire}'),
                label: Text(l10n.muscleLabel(muscle.wire)),
                selected: _priorityMuscles.contains(muscle),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (selected) => _togglePriority(muscle, selected),
              ),
          ],
        ),
        const SizedBox(height: SsSpacing.xl),
        Text(
          l10n.onboardingEquipmentPreference,
          style: theme.textTheme.titleSmall,
        ),
        const SizedBox(height: SsSpacing.sm),
        _optionTile<EquipmentPreference>(
          key: const ValueKey<String>('preference-free_weights'),
          value: EquipmentPreference.freeWeights,
          groupValue: _equipmentPreference,
          title: l10n.equipmentPreferenceFreeWeights,
          icon: Icons.fitness_center_rounded,
          onChanged: (value) => setState(
            () => _equipmentPreference =
                value ?? EquipmentPreference.noPreference,
          ),
        ),
        _optionTile<EquipmentPreference>(
          key: const ValueKey<String>('preference-machines'),
          value: EquipmentPreference.machines,
          groupValue: _equipmentPreference,
          title: l10n.equipmentPreferenceMachines,
          icon: Icons.precision_manufacturing_outlined,
          onChanged: (value) => setState(
            () => _equipmentPreference =
                value ?? EquipmentPreference.noPreference,
          ),
        ),
        _optionTile<EquipmentPreference>(
          key: const ValueKey<String>('preference-no_preference'),
          value: EquipmentPreference.noPreference,
          groupValue: _equipmentPreference,
          title: l10n.equipmentPreferenceNoPreference,
          icon: Icons.shuffle_rounded,
          onChanged: (value) => setState(
            () => _equipmentPreference =
                value ?? EquipmentPreference.noPreference,
          ),
        ),
      ],
    );
  }

  Widget _strengthStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.onboardingStrengthFollowUp,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: SsSpacing.sm),
        Text(
          l10n.onboardingStrengthFollowUpBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.lg),
        _maxField(
          key: const ValueKey<String>('max-squat'),
          controller: _squatController,
          label: l10n.onboardingSquatMax,
        ),
        const SizedBox(height: SsSpacing.md),
        _maxField(
          key: const ValueKey<String>('max-bench'),
          controller: _benchController,
          label: l10n.onboardingBenchMax,
        ),
        const SizedBox(height: SsSpacing.md),
        _maxField(
          key: const ValueKey<String>('max-deadlift'),
          controller: _deadliftController,
          label: l10n.onboardingDeadliftMax,
        ),
        const SizedBox(height: SsSpacing.xl),
        Text(l10n.onboardingWeakestLift, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        Wrap(
          spacing: SsSpacing.sm,
          runSpacing: SsSpacing.sm,
          children: <Widget>[
            for (final lift in MainLift.values)
              ChoiceChip(
                key: ValueKey<String>('weakest-${lift.wire}'),
                label: Text(l10n.mainLiftLabel(lift.wire)),
                selected: _weakestLift == lift,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                onSelected: (selected) =>
                    setState(() => _weakestLift = selected ? lift : null),
              ),
          ],
        ),
        const SizedBox(height: SsSpacing.lg),
        SsCard(
          padding: EdgeInsets.zero,
          child: Material(
            type: MaterialType.transparency,
            child: ListTile(
              key: const ValueKey<String>('meet-date'),
              leading: const Icon(
                Icons.event_outlined,
                color: SsColors.emerald600,
              ),
              title: Text(l10n.onboardingMeetDate),
              subtitle: Text(
                _meetDate == null
                    ? l10n.onboardingOptional
                    : formatDateOnly(_meetDate!),
              ),
              trailing: _meetDate == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      tooltip: l10n.onboardingClearDate,
                      onPressed: () => setState(() => _meetDate = null),
                    ),
              onTap: _pickMeetDate,
            ),
          ),
        ),
      ],
    );
  }

  Widget _bodyCompositionStep(AppLocalizations l10n, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          l10n.onboardingBodyCompositionFollowUp,
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: SsSpacing.xl),
        Text(l10n.onboardingDirection, style: theme.textTheme.titleSmall),
        const SizedBox(height: SsSpacing.sm),
        SegmentedButton<BodyCompositionDirection>(
          segments: <ButtonSegment<BodyCompositionDirection>>[
            ButtonSegment<BodyCompositionDirection>(
              value: BodyCompositionDirection.lose,
              label: Text(
                l10n.directionLose,
                key: const ValueKey<String>('direction-lose'),
              ),
            ),
            ButtonSegment<BodyCompositionDirection>(
              value: BodyCompositionDirection.gain,
              label: Text(
                l10n.directionGain,
                key: const ValueKey<String>('direction-gain'),
              ),
            ),
          ],
          selected: _direction == null
              ? <BodyCompositionDirection>{}
              : <BodyCompositionDirection>{_direction!},
          emptySelectionAllowed: true,
          onSelectionChanged: (selection) => setState(
            () => _direction = selection.isEmpty ? null : selection.first,
          ),
        ),
        const SizedBox(height: SsSpacing.lg),
        TextField(
          key: const ValueKey<String>('target-weight'),
          controller: _targetWeightController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: l10n.onboardingTargetWeight,
            prefixIcon: const Icon(Icons.flag_outlined),
            suffixText: 'kg',
          ),
        ),
        const SizedBox(height: SsSpacing.md),
        TextField(
          key: const ValueKey<String>('rate'),
          controller: _rateController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: l10n.onboardingRate,
            helperText: l10n.onboardingRateHint,
            prefixIcon: const Icon(Icons.speed_rounded),
            suffixText: 'kg',
          ),
        ),
      ],
    );
  }

  Widget _reviewStep(
    AppLocalizations l10n,
    ThemeData theme,
    AppSettings settings,
  ) {
    final generated = _generation();
    final program = _refinedProgram ?? generated.program;
    final canRefine =
        settings.coachEnabled && settings.coachBaseUrl.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.onboardingReviewTitle, style: theme.textTheme.headlineSmall),
        const SizedBox(height: SsSpacing.sm),
        Text(
          l10n.onboardingReviewBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.lg),
        Text(
          program.name,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: SsSpacing.xs),
        Text(
          l10n.onboardingDayCount(program.days.length),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.xs),
        Text(
          l10n.onboardingWeeklyFrequency(_days),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: SsSpacing.md),
        for (final day in program.days) ...<Widget>[
          SsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  day.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: SsSpacing.xs),
                for (final exercise in day.exercises)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      exercise.setTargets.isEmpty
                          ? '${exercise.name} · ${l10n.programNoSets}'
                          : '${exercise.name} · '
                                '${exercise.setTargets.length}×'
                                '${exercise.setTargets.first.repsLabel}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: SsSpacing.sm),
        ],
        if (canRefine) ...<Widget>[
          const SizedBox(height: SsSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey<String>('wizard-improve-ai'),
            onPressed: _saving ? null : _improveWithAi,
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text(
              _saving ? l10n.onboardingImprovingAi : l10n.onboardingImproveAi,
            ),
          ),
        ],
        if (_aiNotice != null) ...<Widget>[
          const SizedBox(height: SsSpacing.sm),
          Text(
            _aiNotice!,
            key: const ValueKey<String>('wizard-ai-notice'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (generated.fallbackUsed) ...<Widget>[
          const SizedBox(height: SsSpacing.sm),
          Text(
            l10n.errorGeneric,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: SsSpacing.lg),
        Text(
          l10n.planDisclaimer,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _optionTile<T>({
    required Key key,
    required T value,
    required T? groupValue,
    required String title,
    required ValueChanged<T?> onChanged,
    String? body,
    IconData? icon,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: SsSpacing.sm),
      child: SsCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: RadioListTile<T>(
            key: key,
            value: value,
            groupValue: groupValue,
            onChanged: onChanged,
            title: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: body == null ? null : Text(body),
            secondary: icon == null
                ? null
                : Icon(icon, color: SsColors.emerald600),
            controlAffinity: ListTileControlAffinity.trailing,
          ),
        ),
      ),
    );
  }

  Widget _maxField({
    required Key key,
    required TextEditingController controller,
    required String label,
  }) {
    return TextField(
      key: key,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.fitness_center_rounded),
        suffixText: 'kg',
      ),
    );
  }
}
