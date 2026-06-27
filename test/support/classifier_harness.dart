// Wiederverwendbares Gold-Set-Harness für JEDEN Classifier hinter dem
// Domain-Interface. Misst ZWEI Dinge:
//   1. Echte Aussagen → richtig eingeordnet (assign:true + korrekte Kategorie).
//   2. Neutrale Sätze  → korrekt abgelehnt (assign:false, KEINE Kategorie).
//
// Im Host-Test läuft es gegen den KeywordClassifier (schnell, deterministisch).
// Auf dem Gerät dieselbe Funktion gegen den echten EmbeddingClassifier
// (integration_test), ohne dass der Test-Code sich ändert.

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/services/classifier.dart';

import 'test_data.dart';

/// Ein einzelnes Ergebnis aus dem Gold-Set-Lauf (echte Aussage).
class GoldenOutcome {
  GoldenOutcome({
    required this.text,
    required this.expected,
    required this.predicted,
    required this.confidence,
    required this.score,
    required this.neutralScore,
    required this.assigned,
  });

  final String text;
  final String expected; // erwarteter Kategorie-Name
  final String predicted; // vorhergesagter Kategorie-Name
  final double confidence; // Gap Top-1↔Top-2
  final double score; // absolute Top-1-Ähnlichkeit
  final double neutralScore; // Ähnlichkeit zur neutralen Referenz
  final bool assigned; // ob der Classifier es einordnet (assign)

  // Vorsprung der Kategorie gegenüber „neutral".
  double get margin => score - neutralScore;

  // Treffer = eingeordnet UND korrekte Kategorie.
  bool get hit => assigned && predicted == expected;
}

/// Ein Ergebnis aus dem Neutral-Set (sollte NICHT eingeordnet werden).
class NeutralOutcome {
  NeutralOutcome({
    required this.text,
    required this.assigned,
    required this.predicted,
    required this.confidence,
    required this.score,
    required this.neutralScore,
  });

  final String text;
  final bool assigned; // true = fälschlich eingeordnet (Fehler)
  final String predicted;
  final double confidence;
  final double score;
  final double neutralScore;

  double get margin => score - neutralScore;

  // Korrekt = NICHT eingeordnet (abgelehnt).
  bool get ok => !assigned;
}

/// Aggregiertes Ergebnis: echte Aussagen + neutrale Ablehnung.
class GoldenReport {
  GoldenReport(this.outcomes, this.neutrals);

  final List<GoldenOutcome> outcomes;
  final List<NeutralOutcome> neutrals;

  int get total => outcomes.length;
  int get hits => outcomes.where((o) => o.hit).length;
  double get accuracy => total == 0 ? 0 : hits / total;

  int get neutralTotal => neutrals.length;
  int get neutralRejected => neutrals.where((n) => n.ok).length;
  double get neutralRejectRate =>
      neutralTotal == 0 ? 1 : neutralRejected / neutralTotal;

  String pretty() {
    final b = StringBuffer()
      ..writeln('── Echte Aussagen ──  $hits/$total korrekt eingeordnet '
          '(${(accuracy * 100).toStringAsFixed(1)} %)');
    for (final o in outcomes) {
      final tag = !o.assigned
          ? 'NICHT-EING.'
          : (o.hit ? 'HIT ' : 'FALSCH    ');
      b.writeln('$tag → ${o.assigned ? o.predicted : "—"}  '
          '[soll: ${o.expected}]  gap ${o.confidence.toStringAsFixed(3)}  '
          'score ${o.score.toStringAsFixed(3)}  :: "${o.text}"');
    }
    b.writeln('── Neutrale Sätze ──  $neutralRejected/$neutralTotal korrekt '
        'abgelehnt (${(neutralRejectRate * 100).toStringAsFixed(1)} %)');
    for (final n in neutrals) {
      b.writeln('${n.ok ? "OK  abgelehnt" : "FEHLER eingeordnet"} → '
          '${n.assigned ? n.predicted : "—"}  '
          'gap ${n.confidence.toStringAsFixed(3)}  '
          'score ${n.score.toStringAsFixed(3)}  :: "${n.text}"');
    }
    return b.toString();
  }
}

/// Lässt [classifier] über die echten Aussagen [cases] UND die neutralen
/// [neutralCases] laufen und liefert einen kombinierten Bericht.
Future<GoldenReport> runClassifierGoldenSet(
  Classifier classifier, {
  List<Category>? categories,
  List<GoldenCase> cases = goldenCases,
  List<String> neutralCases = goldenNeutralCases,
}) async {
  final cats = categories ?? testCategories;
  await classifier.warmUp(cats);

  String nameOf(String id) =>
      cats.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? id;

  final outcomes = <GoldenOutcome>[];
  for (final c in cases) {
    final res = await classifier.classify(c.text, cats);
    if (res is Ok<ClassificationResult>) {
      final r = res.value;
      outcomes.add(GoldenOutcome(
        text: c.text,
        expected: c.expectCategory,
        predicted: nameOf(r.categoryId),
        confidence: r.confidence,
        score: r.score,
        neutralScore: r.neutralScore,
        assigned: r.assign,
      ));
    } else {
      outcomes.add(GoldenOutcome(
        text: c.text,
        expected: c.expectCategory,
        predicted: '<error>',
        confidence: double.nan,
        score: double.nan,
        neutralScore: double.nan,
        assigned: false,
      ));
    }
  }

  final neutrals = <NeutralOutcome>[];
  for (final text in neutralCases) {
    final res = await classifier.classify(text, cats);
    if (res is Ok<ClassificationResult>) {
      final r = res.value;
      neutrals.add(NeutralOutcome(
        text: text,
        assigned: r.assign,
        predicted: nameOf(r.categoryId),
        confidence: r.confidence,
        score: r.score,
        neutralScore: r.neutralScore,
      ));
    } else {
      neutrals.add(NeutralOutcome(
        text: text, assigned: false, predicted: '<error>',
        confidence: double.nan, score: double.nan, neutralScore: double.nan));
    }
  }

  return GoldenReport(outcomes, neutrals);
}
