// Gemeinsame Text-Helfer für die Pipeline (Cleanup + Klassifikation).

import 'package:disponere/core/lang/language_config.dart';

/// Satz-Split für Segmentierung und Inline-Färbung. **Jeder Rückgabe-String ist
/// ein wörtlicher Teilstring von [text]** — Voraussetzung dafür, dass die UI die
/// klassifizierten Stellen zuverlässig im Fließtext einfärben kann.
///
/// Trennt NICHT an Ellipsen („…"/„...") mitten im Satz: es wird nur getrennt,
/// wenn nach dem Satzzeichen ein echter Satzanfang folgt (Großbuchstabe/Ziffer/
/// Anführungszeichen). So bleibt „ein bisschen... ...spürtig" EIN Segment statt
/// in Bruchstücke zu zerfallen. Reine Satzzeichen-Fragmente fallen raus. Die
/// Liste kann leer sein — Caller entscheidet über einen Fallback (z.B. [text]).
///
/// [language] wählt die Sprach-Muster (Satzanfangs-Zeichenklasse, Konjunktions-/
/// Adverb-Listen) aus der LanguageConfig — Default Deutsch, dort byte-identisch
/// zu den früheren Regexen dieses Files.
// TODO(phase3, eigener Branch): Aufzaehlungen mit GEMISCHTEN Kategorien
//   (Beispiel: einkaufen + Waesche waschen + Stromrechnung bezahlen) feiner
//   splitten, damit Klassifikation/Faerbung/Aufgaben JEDES Item einzeln behandeln
//   (Ansatz A, beschlossen 2026-07-12). Nur ENUMERATIONEN (Komma + Konjunktion,
//   kurze Items) trennen; normale Saetze unangetastet; danach Gold-Set neu pruefen.
List<String> splitSentences(String text, {String language = 'de'}) {
  final cfg = languageConfigFor(language);
  final sentences = text
      .split(cfg.sentenceSplitPattern)
      .map((s) => s.trim())
      .where((s) => cfg.meaningfulCharPattern.hasMatch(s))
      .toList();
  // Feinere Segmentierung: unabhängige Teilsätze an STARKEN Klausel-Grenzen
  // (Komma + „und/dann/aber/oder/sondern/denn") trennen. So ergibt ein Satz mit
  // zwei Themen („…joggen, und ich muss die Rechnung zahlen") ZWEI Segmente →
  // zwei Kategorien/Farben, statt beide Themen in einer Kategorie zu verlieren.
  // Danach: lange Run-ons (gesprochene Sprache, kaum Interpunktion) zusätzlich
  // an Konjunktion + Satzanfangs-Wort trennen (_splitRunOn).
  return [
    for (final s in sentences)
      for (final c in _splitClauses(s, cfg)) ..._splitRunOn(c, cfg)
  ];
}

/// Zerlegt EINEN Satz an starken Klausel-Grenzen (Komma + Konjunktion) — aber
/// nur, wenn JEDER Teil substanziell ist (≥ 4 Wörter). Sonst bleibt der Satz
/// ganz. Der Konnektor entfällt; jeder Teil bleibt ein wörtlicher Teilstring
/// (Voraussetzung für die Inline-Färbung). Konjunktion klein + mit Leerzeichen
/// danach → „undankbar"/Eigennamen werden nicht getroffen.
List<String> _splitClauses(String sentence, LanguageConfig cfg) {
  final parts = sentence
      .split(cfg.clauseSplitPattern)
      .map((p) => p.trim())
      .toList();
  if (parts.length < 2) return [sentence];
  if (parts.any((p) => _wordCount(p) < 4)) return [sentence];
  return parts;
}

/// Schwelle, ab der ein Segment als Run-on gilt und zusätzlich getrennt wird.
/// Gesprochene Sprache liefert Bandwurmsätze fast ohne Interpunktion — am Gerät
/// belegt (2026-07-05): 140–240-Zeichen-Segmente verwässern das e5-Embedding →
/// keine oder falsche Kategorie. Unterhalb der Schwelle bleibt alles beim
/// konservativen Komma-Split (normale Sätze werden nicht angefasst).
const kRunOnSegmentChars = 100;

// Konjunktion + eindeutiges Satzanfangs-Wort (Pronomen / Klausel-Adverb) —
// markiert einen NEUEN unabhängigen Teilsatz auch OHNE Komma („…gegangen und
// deshalb denke ich…"). Bewusst kein blankes „und" (würde Aufzählungen wie
// „Datenschutz und Eigenständigkeit" oder „meine Frau und ich" zerreißen).
// Das Muster kommt pro Sprache aus der LanguageConfig (runOnBoundaryPattern).

int _wordCount(String s) =>
    s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

/// Findet die Vorkommen der [phrases] in [text] als Bereiche — IN REIHENFOLGE:
/// jede Phrase wird ab dem Ende des vorherigen Treffers gesucht (Cursor).
/// Grund: gesprochene Sprache wiederholt sich; kommt derselbe Satz zweimal vor,
/// darf nicht beides auf das ERSTE Vorkommen matchen (das zweite fiele bei der
/// Inline-Färbung sonst stumm weg — Duplikat weder gefärbt noch antippbar).
/// Case-insensitiv; `phraseIndex` zeigt auf die Quelle in [phrases]. Wird eine
/// Phrase nach dem Cursor nicht gefunden (Reihenfolge unerwartet), wird einmal
/// ab Textanfang gesucht — besser eine doppelte Stelle als gar keine.
List<({int start, int end, int phraseIndex})> matchPhrasesInOrder(
    String text, List<String> phrases) {
  final lower = text.toLowerCase();
  final out = <({int start, int end, int phraseIndex})>[];
  var from = 0;
  for (var idx = 0; idx < phrases.length; idx++) {
    final p = phrases[idx].trim().toLowerCase();
    if (p.isEmpty) continue;
    var i = lower.indexOf(p, from);
    if (i < 0) i = lower.indexOf(p);
    if (i < 0) continue;
    out.add((start: i, end: i + p.length, phraseIndex: idx));
    if (i >= from) from = i + p.length;
  }
  return out;
}

/// Trennt EIN langes Segment (≥ [kRunOnSegmentChars]) an [_runOnBoundary]-
/// Grenzen — nur dort, wo beide Seiten substanziell sind (≥ 4 Wörter). Der
/// Konnektor entfällt (wie beim Komma-Split); jedes Stück bleibt ein wörtlicher
/// Teilstring (Voraussetzung für die Inline-Färbung). Kurze Segmente und lange
/// Ein-Aussage-Sätze (keine gültige Grenze) bleiben unangetastet.
List<String> _splitRunOn(String part, LanguageConfig cfg) {
  if (part.length < kRunOnSegmentChars) return [part];
  final out = <String>[];
  var start = 0;
  for (final m in cfg.runOnBoundaryPattern.allMatches(part)) {
    if (m.start <= start) continue;
    final left = part.substring(start, m.start).trim();
    final right = part.substring(m.end).trim();
    if (_wordCount(left) >= 4 && _wordCount(right) >= 4) {
      out.add(left);
      start = m.end;
    }
  }
  if (start == 0) return [part];
  out.add(part.substring(start).trim());
  return out;
}
