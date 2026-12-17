import 'package:sembast/sembast.dart';
import 'package:strongsense_core/strongsense_core.dart';

import '../local/app_database.dart';
import 'program_repository.dart';
import 'settings_repository.dart';

/// Persists the onboarding profile and its generated program in one transaction.
///
/// The two records live in different stores, so writing them through separate
/// repositories could leave a profile without its program after a crash. This
/// repository is the only place that writes both together.
class OnboardingRepository {
  OnboardingRepository(this._database);

  final AppDatabase _database;

  Future<void> save({
    required AppSettings settings,
    required TrainingProgram program,
  }) async {
    await _database.db.transaction((transaction) async {
      await _database
          .store(AppDatabase.settingsStore)
          .record(SettingsRepository.recordKey)
          .put(transaction, settings.toJson());
      await _database
          .store(AppDatabase.programsStore)
          .record(ProgramRepository.recordKey)
          .put(transaction, program.toJson());
    });
  }

  Future<void> saveSettings(AppSettings settings) => _database
      .store(AppDatabase.settingsStore)
      .record(SettingsRepository.recordKey)
      .put(_database.db, settings.toJson());
}
