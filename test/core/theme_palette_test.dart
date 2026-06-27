// Unit-Tests für die Theme-Auflösung (reine Logik, kein Gerät nötig).
// Deckt genau die Regeln ab, die man sonst am Gerät durchklicken müsste:
// Tagesverlauf-Grenze, gesperrte Auto-Akzente, Graustufe, Akzent-Auflösung.

import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/theme/theme_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolvePalette', () {
    final noon = DateTime(2026, 7, 7, 12); // Tag
    final night = DateTime(2026, 7, 7, 23); // Nacht

    test('Dunkel: dunkle Helligkeit, gewählter Akzent, nicht gesperrt/grau', () {
      final r = resolvePalette('dark', 'amber', noon);
      expect(r.palette.brightness, Brightness.dark);
      expect(r.palette.accent, accentColorFor('amber'));
      expect(r.grayscale, isFalse);
      expect(r.accentLocked, isFalse);
    });

    test('Hell: helle Helligkeit', () {
      expect(resolvePalette('light', 'amber', noon).palette.brightness, Brightness.light);
    });

    test('Akzent-Auswahl schlägt durch (Dunkel + Ocean)', () {
      final r = resolvePalette('dark', 'ocean', noon);
      expect(r.palette.accent, accentColorFor('ocean'));
      expect(r.palette.accent, isNot(accentColorFor('amber')));
    });

    test('Tagesverlauf: tagsüber hell, nachts dunkel — Akzent gesperrt', () {
      final day = resolvePalette('daynight', 'plum', noon);
      final nite = resolvePalette('daynight', 'plum', night);
      expect(day.palette.brightness, Brightness.light);
      expect(nite.palette.brightness, Brightness.dark);
      // Auto-Theme ignoriert die Akzent-Auswahl und sperrt sie.
      expect(day.accentLocked, isTrue);
      expect(day.palette.accent, isNot(accentColorFor('plum')));
    });

    test('Stimmungsfarbe: gesperrt, dunkle Palette', () {
      final r = resolvePalette('mood', 'amber', noon);
      expect(r.accentLocked, isTrue);
      expect(r.palette.brightness, Brightness.dark);
    });

    test('Ruhe: Graustufe an + gesperrt', () {
      final r = resolvePalette('calm', 'amber', noon);
      expect(r.grayscale, isTrue);
      expect(r.accentLocked, isTrue);
    });

    test('unbekanntes Theme fällt auf Dunkel zurück', () {
      final r = resolvePalette('gibt-es-nicht', 'amber', noon);
      expect(r.palette.brightness, Brightness.dark);
      expect(r.palette.bg, AppPalette.dark.bg);
    });
  });

  group('Akzente & Themes (Integrität)', () {
    test('unbekannter Akzent fällt auf den ersten (amber) zurück', () {
      expect(accentColorFor('gibt-es-nicht'), kAccents.first.color);
    });

    test('je 6 Themes und 6 Akzente, IDs eindeutig', () {
      expect(kThemes.length, 6);
      expect(kAccents.length, 6);
      expect(kThemes.map((t) => t.id).toSet().length, 6);
      expect(kAccents.map((a) => a.id).toSet().length, 6);
    });

    test('jedes Theme lässt sich fehlerfrei auflösen', () {
      for (final t in kThemes) {
        final r = resolvePalette(t.id, 'amber', DateTime(2026, 7, 7, 12));
        expect(r.palette.accent, isNotNull);
        // Auto-Themes sind genau die mit auto-Flag.
        expect(r.accentLocked, t.auto);
      }
    });
  });

  test('ThemeSettings-Default ist Dunkel/Amber', () {
    const s = ThemeSettings();
    expect(s.themeId, 'dark');
    expect(s.accentId, 'amber');
  });
}
