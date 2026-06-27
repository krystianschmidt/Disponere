// Korpus-Test der Cleanup-Entscheidungslogik gegen SIMULIERTE Modell-Ausgaben.
//
// Warum das aussagekräftig ist: `acceptCleanedChunk` und `acceptSummary` sind
// GENAU die Funktionen, die `GemmaCleanupService.clean()`/`.summarize()` pro
// Chunk bzw. für die Zusammenfassung aufrufen (dorthin ausgelagert). Nur das
// echte Qwen-Verhalten läuft on-device; die Annahme/Ablehnung + Fallbacks laufen
// im Test byte-identisch zur App. So lässt sich „kaputte Zusammenfassung",
// „plötzlich Englisch", Mojibake, kaputtes JSON usw. host-seitig durchtesten,
// ohne einzusprechen — man füttert die rohen Modell-Antworten direkt ein.

import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Ein simulierter Cleanup-Chunk-Output: rohe Modell-Antwort [raw] + originaler
/// Roh-Chunk [chunk]. [expectFallback] = muss WÖRTLICH auf [chunk] zurückfallen.
/// [expectContains] = wenn akzeptiert, soll das Ergebnis das enthalten.
typedef RawCleanupCase = ({
  String label,
  String raw,
  String chunk,
  bool expectFallback,
  String? expectContains,
});

const _cleanupCorpus = <RawCleanupCase>[
  (
    label: 'sauberes deutsches JSON → akzeptiert',
    raw: '{"cleaned":"Heute war ich beim Arzt. Danach bin ich joggen gegangen."}',
    chunk: 'ähm heute war ich äh beim arzt und danach joggen',
    expectFallback: false,
    expectContains: 'Arzt',
  ),
  (
    label: 'JSON in Markdown-Fence → akzeptiert',
    raw: '```json\n{"cleaned":"Ich hatte Streit mit meiner Frau."}\n```',
    chunk: 'also ich hatte halt streit mit meiner frau',
    expectFallback: false,
    expectContains: 'Streit',
  ),
  (
    label: 'JSON mit Vor-/Nachtext → akzeptiert (schneidet { … })',
    raw: 'Klar, hier: {"cleaned":"Ich war einkaufen."} — fertig.',
    chunk: 'ja also ich war einkaufen',
    expectFallback: false,
    expectContains: 'einkaufen',
  ),
  (
    label: 'kaputtes JSON (keine Klammern) → Fallback auf Rohchunk',
    raw: 'cleaned: Ich war beim Arzt',
    chunk: 'ähm ich war beim arzt',
    expectFallback: true,
    expectContains: null,
  ),
  (
    label: 'leeres cleaned → Fallback auf Rohchunk',
    raw: '{"cleaned":""}',
    chunk: 'irgendein roher text',
    expectFallback: true,
    expectContains: null,
  ),
  (
    label: 'ins Englische übersetzt → Fallback auf Rohchunk (Deutsch-Guard)',
    raw: '{"cleaned":"Today I went to the doctor and it was fine."}',
    chunk: 'Ich war heute beim Arzt und es war alles gut.',
    expectFallback: true,
    expectContains: null,
  ),
  (
    label: 'Mojibake in cleaned → akzeptiert und repariert',
    raw: '{"cleaned":"Ich war beim schÃ¶nen Arzt und es war grÃ¶ÃŸer."}',
    chunk: 'roh',
    expectFallback: false,
    expectContains: 'schönen',
  ),
  (
    label: 'Geräusch-Anmerkung in cleaned → akzeptiert, Anmerkung entfernt',
    raw: '{"cleaned":"Ich konnte nicht schlafen. *Sie schreit*"}',
    chunk: 'roh',
    expectFallback: false,
    expectContains: 'schlafen',
  ),
  (
    // Geräte-Befund 2026-07-06: langer Sprech-Satz zu kaputtem Fragment
    // überkondensiert, Fakten weg → wörtlich behalten (Kontrakt „kürze NICHTS").
    label: 'Überkondensierung (13→5 Wörter) → Fallback auf Rohchunk',
    raw: '{"cleaned":"Ich werde das morgen hingehen."}',
    chunk: 'Das werde ich auf jeden Fall noch tun, dass ich da morgen hingehe.',
    expectFallback: true,
    expectContains: null,
  ),
  (
    // Legitime Füllwort-Bereinigung schrumpft moderat (15→10, 67 %) → akzeptiert,
    // NICHT fälschlich als Überkondensierung verworfen.
    label: 'moderate Füllwort-Kürzung (67 %) → akzeptiert (kein Fehlalarm)',
    raw: '{"cleaned":"Ich war heute im Büro und hatte ziemlich viel Stress."}',
    chunk: 'ähm also ich war halt heute im büro und hatte irgendwie ziemlich viel stress ne',
    expectFallback: false,
    expectContains: 'Büro',
  ),
  (
    label: 'nur Whitespace in cleaned → Fallback auf Rohchunk',
    raw: '{"cleaned":"   "}',
    chunk: 'ähm irgendein roher text',
    expectFallback: true,
    expectContains: null,
  ),
  (
    label: 'Deutsch mit Anglizismen (Meeting/Office) → NICHT fälschlich abgelehnt',
    raw: '{"cleaned":"Ich hatte heute ein Meeting im Office."}',
    chunk: 'roh',
    expectFallback: false,
    expectContains: 'Meeting',
  ),
  (
    label: 'escapte Anführungszeichen im JSON → korrekt geparst',
    raw: '{"cleaned":"Ich sagte \\"Hallo\\" zu ihr."}',
    chunk: 'roh',
    expectFallback: false,
    expectContains: 'Hallo',
  ),
  (
    label: 'JSON mit Extra-Feldern → cleaned trotzdem geparst',
    raw: '{"note":"x","cleaned":"Ich war einkaufen.","score":1}',
    chunk: 'ja also ich war einkaufen',
    expectFallback: false,
    expectContains: 'einkaufen',
  ),
];

