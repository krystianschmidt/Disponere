// Crash-Recovery beim App-Start (RecoveryService): unfertige Notizen, deren
// Verarbeitung durch ein Schließen der App abgebrochen wurde, werden wieder in
// die Queue gestellt (statt als unsichtbare status!=done-Waise zurückzubleiben);
// nicht wiederherstellbare Zeilen werden entfernt.
//
// Getestet wird die Entscheidungs-/Resume-Logik über `resumeUnfinished` (das
// Orphan-WAV-Cleanup in `recover` braucht path_provider und wird am Gerät
// geprüft). audioExists ist injiziert → kein echtes Dateisystem nötig.

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/recovery/recovery_service.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';

JournalPipeline _fake(
  InMemoryJournalRepository repo, {
  String? sttFailWith = 'STT darf nicht laufen',
  String? sttText,
}) => JournalPipeline(
  transcription: sttText != null
      ? FakeTranscriptionService.single(sttText)
      : FakeTranscriptionService(failWith: sttFailWith),
  cleanup: FakeCleanupService(),
  classifier: KeywordClassifier(),
  repository: repo,
);

void main() {
  testWidgets(
    'Recovery: unterbrochene Notiz (cleaning, Rohtranskript da) wird beim Start '
    'aus dem Rohtranskript fertig verarbeitet — Id + createdAt bleiben',
    (tester) async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      await repo.seedDefaultCategories('local');
      final created = DateTime(2026, 7, 20, 9);
      await repo.saveRecording(
        Recording(
          id: 'rec-1',
          userId: 'local',
          createdAt: created,
          updatedAt: created,
          rawTranscript: 'Heute war im Büro viel Stress.',
          status: ProcessingStatus.cleaning,
          language: 'de',
        ),
      );

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          pipelineProvider.overrideWithValue(_fake(repo)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );

      await RecoveryService(
        repo,
        container.read(activeJobProvider.notifier),
        audioExists: (_) => false,
      ).resumeUnfinished(userId: 'local');

      // Ein Recovery-Job wurde eingereiht.
      expect(container.read(activeJobProvider), hasLength(1));

      for (
        var i = 0;
        i < 40 && !container.read(activeJobProvider).any((j) => j.done);
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      final saved = (await repo.getRecording('rec-1')).value;
      expect(saved.status, ProcessingStatus.ready);
      expect(saved.cleanedText, isNotNull);
      expect(saved.createdAt, created);
    },
  );

  test('REGRESSION Verarbeitungs-Reihenfolge: die Recovery reiht ÄLTESTE ZUERST '
      'ein — sonst nimmt die FIFO-Queue nach dem Neustart die neueste Notiz '
      'zuerst, und die gerade ladende Karte sprang nach oben', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    Recording rec(String id, DateTime at) => Recording(
      id: id,
      userId: 'local',
      createdAt: at,
      updatedAt: at,
      rawTranscript: 'roh $id',
      status: ProcessingStatus.cleaning,
      language: 'de',
    );
    // Reihenfolge des Speicherns bewusst durcheinander.
    await repo.saveRecording(rec('mitte', DateTime(2026, 7, 24, 10)));
    await repo.saveRecording(rec('alt', DateTime(2026, 7, 24, 9)));
    await repo.saveRecording(rec('neu', DateTime(2026, 7, 24, 11)));

    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    await RecoveryService(
      repo,
      container.read(activeJobProvider.notifier),
      audioExists: (_) => false,
    ).resumeUnfinished(userId: 'local');

    // Einreih-Reihenfolge = Aufnahmezeit aufsteigend → die älteste läuft zuerst
    // (wie vor dem Schließen), die Karten stehen weiterhin neueste-zuerst.
    final jobs = container.read(activeJobProvider);
    expect([for (final j in jobs) j.savedRecordingId], ['alt', 'mitte', 'neu']);
    expect(
      [for (final j in jobsNewestFirst(jobs)) j.savedRecordingId],
      ['neu', 'mitte', 'alt'],
    );
  });

  test('Recovery: transcribing OHNE Audio ist nicht wiederherstellbar → Zeile '
      'wird entfernt, kein Job', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    final now = DateTime(2026, 7, 20);
    await repo.saveRecording(
      Recording(
        id: 'rec-x',
        userId: 'local',
        createdAt: now,
        updatedAt: now,
        audioPath: '/pending/gone.wav',
        rawTranscript: '',
        status: ProcessingStatus.transcribing,
        language: 'de',
      ),
    );

    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    final keep = await RecoveryService(
      repo,
      container.read(activeJobProvider.notifier),
      audioExists: (_) => false,
    ).resumeUnfinished(userId: 'local');

    expect(keep, isEmpty);
    expect((await repo.getRecording('rec-x')).isErr, isTrue); // gelöscht
    expect(container.read(activeJobProvider), isEmpty); // kein Job
  });

  testWidgets(
    'Recovery: transcribing MIT vorhandenem Audio → erneut transkribieren '
    '(STT-Resume), Audio-Pfad wird als „noch gebraucht" gemeldet',
    (tester) async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      await repo.seedDefaultCategories('local');
      final created = DateTime(2026, 7, 20, 8);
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

      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          pipelineProvider.overrideWithValue(
            _fake(
              repo,
              sttFailWith: null,
              sttText: 'Heute war im Büro viel Stress.',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );

      final keep = await RecoveryService(
        repo,
        container.read(activeJobProvider.notifier),
        audioExists: (_) => true,
      ).resumeUnfinished(userId: 'local');

      expect(keep, contains('/pending/rec-2.wav'));
      expect(container.read(activeJobProvider), hasLength(1));

      for (
        var i = 0;
        i < 40 && !container.read(activeJobProvider).any((j) => j.done);
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      final saved = (await repo.getRecording('rec-2')).value;
      expect(saved.status, ProcessingStatus.ready);
      expect(saved.rawTranscript, 'Heute war im Büro viel Stress.');
      expect(saved.createdAt, created);
    },
  );

  test('Recovery: FERTIG verarbeitete, aber NICHT bestätigte Notiz (ready) kommt '
      'als „fertig zur Ansicht"-Karte zurück — sie wird NICHT still in die '
      'Timeline übernommen', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final now = DateTime(2026, 7, 20);
    await repo.saveRecording(
      Recording(
        id: 'ready-1',
        userId: 'local',
        createdAt: now,
        updatedAt: now,
        rawTranscript: 'Heute war im Büro viel Stress.',
        cleanedText: 'Heute war im Büro viel Stress.',
        status: ProcessingStatus.ready, // verarbeitet, aber unbestätigt
        language: 'de',
      ),
    );

    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    await RecoveryService(
      repo,
      container.read(activeJobProvider.notifier),
      audioExists: (_) => false,
    ).resumeUnfinished(userId: 'local');

    // Sie ist als fertiger Job zurück (Karte „fertig zur Ansicht") …
    final jobs = container.read(activeJobProvider);
    expect(jobs, hasLength(1));
    expect(jobs.single.status, JobStatus.done);
    expect(jobs.single.recordingId, 'ready-1');
    // … und taucht NICHT in der Timeline auf (erst „Speichern" macht sie done).
    expect(await container.read(journalEntriesProvider.future), isEmpty);
    // Nichts wurde neu verarbeitet/verändert.
    expect(
      (await repo.getRecording('ready-1')).value.status,
      ProcessingStatus.ready,
    );
  });

  test(
    'Recovery fasst FERTIGE Notizen nicht an (kein Job, nicht gelöscht)',
    () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final now = DateTime(2026, 7, 20);
      await repo.saveRecording(
        Recording(
          id: 'done-1',
          userId: 'local',
          createdAt: now,
          updatedAt: now,
          rawTranscript: 'fertig',
          cleanedText: 'Fertig.',
          status: ProcessingStatus.done,
          language: 'de',
        ),
      );

      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final keep = await RecoveryService(
        repo,
        container.read(activeJobProvider.notifier),
        audioExists: (_) => true,
      ).resumeUnfinished(userId: 'local');

      expect(keep, isEmpty);
      expect(container.read(activeJobProvider), isEmpty); // kein Recovery-Job
      expect((await repo.getRecording('done-1')).isOk, isTrue); // unangetastet
    },
  );

  testWidgets(
    'Einreihen persistiert SOFORT einen durablen Anker — auch eine WARTENDE '
    '(queued) Aufnahme überlebt einen Kill (geht nicht verloren)',
    (tester) async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      await repo.seedDefaultCategories('local');
      final container = ProviderContainer(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          pipelineProvider.overrideWithValue(
            _fake(
              repo,
              sttFailWith: null,
              sttText: 'Heute war im Büro viel Stress.',
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const SizedBox(),
        ),
      );

      final ctrl = container.read(activeJobProvider.notifier);
      // Zwei Aufnahmen fast gleichzeitig einreihen; die zweite wartet (queued).
      await ctrl.enqueue(audioPath: '/pending/a.wav');
      await ctrl.enqueue(audioPath: '/pending/b.wav');

      // SOFORT (noch vor dem 400-ms-Anlauf, die Pipeline hat also nichts
      // überschrieben): BEIDE haben eine durable transcribing-Zeile mit ihrer WAV
      // — auch die noch wartende. Ein Kill würde sie NICHT verlieren.
      final recs = repo.recordings;
      expect(recs, hasLength(2));
      expect(
        recs.every((r) => r.status == ProcessingStatus.transcribing),
        isTrue,
      );
      expect(recs.map((r) => r.audioPath).toSet(), {
        '/pending/a.wav',
        '/pending/b.wav',
      });

      // Beide der Reihe nach fertig laufen lassen (drainet auch die Anlauf-Timer,
      // sonst meckert das Test-Framework über einen offenen Timer beim Dispose).
      for (
        var i = 0;
        i < 60 &&
            container.read(activeJobProvider).where((j) => j.done).length < 2;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(
        repo.recordings.where((r) => r.status == ProcessingStatus.ready),
        hasLength(2),
      ); // keine ging verloren
    },
  );

  testWidgets('Einreihen einer GETIPPTEN Notiz persistiert sofort einen durablen '
      'cleaning-Anker mit dem Volltext (kein STT-Fenster) — sie überlebt einen '
      'Kill und läuft aus dem Anker bis ready durch', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final container = ProviderContainer(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        // STT darf im Tipp-Pfad NIE laufen — failWith würde es verraten.
        pipelineProvider.overrideWithValue(_fake(repo)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SizedBox()),
    );

    await container
        .read(activeJobProvider.notifier)
        .enqueue(rawText: 'Heute war im Büro viel Stress.');

    // SOFORT (noch vor dem 400-ms-Anlauf): der Anker steht als `cleaning` mit
    // dem getippten Text (nicht `transcribing`, es gibt kein STT-Fenster) und
    // ohne Audio. Ein Kill hier würde die Notiz NICHT verlieren.
    final anchor = repo.recordings.single;
    expect(anchor.status, ProcessingStatus.cleaning);
    expect(anchor.rawTranscript, 'Heute war im Büro viel Stress.');
    expect(anchor.audioPath ?? '', isEmpty);

    // Weiterlaufen lassen: die Stufen 2–4 laufen aus dem Anker durch bis `ready`.
    for (
      var i = 0;
      i < 40 && !container.read(activeJobProvider).any((j) => j.done);
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    final saved = repo.recordings.single;
    expect(saved.id, anchor.id); // dieselbe Zeile — kein Zweit-Eintrag
    expect(saved.status, ProcessingStatus.ready);
    expect(saved.cleanedText, isNotNull);
  });

  test('Recovery: cleaning-Zeile mit LEEREM Rohtranskript ist nicht '
      'wiederherstellbar → entfernt', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    final now = DateTime(2026, 7, 20);
    await repo.saveRecording(
      Recording(
        id: 'empty-1',
        userId: 'local',
        createdAt: now,
        updatedAt: now,
        rawTranscript: '   ', // nur Whitespace → nichts zu verarbeiten
        status: ProcessingStatus.cleaning,
        language: 'de',
      ),
    );

    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);

    await RecoveryService(
      repo,
      container.read(activeJobProvider.notifier),
      audioExists: (_) => false,
    ).resumeUnfinished(userId: 'local');

    expect((await repo.getRecording('empty-1')).isErr, isTrue); // gelöscht
    expect(container.read(activeJobProvider), isEmpty);
  });
}
