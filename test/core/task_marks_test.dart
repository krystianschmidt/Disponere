// Reine Logik der Aufgaben-Unterstreichung: welche Char-Bereiche im bereinigten
// Text gehören zu welcher Aufgabe (Anker = sourceText ?? text). Cursor-Matching,
// damit doppelte Vorkommen / mehrere Aufgaben ihre jeweilige Stelle treffen.

import 'package:disponere/core/text/task_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('findet einen Anker und liefert die richtige Char-Spanne', () {
    const text = 'Heute war viel los. Ich muss die Rechnung senden. Dann Feierabend.';
    final ranges = taskAnchorRanges(text, ['Ich muss die Rechnung senden.']);
    expect(ranges, hasLength(1));
    final r = ranges.single;
    expect(text.substring(r.start, r.end), 'Ich muss die Rechnung senden.');
    expect(r.index, 0);
  });

  test('mehrere Aufgaben werden nach Position sortiert (index bleibt erhalten)', () {
    const text = 'Erst A erledigen. Dazwischen Text. Dann B kaufen.';
    // Bewusst „verkehrte" Eingabereihenfolge → index muss trotzdem stimmen.
    final ranges = taskAnchorRanges(text, ['Dann B kaufen.', 'Erst A erledigen.']);
    expect(ranges, hasLength(2));
    // Nach Position sortiert: erst „Erst A…" (index 1), dann „Dann B…" (index 0).
    expect(ranges[0].index, 1);
    expect(text.substring(ranges[0].start, ranges[0].end), 'Erst A erledigen.');
    expect(ranges[1].index, 0);
    expect(text.substring(ranges[1].start, ranges[1].end), 'Dann B kaufen.');
  });

  test('doppelt vorkommender Anker: zwei Aufgaben treffen je ein Vorkommen', () {
    const text = 'Rechnung senden. Später nochmal Rechnung senden.';
    final ranges = taskAnchorRanges(text, ['Rechnung senden.', 'Rechnung senden.']);
    expect(ranges, hasLength(2));
    // Zwei disjunkte Treffer (nicht beide auf dem ersten Vorkommen).
    expect(ranges[0].start, lessThan(ranges[1].start));
    expect(ranges[0].end, lessThanOrEqualTo(ranges[1].start));
  });

  test('nicht auffindbarer Anker fällt still weg (Aufgabe bleibt, nur ohne Marke)', () {
    const text = 'Ein ganz anderer Text.';
    final ranges = taskAnchorRanges(text, ['kommt hier nicht vor', 'Ein ganz anderer Text.']);
    expect(ranges, hasLength(1));
    expect(ranges.single.index, 1);
  });

  test('leere/whitespace-Anker werden ignoriert', () {
    const text = 'Etwas Text.';
    expect(taskAnchorRanges(text, ['', '   ']), isEmpty);
  });

  group('taskLockedWords (Pinsel-Sperre auf Aufgaben-Stellen)', () {
    test('sperrt jedes vom Bereich berührte Wort', () {
      const text = 'Heute Rechnung senden dann Feierabend';
      // Bereich „Rechnung senden" = Wörter 1 und 2.
      final locked = taskLockedWords(text, [(start: 6, end: 21)]);
      expect(locked, {1, 2});
    });

    test('teilweise überdecktes Wort zählt als gesperrt (kein Halb-Übermalen)', () {
      const text = 'Heute Rechnung senden';
      // Bereich endet MITTEN in „Rechnung".
      final locked = taskLockedWords(text, [(start: 6, end: 10)]);
      expect(locked, {1});
    });

    test('ohne Aufgaben ist nichts gesperrt', () {
      expect(taskLockedWords('a b c', const []), isEmpty);
    });
  });
}
