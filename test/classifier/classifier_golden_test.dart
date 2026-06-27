// Gold-Set-Test für den Classifier. Läuft hier gegen den deterministischen
// KeywordClassifier; dieselbe Harness-Funktion dient als Vorlage für den
// Modell-Swap (echter EmbeddingClassifier on-device, integration_test).
//
// Beim Tausch eines Embedding-Modells: diese Trefferquote vorher notieren,
// nach dem Tausch erneut laufen lassen, vergleichen. So lässt sich ein Modell
// „über Tests" bewerten, ohne jedes Mal einzusprechen.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';

import '../support/classifier_harness.dart';
import '../support/fakes.dart';

void main() {
  group('Classifier Gold-Set', () {
    test('KeywordClassifier erreicht die Mindest-Trefferquote', () async {
      final report = await runClassifierGoldenSet(KeywordClassifier());

      // Lauf-Protokoll (sichtbar mit `flutter test -r expanded`).
      debugPrint(report.pretty());

      // Schwelle bewusst < 100 %: ein Grenzfall (Arbeit+Reifen) darf danebenliegen.
      expect(report.accuracy, greaterThanOrEqualTo(0.8),
          reason: 'Trefferquote zu niedrig:\n${report.pretty()}');

      // Neutrale Sätze müssen abgelehnt werden (keine Kategorie).
      expect(report.neutralRejectRate, greaterThanOrEqualTo(0.9),
          reason: 'Zu viele neutrale Sätze eingeordnet:\n${report.pretty()}');
    });

    test('jede vorhergesagte Kategorie ist eine bekannte Kategorie', () async {
      final report = await runClassifierGoldenSet(KeywordClassifier());
      for (final o in report.outcomes) {
        expect(o.predicted, isNot('<error>'));
      }
    });
  });
}
