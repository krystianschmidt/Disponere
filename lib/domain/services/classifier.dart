import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';

class ClassificationResult {
  const ClassificationResult({
    required this.categoryId,
    required this.confidence,
    required this.score,
    this.neutralScore = 0,
    this.assign = true,
  });

  final String categoryId;
  final double confidence; // Gap Top-1 zu Top-2; < Schwelle → Nutzer fragen
  final double score; // absolute Top-1-Ähnlichkeit (0..1) — wie stark der Treffer
  // Ähnlichkeit zur neutralen Referenz. `score - neutralScore` = Vorsprung der
  // Kategorie gegenüber „neutral"; klein/negativ → der Satz ist eher Floskel.
  final double neutralScore;
  // Ob der Treffer stark genug ist, um die Aussage WIRKLICH einzusortieren.
  // Jeder Classifier entscheidet das auf seiner eigenen Skala; bei false bleibt
  // der Satz ohne Kategorie (nicht jeder Satz muss eingeordnet werden).
  final bool assign;
}

abstract interface class Classifier {
  /// [language] = Sprache der Aufnahme. Sie wählt die Neutral-Referenz (Floskel-
  /// Centroid) UND — für unveränderte Default-Kategorien — den nativen Prototyp
  /// derselben Sprache, damit e5 gleichsprachig klassifiziert (WP-1). Umbenannte/
  /// eigene Kategorien nutzen ihren eigenen (cross-lingualen) Prototyp.
  Future<Result<ClassificationResult>> classify(
    String statement,
    List<Category> categories, {
    String language = 'de',
  });
  Future<void> warmUp(List<Category> categories, {String language = 'de'});
}
