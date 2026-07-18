// WP-3: Sprach-Abdeckung. Bisher liefen alle Tests nur auf Deutsch; die 5 non-de-
// LanguageConfigs waren ungetestet. Diese Tests prüfen (a) dass jede unterstützte
// Sprache vollständig konfiguriert ist (fängt halb-hinzugefügte Sprachen ab) und
// (b) die reinen Sprach-Funktionen (looksLikeLanguage, splitSentences, stripFillers)
// über ALLE 6 Configs — ohne ONNX/LLM.

import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein natürlicher Beispielsatz je Sprache (mit typischen Funktionswörtern).
const _sample = <String, String>{
  'de': 'Ich war heute mit meiner Frau unterwegs und wir haben nicht viel geredet.',
  'en': 'Today I went to work and I did not have much to do with my colleagues.',
  'es': 'Hoy hablé con mi madre y no tenía mucho que hacer en el trabajo.',
  'fr': "Aujourd'hui je suis allé au travail et je n'avais pas grand-chose à faire.",
  'it': 'Oggi sono andato al lavoro e non avevo molto da fare con i miei colleghi.',
  'pt': 'Hoje falei com a minha mãe e não tinha muito que fazer no trabalho.',
};

/// Zwei-Satz-Text je Sprache (für splitSentences).
const _twoSentences = <String, String>{
  'de': 'Heute war viel Stress im Büro. Danach war ich noch joggen.',
  'en': 'Today there was a lot of stress at the office. Afterwards I went jogging.',
  'es': 'Hoy hubo mucho estrés en la oficina. Después salí a correr.',
  'fr': "Aujourd'hui il y avait beaucoup de stress au bureau. Ensuite je suis allé courir.",
  'it': "Oggi c'era molto stress in ufficio. Dopo sono andato a correre.",
  'pt': 'Hoje houve muito stress no escritório. Depois fui correr.',
};

/// Ein Füllwort je Sprache, das stripFillers entfernen MUSS.
const _fillerCase = <String, ({String input, String filler})>{
  'de': (input: 'Das war halt wirklich gut.', filler: 'halt'),
  'en': (input: 'I went there you know yesterday.', filler: 'you know'),
  'es': (input: 'Fui al médico o sea temprano.', filler: 'o sea'),
  'fr': (input: 'Je suis allé en fait au travail.', filler: 'en fait'),
  'it': (input: 'Sono andato cioè al lavoro.', filler: 'cioè'),
  'pt': (input: 'Fui ao médico né hoje.', filler: 'né'),
};

void main() {
  group('LanguageConfig – Integrität aller unterstützten Sprachen', () {
    test('kDefaultCategoryLanguages == kSupportedLanguages (kein Drift)', () {
      expect(kDefaultCategoryLanguages, kSupportedLanguages);
    });

    for (final code in kSupportedLanguages) {
      test('„$code" ist vollständig konfiguriert', () {
        final cfg = languageConfigFor(code);
        // Es gibt eine ECHTE Config (kein stiller de-Fallback).
        expect(cfg.code, code, reason: 'languageConfigFor($code) fällt auf $code?');
        expect(kLanguageConfigs.containsKey(code), isTrue);

        // Prompts nicht leer + mit Pflicht-Platzhaltern.
        expect(cfg.cleanupPrompt, contains('{{TRANSKRIPT}}'));
        expect(cfg.summaryPrompt, contains('{{N}}'));
        expect(cfg.summaryPrompt, contains('{{SAETZE}}'));
        expect(cfg.titlePrompt, contains('{{TEXT}}'));
        // Das Beispiel steht wörtlich im Prompt (Guard lehnt genau es ab).
        expect(cfg.titleExample.trim(), isNotEmpty);
        expect(cfg.titlePrompt, contains(cfg.titleExample));
        expect(cfg.taskBinaryPrompt, contains('{{SATZ}}'));
        expect(cfg.taskMarkers.pattern.trim(), isNotEmpty);
        expect(cfg.neutralExamples.trim(), isNotEmpty);

        // Native Default-Kategorien: 7 Stück, für non-de vom Deutschen verschieden.
        final cats = defaultCategoriesFor(code);
        expect(cats, hasLength(defaultCategories.length));
        if (code != 'de') {
          expect(cats.map((c) => c.name).toList(),
              isNot(defaultCategories.map((c) => c.name).toList()),
              reason: '$code hat unübersetzte Kategorie-Namen');
        }
        // Sprach-UI: ARB-Datei existiert.
        expect(kLanguageNames.containsKey(code), isTrue);
      });
    }
  });

  group('looksLikeLanguage – erkennt die eigene Sprache, weist Fremdes ab', () {
    for (final code in kSupportedLanguages) {
      test('„$code"-Satz sieht nach $code aus', () {
        expect(looksLikeLanguage(_sample[code]!, languageConfigFor(code)), isTrue);
      });
    }

    test('englischer Satz sieht NICHT nach Deutsch aus (Übersetzungs-Guard)', () {
      expect(looksLikeLanguage(_sample['en']!, languageConfigFor('de')), isFalse);
    });

    test('deutscher Satz sieht NICHT nach Englisch aus', () {
      expect(looksLikeLanguage(_sample['de']!, languageConfigFor('en')), isFalse);
    });

    test('CJK wird in jeder Sprache verworfen', () {
      for (final code in kSupportedLanguages) {
        expect(looksLikeLanguage('这是一个测试句子', languageConfigFor(code)), isFalse);
      }
    });
  });

  group('splitSentences – trennt nativ in Teilstring-Segmente', () {
    for (final code in kSupportedLanguages) {
      test('„$code": mehrere Segmente, jedes ein Teilstring', () {
        final input = _twoSentences[code]!;
        final segs = splitSentences(input, language: code);
        expect(segs.length, greaterThanOrEqualTo(2),
            reason: '$code sollte >= 2 Segmente ergeben: $segs');
        for (final s in segs) {
          expect(input.contains(s), isTrue,
              reason: 'Segment "$s" ist kein Teilstring der Eingabe ($code)');
        }
      });
    }
  });

  group('stripFillers – entfernt die Füllwörter jeder Sprache', () {
    for (final code in kSupportedLanguages) {
      test('„$code": „${_fillerCase[code]!.filler}" wird entfernt', () {
        final c = _fillerCase[code]!;
        final out = GemmaCleanupService.stripFillers(c.input, languageConfigFor(code));
        expect(out.toLowerCase(), isNot(contains(c.filler.toLowerCase())),
            reason: 'Füllwort blieb: "$out"');
        // Inhalt bleibt erhalten (nicht alles weggestrichen).
        expect(out.trim(), isNotEmpty);
      });
    }
  });
}
