// Ende-zu-Ende-Tests der ganzen Pipeline mit Fakes — ohne Mikro, Modelle oder
// native DB. Deckt Happy-Path UND die harten Architektur-Regeln ab:
//   - Rohtranskript wird ZUERST gespeichert und überlebt jeden Folgefehler.
//   - Fail-per-Stufe: Cleanup-/Classify-Fehler verlieren keine Daten.
//   - Eine Aufnahme = ein Eintrag-Paket (cleaned_text + summary am Recording).

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/test_data.dart';

/// Cleanup, das alle Stufen normal bedient, nur den Titel-Schritt scheitern
/// lässt — für den Fail-per-Stufe-Test des Titels.
class _TitleFailingCleanup extends FakeCleanupService {
  @override
  Future<Result<String>> title(String text, {String language = 'de'}) async =>
      Err(StateError('Titel unbrauchbar'));
}

/// Pipeline laufen lassen und alle Events einsammeln.
Future<List<PipelineEvent>> _run(
  JournalPipeline pipeline, {
  required String audioPath,
}) => pipeline
    .run(audioPath: audioPath, userId: 'local', categories: testCategories)
    .toList();

JournalPipeline _pipeline({
  required FakeTranscriptionService transcription,
  required FakeCleanupService cleanup,
  required KeywordClassifier classifier,
  required InMemoryJournalRepository repo,
}) => JournalPipeline(
  transcription: transcription,
  cleanup: cleanup,
  classifier: classifier,
  repository: repo,
);

