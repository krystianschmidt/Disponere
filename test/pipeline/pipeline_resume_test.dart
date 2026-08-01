// Crash-Recovery-Pfade der Pipeline (ohne Mikro/Modelle/native DB):
//  - resume(): die Stufen 2–4 laufen aus dem gespeicherten Rohtranskript neu.
//  - run(recordingId/createdAt): eine bestehende (transcribing) Aufnahme wird
//    erneut transkribiert, ohne eine neue Zeile/Id anzulegen.

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/test_data.dart';

JournalPipeline _pipeline(
  InMemoryJournalRepository repo, {
  FakeTranscriptionService? transcription,
}) => JournalPipeline(
  transcription:
      transcription ??
      FakeTranscriptionService(failWith: 'STT darf hier nicht laufen'),
  cleanup: FakeCleanupService(),
  classifier: KeywordClassifier(),
  repository: repo,
);

void main() {
  test(
    'resume: Stufen 2–4 laufen aus dem Rohtranskript neu → Eintrag wird done, '
    'Id + createdAt bleiben erhalten',
    () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final created = DateTime(2026, 7, 20, 9, 30);
      await repo.saveRecording(
        Recording(
          id: 'rec-1',
          userId: 'local',
          createdAt: created,
          updatedAt: created,
          rawTranscript: 'Heute war im Büro viel Stress.',
          status: ProcessingStatus.cleaning, // abgebrochen vor „done"
          language: 'de',
        ),
      );

      final events = await _pipeline(repo)
          .resume(
            recording: (await repo.getRecording('rec-1')).value,
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      expect(events.last, isA<PipelineDone>());
      final saved = repo.recordings.single;
      expect(saved.id, 'rec-1');
      expect(saved.createdAt, created); // ursprüngliche Aufnahmezeit bleibt
      expect(saved.status, ProcessingStatus.ready);
      expect(saved.cleanedText, isNotNull);
      expect(repo.statementsFor('rec-1'), isNotEmpty);
    },
  );

  test(
    'resume verwirft alte Teil-Statements (kein Duplikat aus dem Abbruch)',
    () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final created = DateTime(2026, 7, 20, 9, 30);
      await repo.saveRecording(
        Recording(
          id: 'rec-1',
          userId: 'local',
          createdAt: created,
          updatedAt: created,
          rawTranscript: 'Heute war im Büro viel Stress.',
          status: ProcessingStatus.classifying,
          language: 'de',
        ),
      );
      // Ein Teil-Statement aus dem abgebrochenen Lauf.
      await repo.saveStatement(
        Statement(
          id: 'stale',
          recordingId: 'rec-1',
          userId: 'local',
          text: 'Heute war im Büro viel Stress.',
          categoryId: categoryIdByName('Arbeit'),
          confidence: 1.0,
          userConfirmed: false,
          orderIndex: 0,
          createdAt: created,
          updatedAt: created,
        ),
      );

      await _pipeline(repo)
          .resume(
            recording: (await repo.getRecording('rec-1')).value,
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      // Das alte Statement ist ersetzt (nicht mehr da), die neuen sind sauber.
      expect(repo.statements.where((s) => s.id == 'stale'), isEmpty);
      expect(repo.statementsFor('rec-1'), isNotEmpty);
    },
  );

  test(
    'resume: Paket-Fehler bewahrt alten konsistenten Statement-Stand',
    () async {
      final repo = InMemoryJournalRepository(
        failMethods: {'completeProcessingAfterStatements'},
      );
      addTearDown(repo.dispose);
      final created = DateTime(2026, 7, 20, 9, 30);
      await repo.saveRecording(
        Recording(
          id: 'rec-fail',
          userId: 'local',
          createdAt: created,
          updatedAt: created,
          rawTranscript: 'Heute war im Büro viel Stress.',
          status: ProcessingStatus.classifying,
          language: 'de',
        ),
      );
      await repo.saveStatement(
        Statement(
          id: 'stale-but-consistent',
          recordingId: 'rec-fail',
          userId: 'local',
          text: 'Alter konsistenter Stand.',
          categoryId: categoryIdByName('Arbeit'),
          confidence: 1,
          userConfirmed: false,
          orderIndex: 0,
          createdAt: created,
          updatedAt: created,
        ),
      );

      final events = await _pipeline(repo)
          .resume(
            recording: (await repo.getRecording('rec-fail')).value,
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      expect(events.whereType<PipelineDone>(), isEmpty);
      expect(events.whereType<PipelineStatementReady>(), isEmpty);
      expect(events.whereType<PipelineError>().single.fatal, isTrue);
      expect(repo.statementsFor('rec-fail').map((s) => s.id), [
        'stale-but-consistent',
      ]);
      expect(
        (await repo.getRecording('rec-fail')).value.rawTranscript,
        'Heute war im Büro viel Stress.',
      );
    },
  );

  test('run(recordingId/createdAt): STT-Resume nutzt die vorhandene Id, legt '
      'keine neue Zeile an und behält createdAt', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    final created = DateTime(2026, 7, 20, 8);
    // Anker aus dem abgebrochenen STT-Lauf (Rohtranskript noch leer).
    await repo.saveRecording(
      Recording(
        id: 'rec-2',
        userId: 'local',
        createdAt: created,
        updatedAt: created,
        audioPath: '/pending/rec-2.wav',
        rawTranscript: '',
        status: ProcessingStatus.transcribing,
        language: 'de',
      ),
    );

    final events =
        await _pipeline(
              repo,
              transcription: FakeTranscriptionService.single(
                'Heute war im Büro viel Stress.',
              ),
            )
            .run(
              audioPath: '/pending/rec-2.wav',
              userId: 'local',
              categories: testCategories,
              recordingId: 'rec-2',
              createdAt: created,
            )
            .toList();

    expect((events.last as PipelineDone).recordingId, 'rec-2');
    expect(repo.recordings, hasLength(1)); // keine zweite Zeile
    final saved = repo.recordings.single;
    expect(saved.id, 'rec-2');
    expect(saved.createdAt, created);
    expect(saved.status, ProcessingStatus.ready);
    expect(saved.rawTranscript, 'Heute war im Büro viel Stress.');
  });
}
