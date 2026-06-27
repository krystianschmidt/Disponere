// Lässt den ECHTEN EmbeddingClassifier (e5 ONNX) auf dem Gerät gegen das
// Gold-Set laufen und gibt die Trefferquote + pro-Satz-Confidence aus.
//
// Ausführen:
//   flutter test integration_test/classifier_real_test.dart -d <device-id>
//
// So bewerten wir Modell-/Beschreibungs-Änderungen deterministisch und ohne
// logcat-Gefummel. Bei Modell-Swap (e5-base → large, andere Beschreibungen)
// einfach erneut laufen und die Quote vergleichen.

import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/support/classifier_harness.dart';
import '../test/support/test_data.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('e5 Classifier — Gold-Set auf dem Gerät', () async {
    final classifier = EmbeddingClassifier();
    await classifier.ensureDownloaded();

    final report = await runClassifierGoldenSet(
      classifier,
      categories: testCategories,
    );

    // ignore: avoid_print
    print('\n${report.pretty()}');

    // Margen-Sweep: die Marge ist `score - neutralScore` (Vorsprung der besten
    // Kategorie vor der neutralen Referenz). Für jede Kandidaten-Marge die
    // Treffer (echte Aussagen korrekt eingeordnet) und Neutral-Ablehnung. So
    // finden wir in EINEM Lauf die beste Schwelle (kNeutralMargin).
    const margins = [0.0, 0.003, 0.004, 0.005, 0.006, 0.009, 0.012, 0.015, 0.018, 0.022, 0.028];
    // ignore: avoid_print
    print('\n── MARGEN-SWEEP ──  Marge | echte-Treffer | neutral-abgelehnt');
    for (final m in margins) {
      final hits = report.outcomes
          .where((o) => o.margin >= m && o.predicted == o.expected)
          .length;
      final acc = hits / report.outcomes.length;
      final rej = report.neutrals.where((n) => n.margin < m).length;
      final rejRate = rej / report.neutrals.length;
      // ignore: avoid_print
      print('  ${m.toStringAsFixed(3)}  |  '
          '${(acc * 100).toStringAsFixed(0)}% ($hits/${report.outcomes.length})  |  '
          '${(rejRate * 100).toStringAsFixed(0)}% ($rej/${report.neutrals.length})');
    }

    expect(report.total, goldenCases.length);

    // Harte Qualitäts-Gates (mit kNeutralMargin = 0.004 kalibriert, mehr Recall):
    // echte Aussagen ≥ 75 % korrekt eingeordnet, neutrale Sätze ≥ 90 % abgelehnt.
    // Diese Schwellen schützen die Qualität bei künftigen Modell-/Beschreibungs-
    // Änderungen — vor jedem App-Test hier grün sehen.
    expect(report.accuracy, greaterThanOrEqualTo(0.75),
        reason: 'Echte-Aussagen-Genauigkeit zu niedrig:\n${report.pretty()}');
    expect(report.neutralRejectRate, greaterThanOrEqualTo(0.9),
        reason: 'Zu viele neutrale Sätze eingeordnet:\n${report.pretty()}');
  }, timeout: const Timeout(Duration(minutes: 6)));
}