/// Ein simulierter Summary-Output: rohe Modell-Antwort [raw] + erwartete Anzahl
/// [expectedCount]. [expectAccept] = muss angenommen werden (sonst Fallback auf
/// die wörtlichen Sätze in der Pipeline). [expectContains] = enthalten, wenn ok.
typedef RawSummaryCase = ({
  String label,
  String raw,
  int expectedCount,
  bool expectAccept,
  String? expectContains,
});

const _summaryCorpus = <RawSummaryCase>[
  (
    label: 'passendes Array (2/2) → akzeptiert',
    raw: '["Streit mit Frau wegen Geld","Joggen gewesen"]',
    expectedCount: 2,
    expectAccept: true,
    expectContains: 'Streit mit Frau wegen Geld',
  ),
  (
    label: 'Array in Markdown-Fence → akzeptiert',
    raw: '```json\n["Beim Arzt gewesen","Miete zahlen"]\n```',
    expectedCount: 2,
    expectAccept: true,
    expectContains: 'Miete zahlen',
  ),
  (
    label: 'zu wenige Bullets → abgelehnt (Anzahl-Guard)',
    raw: '["Nur ein Punkt"]',
    expectedCount: 2,
    expectAccept: false,
    expectContains: null,
  ),
  (
    label: 'zu viele Bullets → abgelehnt (Anzahl-Guard)',
    raw: '["Eins","Zwei","Drei"]',
    expectedCount: 2,
    expectAccept: false,
    expectContains: null,
  ),
  (
    label: 'leerer Bullet → abgelehnt',
    raw: '["Beim Arzt gewesen",""]',
    expectedCount: 2,
    expectAccept: false,
    expectContains: null,
  ),
  (
    label: 'ins Englische übersetzt → abgelehnt (Deutsch-Guard)',
    raw: '["Fight with wife about money","Went jogging today"]',
    expectedCount: 2,
    expectAccept: false,
    expectContains: null,
  ),
  (
    label: 'kein Array/kaputt → abgelehnt',
    raw: 'Hier sind deine Stichpunkte: Streit, Joggen',
    expectedCount: 2,
    expectAccept: false,
    expectContains: null,
  ),
  (
    label: 'Mojibake im Bullet → akzeptiert und repariert',
    raw: '["Streit mit der GroÃŸmutter"]',
    expectedCount: 1,
    expectAccept: true,
    expectContains: 'Großmutter',
  ),
  (
    label: 'Bullets mit umgebendem Whitespace → getrimmt akzeptiert',
    raw: '[" Beim Arzt gewesen ","Miete zahlen"]',
    expectedCount: 2,
    expectAccept: true,
    expectContains: 'Beim Arzt gewesen',
  ),
  (
    label: 'einzelner Bullet (N=1) → akzeptiert',
    raw: '["Nur ein Punkt heute"]',
    expectedCount: 1,
    expectAccept: true,
    expectContains: 'Nur ein Punkt heute',
  ),
  (
    label: 'Array in einem Objekt verpackt → Array wird extrahiert',
    raw: '{"bullets":["Beim Arzt","Miete zahlen"]}',
    expectedCount: 2,
    expectAccept: true,
    expectContains: 'Miete zahlen',
  ),
  (
    label: 'leeres Array bei N=1 → abgelehnt (Anzahl-Guard)',
    raw: '[]',
    expectedCount: 1,
    expectAccept: false,
    expectContains: null,
  ),
];