void main() {
  group('JournalPipeline – Happy Path', () {
    for (final scenario in spokenScenarios) {
      test('„${scenario.label}" → sortierter Eintrag', () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService(
            byPath: {scenario.audioPath: scenario.rawTranscript},
          ),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final events = await _run(pipeline, audioPath: scenario.audioPath);

        // Endet mit Done.
        expect(events.last, isA<PipelineDone>());
        // Alle Stufen durchlaufen.
        final stages = events
            .whereType<PipelineStage>()
            .map((e) => e.stage)
            .toList();
        expect(
          stages,
          containsAllInOrder([
            ProcessingStatus.transcribing,
            ProcessingStatus.cleaning,
            ProcessingStatus.classifying,
            ProcessingStatus.summarizing,
          ]),
        );

        // Genau EIN Recording-Paket, fertig verarbeitet.
        expect(repo.recordings, hasLength(1));
        final rec = repo.recordings.single;
        expect(rec.status, ProcessingStatus.ready);
        expect(rec.rawTranscript, scenario.rawTranscript);
        expect(rec.cleanedText, isNotNull);
        expect(rec.cleanedText, isNot(contains('ähm')));
        expect(rec.summary, isNotEmpty);

        // Erwartete Kategorien berühren den Eintrag.
        final entry =
            (await repo.watchJournalEntries(userId: 'local').first).single;
        final expectedIds = scenario.expectCategories
            .map(categoryIdByName)
            .toSet();
        expect(entry.categoryIds.toSet(), expectedIds);
      });
    }
  });

  group('JournalPipeline – Fail-per-Stufe (kein Datenverlust)', () {
    test(
      'Transkription scheitert → retrybarer Anker bleibt, kein Done',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService(failWith: 'STT kaputt'),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final events = await _run(pipeline, audioPath: 'x.wav');

        expect(events.whereType<PipelineDone>(), isEmpty);
        final err = events.whereType<PipelineError>().single;
        expect(err.stage, ProcessingStatus.transcribing);
        expect(repo.recordings, hasLength(1));
        expect(repo.recordings.single.status, ProcessingStatus.transcribing);
        expect(repo.recordings.single.audioPath, 'x.wav');
      },
    );

    test('saveRecording scheitert → Fehler, kein Done', () async {
      final repo = InMemoryJournalRepository(failMethods: {'saveRecording'});
      addTearDown(repo.dispose);
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single('Hallo Welt.'),
        cleanup: FakeCleanupService(),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      final events = await _run(pipeline, audioPath: 'x.wav');

      expect(events.whereType<PipelineDone>(), isEmpty);
      expect(
        events.whereType<PipelineError>().first.stage,
        ProcessingStatus.transcribing,
      );
    });

    test(
      'Cleanup scheitert → Rohtranskript bleibt, Pipeline läuft weiter',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Heute war im Büro viel Stress. Ich war beim Arzt.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService.failing('Qwen OOM'),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final events = await _run(pipeline, audioPath: 'x.wav');

        // Fehler gemeldet …
        final err = events.whereType<PipelineError>().single;
        expect(err.stage, ProcessingStatus.cleaning);
        // … aber Done erreicht und Rohtranskript erhalten.
        expect(events.last, isA<PipelineDone>());
        final rec = repo.recordings.single;
        expect(rec.rawTranscript, raw);
        expect(rec.cleanedText, raw); // Fallback: Rohtext als cleanedText
        expect(rec.status, ProcessingStatus.ready);
        // Trotz Cleanup-Fehler wurde per Satz-Split klassifiziert.
        expect(repo.statementsFor(rec.id), isNotEmpty);
      },
    );

    test(
      'Klassifikation scheitert → Eintrag bleibt, ohne Kategorie-Marks',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Heute war ein guter Tag.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(failWith: 'ONNX kaputt'),
          repo: repo,
        );

        final events = await _run(pipeline, audioPath: 'x.wav');

        expect(
          events.whereType<PipelineError>().map((e) => e.stage),
          everyElement(ProcessingStatus.classifying),
        );
        expect(events.last, isA<PipelineDone>());
        final rec = repo.recordings.single;
        expect(rec.rawTranscript, raw);
        expect(rec.cleanedText, isNotNull);
        expect(rec.status, ProcessingStatus.ready);
        // Keine Statements, weil jede Klassifikation fehlschlug.
        expect(repo.statementsFor(rec.id), isEmpty);
      },
    );

    test('finaler Paket-Commit scheitert → fatal, kein Statement-Event/Done, '
        'Rohtranskript-Anker bleibt', () async {
      final repo = InMemoryJournalRepository(
        failMethods: {'completeProcessingAfterStatements'},
      );
      addTearDown(repo.dispose);
      const raw = 'Heute war im Büro viel Stress.';
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single(raw),
        cleanup: FakeCleanupService(),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      final events = await _run(pipeline, audioPath: 'x.wav');

      expect(events.whereType<PipelineStatementReady>(), isEmpty);
      expect(events.whereType<PipelineDone>(), isEmpty);
      final error = events.whereType<PipelineError>().single;
      expect(error.stage, ProcessingStatus.summarizing);
      expect(error.fatal, isTrue);
      expect(repo.callCount('completeProcessing'), 1);
      expect(repo.callCount('saveStatement'), 0);
      final anchor = repo.recordings.single;
      expect(anchor.rawTranscript, raw);
      expect(anchor.status, ProcessingStatus.cleaning);
      expect(repo.statementsFor(anchor.id), isEmpty);
    });

    test(
      'Aufgaben-Write bleibt fail-soft und folgt dem durablen Paket-Commit',
      () async {
        final repo = InMemoryJournalRepository(failMethods: {'saveTask'});
        addTearDown(repo.dispose);
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(
            'Ich muss noch die Stromrechnung bezahlen.',
          ),
          cleanup: FakeCleanupService(taskIndices: [0]),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final events = await _run(pipeline, audioPath: 'x.wav');

        expect(repo.callCount('completeProcessing'), 1);
        expect(events.whereType<PipelineStatementReady>(), isNotEmpty);
        expect(events.last, isA<PipelineDone>());
        expect(repo.recordings.single.status, ProcessingStatus.ready);
        expect(repo.tasks, isEmpty);
      },
    );
  });

  group('JournalPipeline – Verhalten', () {
    test('low-confidence-Marks landen unter der Schwelle', () async {
      // Mehrdeutiger Satz: trifft Beruf UND Alltag → kleiner Gap.
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      const raw = 'Auf dem Weg zur Arbeit ist mir der Reifen geplatzt.';
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single(raw),
        cleanup: FakeCleanupService(),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      await _run(pipeline, audioPath: 'x.wav');

      final stmt = repo.statements.single;
      expect(stmt.confidence, lessThan(JournalPipeline.lowConfidenceThreshold));
    });

    test(
      'neutraler Satz ohne klare Kategorie bleibt unkategorisiert',
      () async {
        // Nicht jeder Satz muss eingeordnet werden: „Das ist ein Test" hat kein
        // Kategorie-Signal (KeywordClassifier → assign:false) und darf KEINE
        // Kategorie/Mark bekommen; nur der inhaltliche Satz wird eingeordnet.
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Das ist ein Test. Auf der Arbeit war heute viel los.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        await _run(pipeline, audioPath: 'x.wav');

        // Genau eine Aussage eingeordnet (der Arbeits-Satz), der neutrale nicht
        // (KeywordClassifier → assign:false ohne Treffer). Das ist der Kern:
        // neutrale Sätze bekommen KEINE Kategorie/Mark.
        final stmts = repo.statements;
        expect(stmts, hasLength(1));
        expect(stmts.single.text, contains('Arbeit'));
      },
    );

    test(
      'restrictCategoryId beschränkt die Klassifikation auf eine Kategorie',
      () async {
        // „Auf Kategorie beschränken": Der Classifier sieht nur die gewählte
        // Kategorie → der andere Satz (Körper) wird NICHT eingeordnet.
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw =
            'Heute war im Büro viel Stress. Ich war joggen und beim Arzt.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final berufId = categoryIdByName('Arbeit');
        await pipeline
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
              restrictCategoryId: berufId,
            )
            .toList();

        final stmts = repo.statements;
        expect(stmts, isNotEmpty);
        // Ausschließlich Beruf-Marks; der Körper/Gesundheit-Satz fällt raus.
        expect(stmts.map((s) => s.categoryId).toSet(), {berufId});
        expect(stmts.any((s) => s.text.contains('joggen')), isFalse);
      },
    );

    test(
      'Zusammenfassung entsteht immer — auch ohne eingeordnete Kategorie',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Das ist ein Test. Mehr gibt es dazu nicht zu sagen.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        await _run(pipeline, audioPath: 'x.wav');

        final rec = repo.recordings.single;
        // Nichts eingeordnet (kein Keyword-Treffer) …
        expect(repo.statementsFor(rec.id), isEmpty);
        // … aber es gibt trotzdem eine Zusammenfassung (extraktiv aus dem Text).
        expect(rec.summary, isNotEmpty);
      },
    );

    test(
      'Beschränkung erzwingt die Kategorie, wenn nichts über die Marge kommt',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Heute war ein ruhiger Tag ohne besondere Vorkommnisse.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final finanzenId = categoryIdByName('Finanzen');
        await pipeline
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
              restrictCategoryId: finanzenId,
            )
            .toList();

        // Trotz fehlender Marge trägt der Eintrag die bewusst gewählte Kategorie.
        final stmts = repo.statements;
        expect(stmts, hasLength(1));
        expect(stmts.single.categoryId, finanzenId);
        expect(repo.recordings.single.summary, isNotEmpty);
      },
    );

    test(
      'restrictSubcategory setzt die Unterkategorie auf die Statements',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw = 'Heute war im Büro viel Stress.';
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(raw),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        final berufId = categoryIdByName('Arbeit');
        await pipeline
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
              restrictCategoryId: berufId,
              restrictSubcategory: 'Hauptjob',
            )
            .toList();

        final stmts = repo.statements;
        expect(stmts, isNotEmpty);
        expect(stmts.every((s) => s.categoryId == berufId), isTrue);
        expect(stmts.every((s) => s.subcategory == 'Hauptjob'), isTrue);
        // Der Eintrag trägt die Unterkategorie (für den Journal-Filter).
        final entry =
            (await repo.watchJournalEntries(userId: 'local').first).single;
        expect(entry.subcategories, ['Hauptjob']);
      },
    );

    test(
      'ohne Beschränkung bleibt subcategory null (keine Auto-Zuordnung)',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        final pipeline = _pipeline(
          transcription: FakeTranscriptionService.single(
            'Heute war im Büro viel Stress.',
          ),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repo: repo,
        );

        await _run(pipeline, audioPath: 'x.wav');

        final stmts = repo.statements;
        expect(stmts, isNotEmpty);
        expect(stmts.every((s) => s.subcategory == null), isTrue);
      },
    );

    test('auto-extrahierte Aufgabe erbt die Kategorie ihres Segments', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      // „ich muss … noch" = Aufgabe; „Stromrechnung/zahlen" → Finanzen.
      const raw = 'Ich muss noch die Stromrechnung bezahlen.';
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single(raw),
        // Deutsch nutzt jetzt den LLM-Task-Schritt; die Aufgabe kommt über den Fake.
        cleanup: FakeCleanupService(taskIndices: [0]),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      await _run(pipeline, audioPath: 'x.wav');

      final task = repo.tasks.single;
      expect(task.text, contains('Stromrechnung'));
      expect(task.categoryId, categoryIdByName('Finanzen'));
      expect(task.recordingId, repo.recordings.single.id); // Herkunft
    });

    test('Titel landet als unbestätigter Vorschlag am Recording', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single(
          'Heute war im Büro viel Stress.',
        ),
        cleanup: FakeCleanupService(scriptedTitle: 'Stress im Büro'),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      await _run(pipeline, audioPath: 'x.wav');

      final rec = repo.recordings.single;
      expect(rec.title, 'Stress im Büro');
      expect(rec.titleConfirmed, isFalse); // frisch generiert = Vorschlag
    });

    test('Titel-Fehler ⇒ Eintrag fertig ohne Titel (fail-per-Stufe)', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      // Cleanup ok, aber der Titel-Schritt liefert Err (leerer abgeleiteter
      // Titel) — die Pipeline muss trotzdem fertig werden.
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single('Heute war ein Tag.'),
        cleanup: _TitleFailingCleanup(),
        classifier: KeywordClassifier(),
        repo: repo,
      );

      final events = await _run(pipeline, audioPath: 'x.wav');

      expect(events.last, isA<PipelineDone>());
      final rec = repo.recordings.single;
      expect(rec.status, ProcessingStatus.ready);
      expect(rec.title, isNull);
    });

    test('warmUp wird vor der Klassifikation aufgerufen', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final classifier = KeywordClassifier();
      final pipeline = _pipeline(
        transcription: FakeTranscriptionService.single('Joggen war gut.'),
        cleanup: FakeCleanupService(),
        classifier: classifier,
        repo: repo,
      );

      await _run(pipeline, audioPath: 'x.wav');

      expect(classifier.warmedUp, isTrue);
    });
  });
}
