// Unit-Test für die deterministische Nachbearbeitung des bereinigten Texts:
// Geräusch-/Regie-Anmerkungen (*…*, […]) müssen raus (z.B. Whispers
// „*Sie schreit*"). Sprach-/Floskel-Regeln liegen im Prompt und sind nur
// on-device prüfbar; das hier ist die testbare Code-Logik.

import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GemmaCleanupService.stripAnnotations', () {
    test('entfernt *…*-Anmerkungen', () {
      expect(
        GemmaCleanupService.stripAnnotations(
            'Ich konnte nicht schlafen. *Sie schreit*'),
        'Ich konnte nicht schlafen.',
      );
    });

    test('entfernt […]-Anmerkungen', () {
      expect(
        GemmaCleanupService.stripAnnotations('Schöner Tag [Musik] heute.'),
        'Schöner Tag heute.',
      );
    });

    test('lässt normalen Text unverändert', () {
      const t = 'Heute hatte ich Streit mit meiner Frau wegen dem Geld.';
      expect(GemmaCleanupService.stripAnnotations(t), t);
    });

    test('räumt doppelte Leerzeichen und Leerzeichen vor Satzzeichen auf', () {
      expect(
        GemmaCleanupService.stripAnnotations('Hallo *lacht* , wie geht es?'),
        'Hallo, wie geht es?',
      );
    });

    test('ersetzt Zögern-Ellipsen (Whisper) mitten im Satz durch ein Leerzeichen',
        () {
      // Geräte-Befund 2026-07-07: „Dem geht… gut." bzw. „Dem geht... gut."
      expect(
        GemmaCleanupService.stripAnnotations('Dem geht… gut.'),
        'Dem geht gut.',
      );
      expect(
        GemmaCleanupService.stripAnnotations('Dem geht... gut.'),
        'Dem geht gut.',
      );
      // Am Satzende: kein „ ."-Rest.
      expect(
        GemmaCleanupService.stripAnnotations('Ich weiß auch nicht…'),
        'Ich weiß auch nicht',
      );
    });
  });

  group('GemmaCleanupService.fixMojibake', () {
    test('repariert als Latin-1 gelesene UTF-8-Umlaute', () {
      expect(GemmaCleanupService.fixMojibake('wunderschÃ¶ner Abend'),
          'wunderschöner Abend');
      expect(GemmaCleanupService.fixMojibake('fÃ¼r michÃ¤ndert'),
          'für michändert');
    });

    test('repariert ß-Mojibake', () {
      expect(GemmaCleanupService.fixMojibake('StraÃŸe'), 'Straße');
    });

    test('lässt sauberen deutschen Text unangetastet (idempotent)', () {
      const t = 'Ich fühle mich heute größer, stärker und über allem.';
      expect(GemmaCleanupService.fixMojibake(t), t);
    });

    test('macht bereits reparierten Text nicht kaputt', () {
      const t = 'wunderschöner Abend';
      expect(GemmaCleanupService.fixMojibake(t), t);
    });

    test('repariert romanische Akzent-Mojibake (es/fr/it — Geräte-Befund 2026-07-11)', () {
      expect(GemmaCleanupService.fixMojibake('empezÃ³'), 'empezó');
      expect(GemmaCleanupService.fixMojibake('levantÃ©'), 'levanté');
      expect(GemmaCleanupService.fixMojibake('increÃŃble'), 'increíble');
      expect(GemmaCleanupService.fixMojibake('CaffÃ¨'), 'Caffè');
      expect(GemmaCleanupService.fixMojibake('ÃĪ stata'), 'È stata');
      expect(GemmaCleanupService.fixMojibake('espaÃ±ol franÃ§ais'),
          'español français');
    });

    test('gemischter Text: korrekte Akzente bleiben, nur Mojibake wird gefixt', () {
      // Der reale Fall am Gerät: „días" korrekt, „empezÃ³" kaputt — in EINEM Text.
      expect(GemmaCleanupService.fixMojibake('días con empezÃ³'),
          'días con empezó');
    });
  });

  group('GemmaCleanupService.stripFillers', () {
    test('entfernt „halt" und „quasi" mitten im Satz', () {
      expect(
        GemmaCleanupService.stripFillers(
            'Es war quasi ein Tag voller Herausforderungen, aber ich konnte mich halt konzentrieren.'),
        'Es war ein Tag voller Herausforderungen, aber ich konnte mich konzentrieren.',
      );
    });

    test('entfernt „sag ich mal"/„ja ich sage mal"-Hedges inkl. Komma-Dopplung', () {
      expect(
        GemmaCleanupService.stripFillers(
            'Diese Müdigkeit, sage ich mal, hat sich durch den Tag gezogen.'),
        'Diese Müdigkeit, hat sich durch den Tag gezogen.',
      );
    });

    test('entfernt Zögerlaute ähm/öhm/hm/mhm (Geräte-Befund 2026-07-08)', () {
      // Das LLM ließ diese am langen Text durch: „…ganz bewusst ähm einen harten
      // Cut", „Muss ich echt öhm dringender…". Deterministisch raus.
      expect(
        GemmaCleanupService.stripFillers(
            'Deswegen habe ich heute mal ganz bewusst ähm einen harten Cut gemacht.'),
        'Deswegen habe ich heute mal ganz bewusst einen harten Cut gemacht.',
      );
      expect(
        GemmaCleanupService.stripFillers('Muss ich echt öhm dringender fest einplanen.'),
        'Muss ich echt dringender fest einplanen.',
      );
      expect(GemmaCleanupService.stripFillers('Also hm, das war schon so.'),
          'Also, das war schon so.');
      expect(
          GemmaCleanupService.stripFillers('Ich war äh beim Arzt und mhm müde.'),
          'Ich war beim Arzt und müde.');
      // Mehrfachvokale/-konsonanten.
      expect(GemmaCleanupService.stripFillers('Und ääähm hmm ja.'), 'Und ja.');
    });

    test('lässt Wörter, die die Zögerlaut-Buchstaben enthalten, unangetastet', () {
      // \b verhindert Treffer in echten Wörtern: „ihm", „Ohm", „Rhythmus",
      // „Sahne" (kein Umlaut-Anker), „mögliche".
      const t =
          'Ich gab es ihm. Ein Ohm Widerstand. Der Rhythmus und die Sahne sind möglich.';
      expect(GemmaCleanupService.stripFillers(t), t);
    });

    test('lässt bedeutungstragende Wörter unangetastet', () {
      // „echt/eben" sind mehrdeutig → bleiben. Teilwörter (behalten, Gehalt) und
      // satzinitiales/imperatives „Halt" dürfen NICHT getroffen werden.
      const t =
          'Halt! Das war echt ein Problem, das wir eben behalten und vom Gehalt zahlen.';
      expect(GemmaCleanupService.stripFillers(t), t);
    });

    test('lässt sauberen Text unverändert', () {
      const t = 'Meine Familie geht es gut. Auf der Arbeit habe ich Stress.';
      expect(GemmaCleanupService.stripFillers(t), t);
    });
  });

  // Guard der LLM-Zusammenfassung: verwirft Übersetzungen (Deutsch-Heuristik)
  // und kaputte Ausgaben (Bullet-Parser). Das ist das Sicherheitsnetz gegen das
  // beobachtete „plötzlich Englisch"-Problem — hier host-seitig geprüft.
  group('GemmaCleanupService.looksGerman', () {
    test('erkennt deutschen Text', () {
      expect(GemmaCleanupService.looksGerman('Heute war ich mit meiner Frau unterwegs und es war schön.'), isTrue);
      expect(GemmaCleanupService.looksGerman('Streit mit Frau wegen Geld'), isTrue);
    });

    test('verwirft englische Übersetzung', () {
      expect(GemmaCleanupService.looksGerman('Today I was out with my wife and it was nice.'), isFalse);
      expect(GemmaCleanupService.looksGerman('I feel tired and my work is stressful.'), isFalse);
    });
  });

  group('GemmaCleanupService.parseBullets', () {
    test('parst ein JSON-String-Array (auch mit Prefix/Fence)', () {
      expect(GemmaCleanupService.parseBullets('```json\n["Erster Punkt","Zweiter Punkt"]\n```'),
          ['Erster Punkt', 'Zweiter Punkt']);
      expect(GemmaCleanupService.parseBullets('Klar: ["A","B","C"] fertig'),
          ['A', 'B', 'C']);
    });

    test('liefert null bei kaputter/fehlender Struktur', () {
      expect(GemmaCleanupService.parseBullets('kein Array hier'), isNull);
      expect(GemmaCleanupService.parseBullets('{"cleaned":"x"}'), isNull);
    });
  });
}