void main() {
  group('acceptCleanedChunk (Cleanup-Chunk-Entscheidung wie in clean())', () {
    for (final c in _cleanupCorpus) {
      test(c.label, () {
        final out = GemmaCleanupService.acceptCleanedChunk(c.raw, c.chunk);
        if (c.expectFallback) {
          expect(out, c.chunk, reason: 'muss wörtlich auf den Rohchunk zurückfallen');
        } else {
          expect(out, isNot(c.chunk), reason: 'sollte die bereinigte Ausgabe nehmen');
          expect(out, isNot(contains('Ã')), reason: 'kein Mojibake im Ergebnis');
          expect(out, isNot(contains('*')), reason: 'keine Geräusch-Anmerkung im Ergebnis');
          if (c.expectContains != null) expect(out, contains(c.expectContains!));
        }
      });
    }
  });

  group('acceptSummary (Summary-Guard wie in summarize())', () {
    for (final c in _summaryCorpus) {
      test(c.label, () {
        final out = GemmaCleanupService.acceptSummary(c.raw, c.expectedCount);
        if (c.expectAccept) {
          expect(out, isNotNull);
          expect(out!, hasLength(c.expectedCount));
          expect(out.every((b) => b.trim().isNotEmpty), isTrue);
          expect(out.join(' '), isNot(contains('Ã')), reason: 'kein Mojibake');
          if (c.expectContains != null) {
            expect(out.join(' '), contains(c.expectContains!));
          }
        } else {
          expect(out, isNull, reason: 'unbrauchbar → Pipeline nimmt die wörtlichen Sätze');
        }
      });
    }
  });

  // Randfall: die Anzahl-Erhaltung ist der Kern des 1:1-Prinzips (Bullet i ↔
  // Satz i, damit Kategorie/Farbe erhalten bleiben). Bei JEDER Abweichung lehnt
  // der Guard ab, statt die Zuordnung zu verschieben.
  group('acceptSummary erhält die 1:1-Anzahl strikt', () {
    test('N=3 akzeptiert nur exakt 3 Bullets', () {
      expect(GemmaCleanupService.acceptSummary('["A","B","C"]', 3), hasLength(3));
      expect(GemmaCleanupService.acceptSummary('["A","B"]', 3), isNull);
      expect(GemmaCleanupService.acceptSummary('["A","B","C","D"]', 3), isNull);
    });
  });

  // Echo-Schutz: bei inhaltsarmen Sätzen schreibt das LLM das Prompt-Beispiel ab.
  // relateOrFallback ersetzt so einen verwaisten Bullet durch den Quellsatz.
  group('relateOrFallback (Prompt-Echo-Schutz)', () {
    test('verwaister (abgeschriebener) Bullet → wörtlicher Quellsatz', () {
      // Prompt-Beispiel-Echo, das NICHTS mit dem Meta-Satz zu tun hat.
      const source = 'Ich wollte heute einfach mal erzählen, wie mein Tag war.';
      expect(
        GemmaCleanupService.relateOrFallback('Streit mit Frau wegen Geld', source),
        source,
      );
    });

    test('inhaltlich passender Bullet bleibt erhalten', () {
      const source = 'In der Mittagspause habe ich mit meiner Mutter telefoniert.';
      const bullet = 'Telefonat mit Mutter';
      expect(GemmaCleanupService.relateOrFallback(bullet, source), bullet);
    });

    test('sharesContentWord ignoriert reine Funktions-/Füllwörter', () {
      // Nur „heute"/„einfach" (Stoppwörter) gemeinsam → gilt NICHT als verwandt.
      expect(
        GemmaCleanupService.sharesContentWord(
            'heute einfach', 'heute war es einfach'),
        isFalse,
      );
      // Echtes Inhaltswort geteilt → verwandt.
      expect(
        GemmaCleanupService.sharesContentWord(
            'Joggen im Park', 'Ich war joggen'),
        isTrue,
      );
    });
  });
}
