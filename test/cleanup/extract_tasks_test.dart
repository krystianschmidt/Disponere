// Hybrid-Aufgaben-Schritt (2026-07-12): deterministischer Vorfilter
// (taskCandidateIndices) + binaere Modell-Antwort (isTaskAnswer). Der frühere
// Listen-Index-Parser wurde mit dem Hybrid entfernt.

import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('taskCandidateIndices (Hybrid-Vorfilter)', () {
    final de = languageConfigFor('de');
    test('Intent-Marker -> Kandidat; kein Marker / Vergangenheit -> nicht', () {
      final segs = [
        'Heute war ein ruhiger Tag.', // 0: kein Marker
        'Morgen muss ich unbedingt zum Arzt.', // 1: muss
        'Außerdem möchte ich einkaufen und die Stromrechnung bezahlen.', // 2: möchte
        'Ich habe die Blumen gegossen.', // 3: Vergangenheit, kein Präsens-Marker
        'Ich musste gestern lange arbeiten.', // 4: "musste" ist kein Marker
      ];
      expect(GemmaCleanupService.taskCandidateIndices(segs, de), [1, 2]);
    });

    test('Redewendung "muss sagen" wird ausgeschlossen', () {
      final segs = ['Ich muss echt sagen, das war ein schöner Tag.'];
      expect(GemmaCleanupService.taskCandidateIndices(segs, de), isEmpty);
    });

    test('Spanisch: "tengo que" ist Kandidat, "tuve que" (Vergangenheit) nicht', () {
      final es = languageConfigFor('es');
      final segs = [
        'Mañana tengo que llamar al médico.',
        'Ayer tuve que trabajar mucho.',
      ];
      expect(GemmaCleanupService.taskCandidateIndices(segs, es), [0]);
    });
  });

  group('isTaskAnswer (binäre Modell-Antwort)', () {
    test('1 -> Aufgabe, 0 -> keine', () {
      expect(GemmaCleanupService.isTaskAnswer('1'), isTrue);
      expect(GemmaCleanupService.isTaskAnswer('0'), isFalse);
    });
    test('erste Ziffer zählt, Zusatztext egal', () {
      expect(GemmaCleanupService.isTaskAnswer('1 (Aufgabe)'), isTrue);
      expect(GemmaCleanupService.isTaskAnswer('0. keine Aufgabe'), isFalse);
    });
    test('keine Ziffer -> keine Aufgabe (konservativ)', () {
      expect(GemmaCleanupService.isTaskAnswer('weiß nicht'), isFalse);
    });
  });
}
