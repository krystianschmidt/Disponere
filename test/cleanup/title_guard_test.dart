// Unit-Test für den Titel-Guard `acceptTitle` (statisch/pur, host-testbar wie
// acceptSummary — kein flutter_gemma nötig). Prüft das Strippen der Verpackung
// (Anführungszeichen, „Titel:"-Präfix, führendes '#', Schluss-Punkt) und die
// Reject-Regeln (zu lang, zu viele Wörter, CJK/Fremdsprache, JSON-Optik,
// Prompt-Echo). Reject ⇒ null ⇒ die Pipeline lässt den Titel leer.

import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:flutter_test/flutter_test.dart';

String? _accept(String raw, {String lang = 'de'}) =>
    GemmaCleanupService.acceptTitle(raw, languageConfigFor(lang));

void main() {
  group('acceptTitle – Verpackung strippen', () {
    test('umschließende Anführungszeichen weg', () {
      expect(_accept('"Angst vor der Präsentation"'),
          'Angst vor der Präsentation');
      expect(_accept('„Angst vor der Präsentation"'),
          'Angst vor der Präsentation');
    });

    test('führendes Label „Titel:" weg', () {
      expect(_accept('Titel: Angst vor der Präsentation'),
          'Angst vor der Präsentation');
    });

    test('führendes Markdown-„#" weg', () {
      expect(_accept('# Angst vor der Präsentation'),
          'Angst vor der Präsentation');
    });

    test('abschließender Punkt weg', () {
      expect(_accept('Angst vor der Präsentation.'),
          'Angst vor der Präsentation');
    });

    test('nur erste nicht-leere Zeile zählt (Nachgeplapper ignoriert)', () {
      expect(
        _accept('Angst vor der Präsentation\nDas ist die Überschrift der Notiz.'),
        'Angst vor der Präsentation',
      );
    });

    test('Mojibake wird repariert', () {
      // „Präsentation" byte-fehlkodiert (ä → „Ã¤").
      expect(_accept('Angst vor der PrÃ¤sentation'),
          'Angst vor der Präsentation');
    });
  });

  group('acceptTitle – Rejects (⇒ null)', () {
    test('leere Ausgabe', () {
      expect(_accept(''), isNull);
      expect(_accept('   \n  '), isNull);
    });

    test('CJK-Ausgabe', () {
      expect(_accept('恐惧演讲'), isNull);
    });

    test('englische Ausgabe bei de-Config (Übersetzungs-Guard)', () {
      expect(_accept('The fear of the big presentation today with my colleagues'),
          isNull);
    });

    test('JSON-/Fence-Optik', () {
      expect(_accept('["Angst vor der Präsentation"]'), isNull);
      expect(_accept('{"title": "Angst"}'), isNull);
    });

    test('exaktes Few-Shot-Beispiel wird verworfen (Prompt-Echo)', () {
      // Das kleine LLM schreibt bei inhaltsarmem Input das Beispiel ab.
      expect(_accept('Streit wegen Geld, danach joggen'), isNull);
      // Auch mit abweichender Groß-/Kleinschreibung + Satzzeichen.
      expect(_accept('streit wegen geld danach joggen'), isNull);
    });

    test('Prompt-Instruktions-Echo wird verworfen (leerer/kurzer Input)', () {
      // Geräte-Befund: Qwen gab bei kurzem Input die Prompt-Anweisung zurück.
      expect(
        _accept('Notiz: 3 bis 6 Wörter, sachlich, keine Deutung, nichts erfinden'),
        isNull,
      );
    });
  });

  group('acceptTitle – Kürzen & Dedup (statt Verwerfen)', () {
    test('zu langer Titel wird auf die erste Komma-Klausel gekürzt', () {
      expect(
        _accept('Anstrengender Tag im Büro, Streit mit dem Chef, '
            'wenig Zeit für Pausen und viel Stress'),
        'Anstrengender Tag im Büro',
      );
    });

    test('zu kurze erste Klausel wird mit weiteren Klauseln aufgefüllt (~7 Wörter)',
        () {
      // Geräte-Befund: Qwen zählt den Inhalt auf; die erste Klausel allein
      // („Feet straight") wäre nichtssagend → bis ~7 Wörter auffüllen.
      expect(
        _accept('Feet straight, knees bent, hips back, glutes loaded, '
            'body supported, no restrictions', lang: 'en'),
        'Feet straight, knees bent, hips back',
      );
    });

    test('langer Titel ohne Komma wird auf die ersten 9 Wörter gekürzt', () {
      final t = _accept(
          'Ein sehr anstrengender langer Tag voller Meetings und Stress und Ärger');
      expect(t, isNotNull);
      expect(t!.split(RegExp(r'\s+')).length, lessThanOrEqualTo(9));
    });

    test('doppelte Komma-Klauseln werden zusammengefasst', () {
      expect(_accept('Stress im Büro, Stress im Büro'), 'Stress im Büro');
    });

    test('unmittelbare Wort-Wiederholung wird entfernt', () {
      expect(_accept('Stress Stress im Büro'), 'Stress im Büro');
    });

    test('Präambel-Zeile wird übersprungen', () {
      expect(_accept('Titel:\nAngst vor der Präsentation'),
          'Angst vor der Präsentation');
    });
  });

  group('acceptTitle – akzeptierte Fälle', () {
    test('sauberer kurzer Titel bleibt', () {
      expect(_accept('Angst vor der Präsentation'),
          'Angst vor der Präsentation');
    });

    test('abstrahierender Titel ohne geteiltes Quellwort wird akzeptiert', () {
      // Regression: der frühere Echo-Guard lehnte solche Titel fälschlich ab.
      expect(_accept('Stressiger Arbeitstag'), 'Stressiger Arbeitstag');
    });

    test('englischer Titel bei en-Config akzeptiert', () {
      expect(
        GemmaCleanupService.acceptTitle(
            'Fear of the presentation', languageConfigFor('en')),
        'Fear of the presentation',
      );
    });
  });
}
