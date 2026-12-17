import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strongsense/l10n/app_localizations.dart';

void main() {
  test('dayShort formats generated and template day ids', () {
    const en = AppLocalizations(Locale('en'));
    const es = AppLocalizations(Locale('es'));

    expect(en.dayShort('day-1'), 'Day 1');
    expect(en.dayShort('gen-day-2'), 'Day 2');
    expect(en.dayShort('531-day-3'), 'Day 3');
    expect(en.dayShort('gzclp-day-4'), 'Day 4');
    expect(es.dayShort('gen-day-2'), 'Día 2');
    expect(es.dayShort('block-day-5'), 'Día 5');
    expect(en.dayShort('custom-day'), 'custom-day');
  });
}
