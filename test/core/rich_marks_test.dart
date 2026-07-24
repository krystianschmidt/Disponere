// Zeichenweise Text-Markierungen → Spans ([TextMarks]). Der gemeinsame
// Baustein für alle markierten Fließtexte (Anzeige, Ergebnis, Bearbeiten).
// Wichtig: Markierungen liegen IM Span (kein zweiter TextPainter dahinter) und
// laufen über Leerzeichen durch.

import 'package:disponere/core/text/rich_marks.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const _rot = Color(0xFFFF0000);
const _blau = Color(0xFF0000FF);

List<TextSpan> _children(TextSpan s) => (s.children ?? const <InlineSpan>[])
    .whereType<TextSpan>()
    .toList();

void main() {
  test('gleiche Zustände werden zu EINEM Span zusammengefasst', () {
    final m = TextMarks('Heute war Büro')..setColor(0, 9, _rot);
    final parts = _children(m.build());
    expect(parts.map((s) => s.text), ['Heute war', ' Büro']);
    expect(parts.first.style?.color, _rot);
    expect(parts.first.style?.fontWeight, FontWeight.w600);
    expect(parts.last.style?.color, isNull);
  });

  test('Unterstreichung läuft DURCH die Leerzeichen (ein Bereich, ein Span)', () {
    final m = TextMarks('a b c')..setUnderline(0, 5, _rot);
    final parts = _children(m.build());
    expect(parts, hasLength(1));
    expect(parts.single.text, 'a b c');
    expect(parts.single.style?.decoration, TextDecoration.underline);
  });

  test('Farbe + Unterstreichung überlappen sich verlustfrei', () {
    final m = TextMarks('Rechnung senden heute')
      ..setColor(0, 15, _rot) // „Rechnung senden" = Kategorie
      ..setUnderline(9, 21, _blau); // „senden heute" = Aufgabe
    final parts = _children(m.build());
    expect(parts.map((s) => s.text), ['Rechnung ', 'senden', ' heute']);
    expect(parts[1].style?.color, _rot);
    expect(parts[1].style?.decoration, TextDecoration.underline);
    expect(parts[2].style?.color, isNull);
    expect(parts[2].style?.decoration, TextDecoration.underline);
  });

  test('Hinweis-Unterstreichung ist gepunktet und weicht der echten', () {
    final m = TextMarks('a b')
      ..setHintUnderline(0, 3, _rot)
      ..setUnderline(2, 3, _blau);
    final parts = _children(m.build());
    expect(parts.first.style?.decorationStyle, TextDecorationStyle.dotted);
    expect(parts.last.style?.decorationStyle, isNull, reason: 'durchgezogen');
    expect(parts.last.style?.decorationColor?.a, closeTo(0.85, 0.01));
  });

  test('spätere Markierung überschreibt die frühere im selben Bereich', () {
    final m = TextMarks('a b')
      ..setColor(0, 3, _rot)
      ..setColor(0, 3, _blau);
    expect(_children(m.build()).single.style?.color, _blau);
  });

  test('leerer Text ergibt einen leeren Span (kein Absturz)', () {
    expect(TextMarks('').build().toPlainText(), '');
  });

  test('Bereiche außerhalb des Textes werden abgeschnitten', () {
    final m = TextMarks('ab')..setColor(-5, 99, _rot);
    expect(_children(m.build()).single.text, 'ab');
  });
}
