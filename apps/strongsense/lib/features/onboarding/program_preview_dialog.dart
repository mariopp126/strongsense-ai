import 'package:flutter/material.dart';
import 'package:strongsense_core/strongsense_core.dart';

import '../../core/theme/ss_colors.dart';
import '../../l10n/app_localizations.dart';

/// What the user chose after previewing a regenerated program.
enum ProgramApplyChoice { replace, keep, cancel }

/// Shows the day-by-day preview and warns before a manual edit is discarded.
///
/// Returns null when the dialog is dismissed without an explicit choice.
Future<ProgramApplyChoice?> showProgramPreviewDialog(
  BuildContext context, {
  required TrainingProgram program,
  required TrainingProgram current,
  required OnboardingProfile profile,
}) {
  final l10n = AppLocalizations.of(context);
  final theme = Theme.of(context);
  final manuallyEdited =
      profile.generatedProgramId != null &&
      (current.id != profile.generatedProgramId ||
          ProgramFingerprint.of(current) != profile.generatedProgramHash);

  return showDialog<ProgramApplyChoice>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey<String>('program-preview'),
      title: Text(l10n.previewTitle),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(l10n.previewBody, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(
              l10n.onboardingDayCount(program.days.length),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            for (final day in program.days)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      day.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (day.exercises.isNotEmpty)
                      Text(
                        l10n.previewFirstExercise(day.exercises.first.name),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            if (manuallyEdited)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: SsColors.amber100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SsColors.amber500),
                ),
                child: Text(
                  l10n.previewManualEditWarning,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: SsColors.amber800,
                    height: 1.4,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const ValueKey<String>('preview-cancel'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(ProgramApplyChoice.cancel),
          child: Text(l10n.cancel),
        ),
        TextButton(
          key: const ValueKey<String>('preview-keep'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(ProgramApplyChoice.keep),
          child: Text(l10n.previewKeep),
        ),
        FilledButton(
          key: const ValueKey<String>('preview-replace'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(ProgramApplyChoice.replace),
          child: Text(l10n.previewReplace),
        ),
      ],
    ),
  );
}
