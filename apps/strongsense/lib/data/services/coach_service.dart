import 'package:strongsense_core/strongsense_core.dart';

import '../remote/coach_api_client.dart';

/// Result of asking for today's plan: always contains a safe plan.
class CoachResult {
  const CoachResult({
    required this.plan,
    required this.baselinePlan,
    required this.aiUsed,
    this.aiError,
    this.fallbackUsed = false,
    this.model = '',
  });

  /// The plan to apply (AI-enriched and clamped, or the offline rules plan).
  final CoachPlan plan;

  /// The deterministic rules plan; never empty.
  final CoachPlan baselinePlan;
  final bool aiUsed;

  /// True when the server reached its LLM but returned the deterministic fallback.
  final bool fallbackUsed;
  final String? aiError;
  final String model;
}

/// Result of an optional AI program refinement: always contains a safe program.
class CoachProgramResult {
  const CoachProgramResult({
    required this.program,
    required this.aiUsed,
    this.fallbackUsed = false,
    this.aiError,
    this.model = '',
  });

  final TrainingProgram program;

  /// True only when an AI proposal passed client validation.
  final bool aiUsed;

  /// True when the coach was enabled but the deterministic program was kept.
  final bool fallbackUsed;
  final String? aiError;
  final String model;
}

/// Orchestrates: rules baseline -> optional server call -> client clamp.
class CoachService {
  CoachService({required this.settings, required this.client});

  final AppSettings settings;
  final CoachApiClient client;

  Future<CoachResult> generate(CoachContext context) async {
    final rules = AutoregulationEngine.evaluate(context).plan;

    if (!settings.coachEnabled || settings.coachBaseUrl.trim().isEmpty) {
      return CoachResult(plan: rules, baselinePlan: rules, aiUsed: false);
    }

    try {
      final response = await client.requestPlan(
        CoachRequest(
          context: context,
          baselinePlan: rules,
          locale: settings.language,
        ),
      );
      final clamped = SafetyBounds.clamp(response.plan, context);
      return CoachResult(
        plan: clamped,
        baselinePlan: rules,
        aiUsed: response.source == CoachSource.llm,
        fallbackUsed: response.source == CoachSource.rulesFallback,
        model: response.meta.model,
      );
    } on CoachApiException catch (error) {
      return CoachResult(
        plan: rules,
        baselinePlan: rules,
        aiUsed: false,
        aiError: error.message,
      );
    } catch (_) {
      return CoachResult(
        plan: rules,
        baselinePlan: rules,
        aiUsed: false,
        aiError: 'Unexpected coach error',
      );
    }
  }

  /// Asks the coach server for a program proposal and validates it locally.
  ///
  /// The deterministic [fallbackProgram] is returned on every failure; this
  /// method never throws and never blocks onboarding.
  Future<CoachProgramResult> refineProgram(
    OnboardingProfile profile,
    TrainingProgram fallbackProgram,
  ) async {
    if (!settings.coachEnabled || settings.coachBaseUrl.trim().isEmpty) {
      return CoachProgramResult(program: fallbackProgram, aiUsed: false);
    }

    try {
      final response = await client.generateProgram(
        CoachProgramRequest(profile: profile, locale: settings.language),
      );
      final validation = ProgramProposalValidator.validate(
        response.program,
        profile: profile,
        programId:
            'program-ai-${profile.goal.wire}-${profile.daysPerWeek}d-'
            '${profile.sessionMinutes}m',
        locale: settings.language,
      );
      final program = validation.program;
      if (program == null) {
        return CoachProgramResult(
          program: fallbackProgram,
          aiUsed: false,
          fallbackUsed: true,
          aiError: validation.issues.take(3).join('; '),
          model: response.meta.model,
        );
      }
      return CoachProgramResult(
        program: program,
        aiUsed: true,
        model: response.meta.model,
      );
    } on CoachApiException catch (error) {
      return CoachProgramResult(
        program: fallbackProgram,
        aiUsed: false,
        fallbackUsed: true,
        aiError: error.message,
      );
    } catch (_) {
      return CoachProgramResult(
        program: fallbackProgram,
        aiUsed: false,
        fallbackUsed: true,
        aiError: 'Unexpected coach error',
      );
    }
  }
}
