import 'package:disponere/core/result.dart';

/// Ergebnis der Cleanup-Stufe für EINE Aufnahme.
///
/// Wichtig: Das Cleanup splittet die Aufnahme NICHT in mehrere Notizen. Es
/// liefert einen zusammenhängenden, bereinigten Fließtext ([cleaned]) und die
/// thematischen Phrasen ([segments]), die der Classifier (Embeddings)
/// anschließend einzelnen Kategorien zuordnet — für die Inline-Färbung und die
/// Kategorie-Tags des Eintrags. Die Zusammenfassung entsteht separat über
/// [CleanupService.summarize] (LLM verdichtet die eingeordneten Kernaussagen,
/// mit Deutsch-Guard + wörtlichem Fallback) — nicht hier.
class CleanupResult {
  const CleanupResult({
    required this.cleaned,
    required this.segments,
  });

  /// Bereinigter Fließtext, zusammenhängend, Füllwörter/Versprecher entfernt.
  final String cleaned;

  /// Thematische Phrasen — Teilstrings von [cleaned] —, die klassifiziert werden.
  final List<String> segments;
}

abstract interface class CleanupService {
  /// Bereinigt das Rohtranskript zu zusammenhängendem Text und liefert die zu
  /// klassifizierenden Phrasen. Klassifiziert NICHT selbst. [language] wählt
  /// die Sprach-Config (Prompt, Füllwörter, Guards) — Default Deutsch.
  Future<Result<CleanupResult>> clean(String rawText, {String language = 'de'});

  /// Verdichtet die (bereits eingeordneten) Kernaussagen zu je einem knappen
  /// Stichpunkt in der Sprache [language] — „auf den Punkt gebracht".
  /// Reihenfolge und Anzahl bleiben erhalten (Bullet i entspricht Satz i),
  /// damit die Pipeline die Kategorie/Farbe pro Bullet behalten kann. Schlägt
  /// es fehl oder liefert es unbrauchbar (falsche Anzahl, übersetzt), fällt die
  /// Pipeline auf die wörtlichen Sätze zurück — die Zusammenfassung bleibt
  /// also faithful.
  Future<Result<List<String>>> summarize(List<String> keySentences,
      {String language = 'de'});

  /// Wählt aus [cleanedSegments] (Segmente in [language]) die aus, die eine
  /// konkrete, noch offene Aufgabe sind — sprach-agnostisch per LLM (WP-2, statt
  /// der de-only-Regex). Das Modell liefert die INDIZES; der zurückgegebene
  /// Aufgabentext bleibt dadurch WÖRTLICH das jeweilige Segment (nichts erfunden,
  /// keine Übersetzung). Konservativ: im Zweifel leer. Fail-soft — bei Modell-/
  /// Parse-Fehler `Err` (die Pipeline speichert dann keine Auto-Aufgaben). Für
  /// Deutsch nutzt die Pipeline weiter die kalibrierte Regex (Validierungs-Gate).
  Future<Result<List<String>>> extractTasks(List<String> cleanedSegments,
      {String language = 'de'});

  /// Erzeugt einen sehr kurzen Titel (3–6 Wörter) für den Eintrag aus [text]
  /// (verdichtete Kernaussagen oder Anfang des bereinigten Texts), in der
  /// Sprache [language]. Fail-soft: `Err` bei Modellfehler ODER unbrauchbarer
  /// Ausgabe (Guard: zu lang, übersetzt, Prompt-Echo). Die Pipeline lässt den
  /// Titel dann null — die UI blendet die Titel-Zeile aus, es gibt bewusst
  /// keinen Fallback-Text.
  Future<Result<String>> title(String text, {String language = 'de'});

  Future<bool> isAvailable();
}
