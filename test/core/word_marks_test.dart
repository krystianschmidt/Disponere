// Unit-Tests für das Wort-Marks-Mapping (Bearbeiten-Modus): Statements ↔
// Wort-Index-Sets ↔ zusammenhängende Läufe. Kern-Invariante: Roundtrip erhält
// die wörtlichen Teilstrings (Voraussetzung für Inline-Färbung).

import 'package:disponere/core/text/word_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('wordIndexAt (Pointer → Wort)', () {
    final words = wordSpans('Heute war Büro');

    test('exakter Treffer im Wort', () {
      expect(wordIndexAt(words, 0), 0);
      expect(wordIndexAt(words, 7), 1); // in „war"
      expect(wordIndexAt(words, 12), 2);
    });

    test('Leerzeichen: exakt = kein Wort, nearest = das davor', () {
      final gap = words[0].end; // Leerzeichen nach „Heute"
      expect(wordIndexAt(words, gap), isNull);
      expect(wordIndexAt(words, gap, nearest: true), 0);
    });

    test('vor dem ersten Wort / leerer Text', () {
      expect(wordIndexAt(words, -1, nearest: true), 0);
      expect(wordIndexAt(const [], 5, nearest: true), isNull);
    });
  });

  const text = 'Heute war ich im Büro. Danach war ich noch joggen.';
  // Wörter:      0     1   2   3  4     5      6   7   8    9

  group('wordSpans', () {
    test('liefert Wörter mit korrekten Positionen', () {
      final w = wordSpans(text);
      expect(w, hasLength(10));
      expect(text.substring(w[4].start, w[4].end), 'Büro.');
      expect(text.substring(w[9].start, w[9].end), 'joggen.');
    });

    test('leerer Text → leer', () => expect(wordSpans('   '), isEmpty));
  });

  group('wordMarksFromStatements', () {
    test('Statement-Bereich markiert genau seine Wörter', () {
      final marks = wordMarksFromStatements(text, [
        (text: 'Heute war ich im Büro.', categoryId: 'arbeit'),
      ]);
      expect(marks['arbeit'], {0, 1, 2, 3, 4});
    });

    test('zwei Kategorien, Duplikat-Wörter getrennt zugeordnet', () {
      final marks = wordMarksFromStatements(text, [
        (text: 'Heute war ich im Büro.', categoryId: 'arbeit'),
        (text: 'Danach war ich noch joggen.', categoryId: 'gesundheit'),
      ]);
      expect(marks['arbeit'], {0, 1, 2, 3, 4});
      expect(marks['gesundheit'], {5, 6, 7, 8, 9});
    });

    test('INVARIANTE: überlappende Statements → ein Wort gehört EINER Kategorie '
        '(erste gewinnt, wie die Anzeige)', () {
      final marks = wordMarksFromStatements(text, [
        (text: 'Heute war ich im Büro.', categoryId: 'arbeit'),
        (text: 'im Büro. Danach war', categoryId: 'gefuehle'), // überlappt 3+4
      ]);
      expect(marks['arbeit'], {0, 1, 2, 3, 4});
      expect(marks['gefuehle'], {5, 6}); // nur die nicht schon vergebenen
      // Kein Wort doppelt:
      final all = [...marks['arbeit']!, ...marks['gefuehle']!];
      expect(all.toSet().length, all.length);
    });

    test('Kategorie ohne verbleibende Wörter fällt weg', () {
      final marks = wordMarksFromStatements(text, [
        (text: 'Heute war ich im Büro.', categoryId: 'arbeit'),
        (text: 'Heute war ich', categoryId: 'gefuehle'), // komplett überlappt
      ]);
      expect(marks.containsKey('gefuehle'), isFalse);
    });
  });

  group('remapWordMarks (Marks überleben Textänderungen im Editierfeld)', () {
    test('Einfügung VOR den Marks verschiebt die Indizes', () {
      // "Gestern und" vorne eingefügt → +2 Wörter.
      const edited = 'Gestern und $text';
      final out = remapWordMarks(text, edited, {'a': {5, 6}});
      expect(out['a'], {7, 8});
    });

    test('Löschung NACH den Marks lässt sie unangetastet', () {
      const edited = 'Heute war ich im Büro. Danach war ich';
      final out = remapWordMarks(text, edited, {'a': {0, 1, 2}});
      expect(out['a'], {0, 1, 2});
    });

    test('Tippfehler-Korrektur IM markierten Wort entfärbt nicht '
        '(gleiche Wortzahl im editierten Bereich)', () {
      const edited = 'Heute war ich im Buero. Danach war ich noch joggen.';
      final out = remapWordMarks(text, edited, {'a': {3, 4}});
      expect(out['a'], {3, 4});
    });

    test('ersetzter Bereich mit anderer Wortzahl verliert dort die Marks, '
        'Rest bleibt', () {
      // "war ich im Büro." (4 Wörter) → "blieb ich den ganzen Tag daheim."
      // (6 Wörter): Marks im ersetzten Bereich weg, Suffix-Marks verschoben.
      const edited = 'Heute blieb ich den ganzen Tag daheim. '
          'Danach war ich noch joggen.';
      final out = remapWordMarks(text, edited, {
        'a': {0, 1, 2, 3, 4}, // Heute + ersetzter Bereich
        'b': {8, 9}, // noch joggen. (Suffix)
      });
      expect(out['a'], {0}); // nur "Heute" überlebt
      expect(out['b'], {10, 11}); // +2 Wörter verschoben
    });

    test('unveränderter Text → identische Marks', () {
      final marks = {'a': {1, 2}};
      expect(remapWordMarks(text, text, marks), same(marks));
    });

    test('Indizes außerhalb des neuen Texts werden verworfen', () {
      const edited = 'Heute war.';
      final out = remapWordMarks(text, edited, {'a': {8, 9}});
      expect(out.containsKey('a'), isFalse);
    });
  });

  group('runsFromWordMarks', () {
    test('zusammenhängender Lauf → EIN wörtlicher Teilstring', () {
      final runs = runsFromWordMarks(text, {1, 2, 3});
      expect(runs, hasLength(1));
      expect(runs.single.text, 'war ich im');
      expect(runs.single.firstWord, 1);
      expect(text.contains(runs.single.text), isTrue);
    });

    test('Lücke → zwei Läufe', () {
      final runs = runsFromWordMarks(text, {0, 1, 8, 9});
      expect(runs, hasLength(2));
      expect(runs[0].text, 'Heute war');
      expect(runs[1].text, 'noch joggen.');
    });

    test('Roundtrip: Statements → Marks → Läufe erhält die Texte', () {
      final marks = wordMarksFromStatements(text, [
        (text: 'Heute war ich im Büro.', categoryId: 'a'),
        (text: 'noch joggen.', categoryId: 'b'),
      ]);
      expect(runsFromWordMarks(text, marks['a']!).single.text,
          'Heute war ich im Büro.');
      expect(runsFromWordMarks(text, marks['b']!).single.text, 'noch joggen.');
    });

    test('ungültige Indizes werden ignoriert, leer → leer', () {
      expect(runsFromWordMarks(text, {}), isEmpty);
      expect(runsFromWordMarks(text, {-1, 99}), isEmpty);
    });
  });
}
