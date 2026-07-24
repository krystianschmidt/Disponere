import 'package:flutter/painting.dart';

/// Zeichenweise Text-Markierungen → fertige [TextSpan]s. **Eine** Quelle für
/// alle markierten Fließtexte der App (Anzeige, Ergebnis-Screen, Bearbeiten-
/// Modus, Editierfeld).
///
/// Warum zeichenweise: Kategorie-Farbe (Statements), Aufgaben-Unterstreichung
/// und die pulsierende Hervorhebung überlappen sich beliebig — Zeichen-Arrays
/// verschmelzen sie verlustfrei, benachbarte Zeichen mit gleichem Zustand werden
/// zu einem Span zusammengefasst.
///
/// Markierte Bereiche werden **zusammenhängend** gesetzt (inkl. der Leerzeichen
/// zwischen den Wörtern), weil ein Bereich als ein Stück gelesen wird.
///
/// Die pulsierende Hintergrund-Markierung liegt bewusst NICHT hier, sondern in
/// einem CustomPainter hinter dem Text: nur so bekommt sie runde Ecken und muss
/// pro Animationsbild nicht den ganzen Span-Baum neu bauen (das ruckelte beim
/// Wischen). Damit der Painter exakt sitzt, muss sein TextPainter mit
/// demselben Span UND derselben Breite layouten — bei `TextField`/
/// `SelectableText` abzüglich [editableCaretMargin].
/// Um wie viel schmaler ein `EditableText` (`TextField`, `SelectableText`) seinen
/// Text umbricht als das Widget breit ist: `RenderEditable` zieht für den Cursor
/// `_kCaretGap (1.0) + cursorWidth (2.0)` ab (`rendering/editable.dart`,
/// `availableMaxWidth`). Ein Painter dahinter MUSS denselben Abzug nehmen, sonst
/// bricht er anders um und die Markierung sitzt auf manchen Zeilen verschoben —
/// genau der Geräte-Befund vom 2026-07-24 („hört vor dem Satzende auf").
const double editableCaretMargin = 3.0;

class TextMarks {
  TextMarks(this.text)
      : color = List<Color?>.filled(text.length, null),
        underline = List<Color?>.filled(text.length, null),
        hintUnderline = List<Color?>.filled(text.length, null);

  final String text;

  /// Schriftfarbe (Kategorie) — gefärbte Zeichen werden zugleich halbfett.
  final List<Color?> color;

  /// Durchgezogene Unterstreichung (Aufgabe).
  final List<Color?> underline;

  /// Gepunktete Hinweis-Unterstreichung (freies, markierbares Wort im Pinsel-
  /// Modus). Gilt nur, wo keine echte [underline] liegt.
  final List<Color?> hintUnderline;

  void setColor(int start, int end, Color? c) => _fill(color, start, end, c);
  void setUnderline(int start, int end, Color? c) =>
      _fill(underline, start, end, c);
  void setHintUnderline(int start, int end, Color? c) =>
      _fill(hintUnderline, start, end, c);

  static void _fill(List<Color?> a, int start, int end, Color? c) {
    for (var i = start < 0 ? 0 : start; i < end && i < a.length; i++) {
      a[i] = c;
    }
  }

  bool _sameAt(int a, int b) =>
      color[a] == color[b] &&
      underline[a] == underline[b] &&
      hintUnderline[a] == hintUnderline[b];

  TextStyle _styleAt(int i) {
    final c = color[i];
    final u = underline[i] ?? hintUnderline[i];
    final dotted = underline[i] == null && hintUnderline[i] != null;
    return TextStyle(
      color: c,
      fontWeight: c != null ? FontWeight.w600 : null,
      decoration: u != null ? TextDecoration.underline : null,
      decorationStyle: dotted ? TextDecorationStyle.dotted : null,
      decorationColor: u?.withValues(alpha: dotted ? 1.0 : 0.85),
      decorationThickness: u != null && !dotted ? 2.0 : null,
    );
  }

  /// Baut den Span-Baum: gleiche aufeinanderfolgende Zustände werden zu einem
  /// Span zusammengefasst. [style] ist der Basisstil des ganzen Textes.
  TextSpan build({TextStyle? style}) {
    final n = text.length;
    if (n == 0) return TextSpan(style: style, text: '');
    final children = <TextSpan>[];
    var i = 0;
    while (i < n) {
      var j = i + 1;
      while (j < n && _sameAt(i, j)) {
        j++;
      }
      children.add(TextSpan(text: text.substring(i, j), style: _styleAt(i)));
      i = j;
    }
    return TextSpan(style: style, children: children);
  }
}
