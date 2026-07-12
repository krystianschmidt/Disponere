// WP-2 / Entscheidung 2026-07-12: das Aufgaben-Gate. ALLE Sprachen (inkl. Deutsch)
// nutzen jetzt den LLM-Schritt (extractTasks) — die deutsche Regex fand am Gerät zu
// wenige To-dos. Prüft das Routing mit Fakes; der Fake zeichnet die Sprache des
// extractTasks-Aufrufs auf (lastTaskLanguage).

import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/test_data.dart';

JournalPipeline _pipeline(
        FakeTranscriptionService t, FakeCleanupService c, InMemoryJournalRepository r) =>
    JournalPipeline(
      transcription: t,
      cleanup: c,
      classifier: KeywordClassifier(),
      repository: r,
    );

void main() {
  group('Aufgaben-Gate (LLM für alle Sprachen)', () {
    test('non-de: Aufgaben laufen über den LLM-Schritt (extractTasks)', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final cleanup = FakeCleanupService(taskIndices: [0]); // 1. Segment = Aufgabe
      final pipeline = _pipeline(
        FakeTranscriptionService.single(
            'Devo pagare la bolletta. Oggi è stata una giornata normale.'),
        cleanup,
        repo,
      );

      await pipeline
          .run(
            audioPath: 'x.wav',
            userId: 'local',
            categories: testCategories,
            language: 'it',
          )
          .toList();

      expect(cleanup.lastTaskLanguage, 'it'); // LLM-Pfad genommen
      expect(repo.tasks.single.text, contains('bolletta')); // wörtlich das Segment
    });

    test('de: Aufgaben laufen JETZT EBENFALLS über den LLM-Schritt', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final cleanup = FakeCleanupService(taskIndices: [0]);
      final pipeline = _pipeline(
        FakeTranscriptionService.single(
            'Ich muss noch die Stromrechnung bezahlen. Das war ein ruhiger Tag.'),
        cleanup,
        repo,
      );

      await pipeline
          .run(
            audioPath: 'x.wav',
            userId: 'local',
            categories: testCategories,
            language: 'de',
          )
          .toList();

      expect(cleanup.lastTaskLanguage, 'de'); // LLM-Pfad AUCH für Deutsch
      expect(repo.tasks.single.text, contains('Stromrechnung'));
    });

    test('de ohne LLM-Treffer: keine Aufgabe (die Regex ist nicht mehr aktiv)',
        () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      // Ohne taskIndices liefert der LLM-Fake keine Aufgabe. Früher hätte die Regex
      // aus „ich muss …" eine Aufgabe gemacht — jetzt entscheidet nur der LLM.
      final cleanup = FakeCleanupService();
      final pipeline = _pipeline(
        FakeTranscriptionService.single('Ich muss noch die Stromrechnung bezahlen.'),
        cleanup,
        repo,
      );

      await pipeline
          .run(
            audioPath: 'x.wav',
            userId: 'local',
            categories: testCategories,
            language: 'de',
          )
          .toList();

      expect(cleanup.lastTaskLanguage, 'de'); // LLM wurde aufgerufen …
      expect(repo.tasks, isEmpty); // … lieferte aber keine Aufgabe (kein Regex mehr)
    });
  });
}
