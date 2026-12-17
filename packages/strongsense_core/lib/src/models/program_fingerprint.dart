import 'dart:convert';

import '../models/program.dart';

/// Stable, non-cryptographic fingerprint of a training program.
///
/// The Smart Start profile stores the fingerprint of the program it generated,
/// so the app can detect a manual edit before regeneration and show a stronger
/// warning. FNV-1a (32-bit) is run twice with different offsets to reduce the
/// collision risk while staying pure Dart and platform independent.
abstract final class ProgramFingerprint {
  static String of(TrainingProgram program) => fromJson(program.toJson());

  static String fromJson(Map<String, dynamic> json) {
    final text = jsonEncode(json);
    var first = 0x811C9DC5;
    var second = 0x01000193;
    for (final byte in utf8.encode(text)) {
      first = ((first ^ byte) * 0x01000193) & 0xFFFFFFFF;
      second = ((second ^ byte) * 0x811C9DC5) & 0xFFFFFFFF;
    }
    return '${first.toRadixString(16).padLeft(8, '0')}'
        '${second.toRadixString(16).padLeft(8, '0')}';
  }
}
