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

  Future<bool> isAvailable();
}
