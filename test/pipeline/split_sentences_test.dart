// Unit-Test für den Satz-Split, der die Segmente bildet (Basis für Färbung +
// Klassifikation). Kernfall aus einer echten Aufnahme: eine Ellipse („…"/„...")
// mitten im Satz darf ihn NICHT in Bruchstücke zerreißen ("ein bisschen... ...
// spürtiger aus dem Bett" wurde sonst zu zwei Mini-Segmenten und beide fielen
// bei der Klassifikation als neutral durch).

import 'package:disponere/core/text/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('splitSentences', () {
    test('trennt normale Sätze an . ! ?', () {
      expect(
        splitSentences('Heute war gut. War es wirklich? Ja!'),
        ['Heute war gut.', 'War es wirklich?', 'Ja!'],
      );
    });

    test('zerreißt einen Satz nicht an einer Ellipse mitten drin', () {
      expect(
        splitSentences(
            'Ich hatte etwas wenig Schlaf und bin deshalb ein bisschen... '
            '...spürtiger aus dem Bett gekommen.'),
        ['Ich hatte etwas wenig Schlaf und bin deshalb ein bisschen... '
            '...spürtiger aus dem Bett gekommen.'],
      );
    });

    test('trennt an „..." nur, wenn ein echter Satzanfang folgt', () {
      expect(
        splitSentences(
            'Diese Müdigkeit hat sich... Es war ein Tag voller Herausforderungen.'),
        ['Diese Müdigkeit hat sich...', 'Es war ein Tag voller Herausforderungen.'],
      );
    });

    test('erzeugt kein eigenständiges Satzzeichen-Fragment (Ellipse bleibt am Satz)', () {
      // Die „..." hängt am vorherigen Satz statt als leeres Fragment aufzutauchen
      // — jedes Segment bleibt ein wörtlicher Teilstring (für die Inline-Färbung).
      final segs = splitSentences('Alles gut. ... Und weiter geht es.');
      expect(segs, ['Alles gut. ...', 'Und weiter geht es.']);
      expect(segs.any((s) => !RegExp(r'[A-Za-zÄÖÜäöüß0-9]').hasMatch(s)), isFalse);
    });

    test('behält jedes Segment als wörtlichen Teilstring (für Inline-Färbung)', () {
      const text = 'Meine Familie geht es gut. Auf der Arbeit habe ich Stress.';
      for (final seg in splitSentences(text)) {
        expect(text.contains(seg), isTrue, reason: '„$seg" nicht in Original');
      }
    });

    // Klausel-Trennung (Fund: gemischte Sätze fielen nur EINER Kategorie zu).
    test('trennt zwei Themen an „, und " in zwei Segmente', () {
      const text = 'Abends war ich noch joggen im Park, und ich muss unbedingt '
          'die Stromrechnung zahlen.';
      final segs = splitSentences(text);
      expect(segs, hasLength(2));
      expect(segs[0], 'Abends war ich noch joggen im Park');
      expect(segs[1], 'ich muss unbedingt die Stromrechnung zahlen.');
      for (final s in segs) {
        expect(text.contains(s), isTrue, reason: '„$s" nicht Teilstring');
      }
    });

    test('trennt NICHT, wenn ein Teil zu kurz ist (< 4 Wörter)', () {
      const text = 'Ich war beim Arzt, und alles gut.';
      expect(splitSentences(text), [text]);
    });

    test('trennt NICHT an „und" ohne Komma (z.B. Aufzählung)', () {
      const text = 'Meine Frau und ich hatten ein langes Gespräch am Abend.';
      expect(splitSentences(text), [text]);
    });

    // Run-on-Trennung (Geräte-Befund 2026-07-05): echte gesprochene Sprache
    // liefert lange Bandwurmsätze OHNE Komma vor der Konjunktion — die müssen
    // trotzdem in klassifizierbare Teilsätze zerfallen.
    test('trennt langen Run-on an „und deshalb" auch ohne Komma (echtes Geräte-Transkript)', () {
      // Wörtlich aus logcat (Aufnahme 2): blieb vorher EIN 140-Zeichen-Segment
      // → e5-Embedding verwässert → falsche Kategorie.
      const text = 'Ich bin auch früh ins Bett gegangen und deshalb denke ich, '
          'dass ich einen guten Tag habe und kann mich so besser auf die Arbeit '
          'vorbereiten.';
      final segs = splitSentences(text);
      expect(segs, hasLength(2));
      expect(segs[0], 'Ich bin auch früh ins Bett gegangen');
      expect(segs[1], startsWith('deshalb denke ich'));
      for (final s in segs) {
        expect(text.contains(s), isTrue, reason: '„$s" nicht Teilstring');
      }
    });

    test('lässt lange EIN-Aussage-Sätze ganz (kein Split an „und" + Nomen)', () {
      // Wörtlich aus logcat (Aufnahme 3): 240 Zeichen, aber EINE Aussage —
      // „Datenschutz und Eigenständigkeit" darf nicht zerrissen werden.
      const text = 'Da soll es um einen HomeLab Service gehen, bei dem ich '
          'Privatpersonen zeigen kann, welche Möglichkeiten sie haben, um sich '
          'ihr eigenes HomeLab aufzubauen, gerade in Bezug auf Datenschutz und '
          'Eigenständigkeit, um auch Abofallen zu entfliehen.';
      expect(splitSentences(text), [text]);
    });

    test('kurze Sätze bleiben von der Run-on-Trennung unberührt', () {
      const text = 'Ich war joggen und ich war einkaufen.';
      expect(splitSentences(text), [text]); // < 100 Zeichen → kein Trigger
    });

    test('trennt an „und seitdem" (Geräte-Befund 2026-07-07: Streit+Gefühl blieb '
        'ein langes Segment → eine überlange Bullet)', () {
      const text = 'Ich hatte heute ziemlich Streit mit meiner Freundin wegen so '
          'einer Kleinigkeit und seitdem fühle ich mich irgendwie total leer und '
          'antriebslos.';
      final segs = splitSentences(text);
      expect(segs, hasLength(2));
      expect(segs[0], 'Ich hatte heute ziemlich Streit mit meiner Freundin wegen so einer Kleinigkeit');
      expect(segs[1], startsWith('seitdem fühle ich mich'));
      // „leer und antriebslos" bleibt zusammen (kein Split an „und" + Nomen/Adj).
      expect(segs[1], endsWith('leer und antriebslos.'));
    });
  });

  // Inline-Färbung: Statement-Texte im Fließtext wiederfinden. Der Cursor sorgt
  // dafür, dass DOPPELT vorkommende Segmente ihr jeweiliges Vorkommen treffen
  // (Bug-Fix 2026-07-06: vorher matchten beide aufs erste → Duplikat weder
  // gefärbt noch antippbar).
  group('matchPhrasesInOrder', () {
    test('findet Phrasen in Reihenfolge an den richtigen Positionen', () {
      const text = 'Ich war joggen. Danach habe ich gegessen.';
      final r = matchPhrasesInOrder(text, ['Ich war joggen.', 'Danach habe ich gegessen.']);
      expect(r, hasLength(2));
      expect(text.substring(r[0].start, r[0].end), 'Ich war joggen.');
      expect(text.substring(r[1].start, r[1].end), 'Danach habe ich gegessen.');
    });

    test('doppeltes Segment trifft sein ZWEITES Vorkommen (nicht zweimal das erste)', () {
      const text = 'Es war gut. Wirklich. Es war gut.';
      final r = matchPhrasesInOrder(text, ['Es war gut.', 'Wirklich.', 'Es war gut.']);
      expect(r, hasLength(3));
      expect(r[0].start, 0);
      expect(r[2].start, greaterThan(r[1].end - 1),
          reason: 'Duplikat muss NACH dem ersten Vorkommen liegen');
      expect(text.substring(r[2].start, r[2].end), 'Es war gut.');
    });

    test('case-insensitiv, nicht gefundene Phrasen fallen weg', () {
      const text = 'Heute war ein guter Tag.';
      final r = matchPhrasesInOrder(text, ['heute war', 'gibt es nicht']);
      expect(r, hasLength(1));
      expect(r[0].phraseIndex, 0);
    });

    test('unerwartete Reihenfolge: Fallback ab Textanfang statt Verlust', () {
      const text = 'Alpha kommt zuerst. Beta danach.';
      final r = matchPhrasesInOrder(text, ['Beta danach.', 'Alpha kommt zuerst.']);
      expect(r, hasLength(2)); // beide gefunden, wenn auch out-of-order
    });
  });
}
