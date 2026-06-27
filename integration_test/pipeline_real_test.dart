// Fährt die ECHTE Pipeline (echtes Qwen-Cleanup + echtes e5-Classify) auf dem
// Gerät über die realistischen Mehr-Themen-Szenarien — nur die Audio-Stufe ist
// gefälscht (Roh-Transkript wird direkt eingespeist). Macht Cleanup-/Summary-
// und Klassifikations-Qualität end-to-end messbar, ohne Mikro.
//
// Ausführen:
//   flutter test integration_test/pipeline_real_test.dart -d <device-id>

import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../test/support/fakes.dart';
import '../test/support/in_memory_repository.dart';
import '../test/support/test_data.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sherpa.initBindings();
    await FlutterGemma.initialize(inferenceEngines: [MediaPipeEngine()]);
  });

  test('Echte Pipeline (Qwen + e5) über die Szenarien', () async {
    final cleanup = GemmaCleanupService();
    final classifier = EmbeddingClassifier();
    await cleanup.downloadIfNeeded();
    await classifier.ensureDownloaded();

    for (final scenario in spokenScenarios) {
      final repo = InMemoryJournalRepository();
      final pipeline = JournalPipeline(
        transcription: FakeTranscriptionService(
          byPath: {scenario.audioPath: scenario.rawTranscript},
        ),
        cleanup: cleanup,
        classifier: classifier,
        repository: repo,
      );

      final events = await pipeline
          .run(
            audioPath: scenario.audioPath,
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      expect(events.last, isA<PipelineDone>());
      final rec = repo.recordings.single;
      final entry =
          (await repo.watchJournalEntries(userId: 'local').first).single;
      final cats = entry.categoryIds
          .map((id) => testCategories.firstWhere((c) => c.id == id).name)
          .toList();

      // ignore: avoid_print
      print('\n══ ${scenario.label} ══\n'
          'RAW:      ${scenario.rawTranscript}\n'
          'CLEANED:  ${rec.cleanedText}\n'
          'SUMMARY:  ${rec.summary.map((b) => b.text).toList()}\n'
          'TAGS:     $cats\n'
          'SOLL:     ${scenario.expectCategories.toList()}');

      expect(rec.status, ProcessingStatus.done);
      expect(rec.cleanedText, isNotNull);
    }
  },
      timeout: const Timeout(Duration(minutes: 8)),
      // flutter_gemma/MediaPipe (Qwen-Cleanup) initialisiert im integration_test-
      // Harness nicht (kein Platform-Channel-Plugin) → die Cleanup-Stufe hängt.
      // Cleanup-Qualität wird stattdessen am echten App-Lauf (logcat) beurteilt;
      // der reine Classifier (onnxruntime, ohne Channel) läuft in
      // classifier_real_test.dart sauber. Test als Doku/Schablone behalten.
      skip: 'flutter_gemma läuft nicht im integration_test-Harness');
}
