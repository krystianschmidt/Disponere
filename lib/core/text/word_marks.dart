// Wort-genaue Markierung (Bearbeiten-Modus, Design-Mockup): Das Mockup markiert
// EINZELNE WÖRTER pro Kategorie (antippen/darüberwischen). Unser Datenmodell
// speichert Statements (wörtliche Teilstrings + Kategorie). Diese pure Helfer
// übersetzen verlustfrei zwischen beiden Welten:
//
//   Statements ──(wordMarksFromStatements)──▶ Wort-Index-Sets pro Kategorie
//   Wort-Index-Sets ──(runsFromWordMarks)──▶ zusammenhängende Wort-Läufe
//                                             (= Texte neuer Statements)
//
// Host-testbar ohne Flutter; die Detail-Ansicht nutzt sie für Draft & Commit.

import 'package:disponere/core/text/text_utils.dart';

/// Ein Wort im Text mit seiner wörtlichen Position (für Substring-Bildung).
typedef WordSpan = ({String text, int start, int end});

/// Zerlegt [text] in Wörter mit Zeichen-Positionen (Whitespace-getrennt).
List<WordSpan> wordSpans(String text) {
  final out = <WordSpan>[];
  for (final m in RegExp(r'\S+').allMatches(text)) {
    out.add((text: m.group(0)!, start: m.start, end: m.end));
  }
  return out;
}

/// Wort-Index an einer Zeichen-Position — die Pointer→Wort-Zuordnung der
/// Markier-Flächen (Pinsel wie Aufgaben-Auswahl).
///
/// [nearest] = für das ZIEHEN: liegt die Position auf einem Leerzeichen oder
/// hinter dem Zeilenende, gilt das zuletzt begonnene Wort. Ohne das fiele die
/// Auswahl beim Überstreichen einer Lücke kurz zurück und die Markierung
/// flatterte (Geräte-Befund 2026-07-24). Beim ANTIPPEN bleibt es exakt
/// (`nearest: false` → null, es passiert nichts).
int? wordIndexAt(List<WordSpan> words, int charOffset, {bool nearest = false}) {
  for (var i = 0; i < words.length; i++) {
    if (charOffset >= words[i].start && charOffset < words[i].end) return i;
  }
  if (!nearest) return null;
  for (var i = words.length - 1; i >= 0; i--) {
    if (words[i].start <= charOffset) return i;
  }
  return words.isEmpty ? null : 0;
}

/// Statements → Wort-Marks: welche Wort-Indizes gehören zu welcher Kategorie.
/// Nutzt dasselbe Cursor-Matching wie die Anzeige (Duplikate treffen ihr
/// jeweiliges Vorkommen). Ein Wort zählt als markiert, wenn es sich mit dem
/// Statement-Bereich überschneidet.
///
/// INVARIANTE: Ein Wort gehört zu GENAU EINER Kategorie (eine Färbung). Bei
/// überlappenden Statements (Altbestand) gewinnt das erste — dieselbe Regel,
/// nach der auch die Anzeige überlappende Spätere verwirft. Der Pinsel hält
/// die Invariante beim Markieren aufrecht (Übermalen ÜBERSCHREIBT die alte
/// Kategorie), der Commit erzeugt damit nie wieder überlappende Statements.
Map<String, Set<int>> wordMarksFromStatements(
  String text,
  List<({String text, String categoryId})> statements,
) {
  final words = wordSpans(text);
  final marks = <String, Set<int>>{};
  final taken = <int>{};
  final ranges =
      matchPhrasesInOrder(text, [for (final s in statements) s.text]);
  for (final r in ranges) {
    final catId = statements[r.phraseIndex].categoryId;
    final set = marks.putIfAbsent(catId, () => <int>{});
    for (var i = 0; i < words.length; i++) {
      if (words[i].start < r.end && words[i].end > r.start && taken.add(i)) {
        set.add(i);
      }
    }
  }
  marks.removeWhere((_, set) => set.isEmpty);
  return marks;
}

/// Überträgt Wort-Marks von [oldText] auf [newText] (Tippen im Editierfeld):
/// Wort-genauer Präfix/Suffix-Vergleich — unveränderte Wörter am Anfang behalten
/// ihren Index, unveränderte am Ende verschieben sich um die Wortzahl-Differenz.
/// Für den editierten Mittelteil gilt: gleiche Wortzahl → Marks bleiben auf
/// ihrer Position (Tippfehler-Korrektur IM Wort entfärbt nicht); andere
/// Wortzahl → diese Marks entfallen (die Wortstruktur wurde dort ersetzt).
/// Wird pro Tastendruck aufgerufen — die Änderung ist dann immer lokal klein.
Map<String, Set<int>> remapWordMarks(
  String oldText,
  String newText,
  Map<String, Set<int>> marks,
) {
  if (oldText == newText) return marks;
  final ow = [for (final w in wordSpans(oldText)) w.text];
  final nw = [for (final w in wordSpans(newText)) w.text];
  var prefix = 0;
  while (prefix < ow.length && prefix < nw.length && ow[prefix] == nw[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < ow.length - prefix &&
      suffix < nw.length - prefix &&
      ow[ow.length - 1 - suffix] == nw[nw.length - 1 - suffix]) {
    suffix++;
  }
  final midUnchanged = (ow.length - prefix - suffix) == (nw.length - prefix - suffix);
  final delta = nw.length - ow.length;

  final out = <String, Set<int>>{};
  for (final e in marks.entries) {
    final set = <int>{};
    for (final i in e.value) {
      final int? j;
      if (i < prefix) {
        j = i;
      } else if (i >= ow.length - suffix) {
        j = i + delta;
      } else {
        j = midUnchanged ? i : null;
      }
      if (j != null && j >= 0 && j < nw.length) set.add(j);
    }
    if (set.isNotEmpty) out[e.key] = set;
  }
  return out;
}

/// Zusammenhängende Wort-Läufe einer Kategorie → wörtliche Teilstrings
/// (= die Texte der neuen Statements) mit dem Start-Wort-Index als Reihenfolge.
List<({String text, int firstWord})> runsFromWordMarks(
  String text,
  Set<int> markedWords,
) {
  final words = wordSpans(text);
  final sorted = markedWords.where((i) => i >= 0 && i < words.length).toList()
    ..sort();
  if (sorted.isEmpty) return const [];

  final runs = <({String text, int firstWord})>[];
  var runStart = sorted.first;
  var prev = sorted.first;
  void close(int last) {
    runs.add((
      text: text.substring(words[runStart].start, words[last].end),
      firstWord: runStart,
    ));
  }

  for (final i in sorted.skip(1)) {
    if (i != prev + 1) {
      close(prev);
      runStart = i;
    }
    prev = i;
  }
  close(prev);
  return runs;
}
