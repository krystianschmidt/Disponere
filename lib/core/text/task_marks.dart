import 'text_utils.dart';
import 'word_marks.dart';

/// Lokalisiert die Aufgaben-Anker (`sourceText ?? text`) im bereinigten Notiz-
/// Text — für die Unterstreichung der Aufgaben im Fließtext. Rein & determinis-
/// tisch (kein Flutter/Color), damit host-testbar.
///
/// Vorgehen: jeden Anker per erstem Vorkommen einordnen, nach Position sortieren
/// und dann per Cursor matchen ([matchPhrasesInOrder]). So treffen doppelt
/// vorkommende Anker bzw. mehrere Aufgaben ihre JEWEILIGE Stelle statt alle das
/// erste Vorkommen. Nicht auffindbare Anker (z. B. nach Textänderung) fallen
/// still weg — die Aufgabe bleibt, nur ohne Unterstreichung.
///
/// Rückgabe je Treffer: `(start, end, index)`, wobei `index` die Position des
/// Ankers in [anchors] ist (damit der Aufrufer Farbe/Aufgabe zuordnen kann).
List<({int start, int end, int index})> taskAnchorRanges(
    String text, List<String> anchors) {
  final indexed = <({String anchor, int at, int index})>[];
  for (var k = 0; k < anchors.length; k++) {
    final a = anchors[k].trim();
    if (a.isEmpty) continue;
    final at = text.indexOf(a);
    if (at < 0) continue;
    indexed.add((anchor: a, at: at, index: k));
  }
  indexed.sort((a, b) => a.at.compareTo(b.at));
  final out = <({int start, int end, int index})>[];
  for (final r in matchPhrasesInOrder(text, [for (final e in indexed) e.anchor])) {
    out.add((start: r.start, end: r.end, index: indexed[r.phraseIndex].index));
  }
  return out;
}

/// Wort-Indizes, die von einem Aufgaben-Bereich überdeckt werden (Überschneidung
/// genügt). Für den Kategorie-Pinsel sind diese Wörter GESPERRT: eine Aufgabe
/// behält die Kategorie ihres Textes — sonst stünde die Unterstreichung in der
/// alten Farbe über Text in einer neuen Kategorie (Geräte-Befund 2026-07-24).
Set<int> taskLockedWords(
    String text, List<({int start, int end})> taskRanges) {
  if (taskRanges.isEmpty) return const {};
  final words = wordSpans(text);
  final out = <int>{};
  for (var i = 0; i < words.length; i++) {
    for (final r in taskRanges) {
      if (words[i].start < r.end && words[i].end > r.start) {
        out.add(i);
        break;
      }
    }
  }
  return out;
}
