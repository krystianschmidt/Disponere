// Minimieren- & Queue-Flow (activeJobProvider):
//
// 1. Die Pipeline überlebt Navigator.pop (Minimieren) und läuft im
//    activeJobProvider bis PipelineDone weiter — auch wenn direkt nach dem
//    Öffnen des Ladeschirms minimiert wird (der Job wird synchron in
//    ProcessingScreen.initState eingereiht → nie Datenverlust).
// 2. journalEntriesProvider blendet noch nicht fertige Aufnahmen aus.
// 3. Ein fertiger, aber noch nicht bestätigter Job steht nicht zusätzlich als
//    normaler Listeneintrag da (kein Doppel-Eintrag, Geräte-Befund 2026-07-16).
// 4. QUEUE: eine zweite Aufnahme, gestartet während die erste noch verarbeitet,
//    überschreibt die erste NICHT — beide gehen der Reihe nach durch (Geräte-
//    Befund 2026-07-16).

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/features/capture/processing_screen.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

JournalPipeline _fakePipeline(InMemoryJournalRepository repo,
        {String? sttFailWith = 'STT darf nicht laufen'}) =>
    JournalPipeline(
      transcription: FakeTranscriptionService(failWith: sttFailWith),
      cleanup: FakeCleanupService(),
      classifier: KeywordClassifier(),
      repository: repo,
    );

void main() {
  testWidgets(
      'Minimieren (auch direkt nach dem Öffnen) lässt die Pipeline im Hintergrund fertig laufen',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      pipelineProvider.overrideWithValue(_fakePipeline(repo)),
    ]);
    addTearDown(container.dispose);

    // Wie im echten Flow liegt ProcessingScreen auf einem Screen darunter
    // (hier ein Platzhalter statt Shell/RecordingScreen).
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: l10nApp(Builder(builder: (context) {
        return Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProcessingScreen(
                      rawText: 'Heute war im Büro viel Stress.'),
                ),
              ),
              child: const Text('start'),
            ),
          ),
        );
      })),
    ));
    await tester.pump();

    await tester.tap(find.text('start'));
    await tester.pump(); // Navigation → ProcessingScreen
    await tester.pump(const Duration(milliseconds: 300)); // Route-Transition
    expect(find.byType(ProcessingScreen), findsOneWidget);

    // Der Job wird synchron in initState eingereiht → existiert sofort (steht
    // noch VOR dem Anlauf-Delay in der Queue, kann also nie verloren gehen).
    expect(container.read(activeJobProvider), hasLength(1));

    // Minimieren. Antippbar ist nur der Kreis-Button (Icon), nicht das
    // "Minimieren"-Label daneben — wie im Mockup (nur das <button> trägt den Tap).
    await tester.tap(find.byKey(const Key('minimizeButton')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // Pop-Transition abschließen
    expect(find.byType(ProcessingScreen), findsNothing);

    // Pipeline im Hintergrund fertig laufen lassen, ganz ohne ProcessingScreen.
    for (var i = 0;
        i < 30 && !container.read(activeJobProvider).any((j) => j.done);
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final jobs = container.read(activeJobProvider);
    expect(jobs.single.status, JobStatus.done);
    expect(repo.recordings.single.status, ProcessingStatus.ready);
    expect(repo.recordings.single.rawTranscript, 'Heute war im Büro viel Stress.');
  });

  test(
      'REGRESSION Job-Karten-Reihenfolge: NEUESTE Aufnahme zuerst — unabhängig '
      'von der Einreih-Reihenfolge. (Die Recovery reiht in DB-Reihenfolge ein '
      '(created_at DESC); vorher stand dadurch eine ältere „fertig zur '
      'Ansicht"-Karte über der neueren, noch ladenden Aufnahme.)', () {
    final older = ActiveJob(
      id: 'alt',
      status: JobStatus.done, // fertig zur Ansicht
      isText: false,
      step: 4,
      statements: const [],
      categories: const [],
      runCreatedAt: DateTime(2026, 7, 20, 9),
    );
    final newer = ActiveJob(
      id: 'neu',
      status: JobStatus.running, // lädt noch
      isText: false,
      step: 1,
      statements: const [],
      categories: const [],
      runCreatedAt: DateTime(2026, 7, 20, 11),
    );

    // Egal wie herum eingereiht: die neuere (noch ladende) steht oben.
    expect(jobsNewestFirst([newer, older]).map((j) => j.id), ['neu', 'alt']);
    expect(jobsNewestFirst([older, newer]).map((j) => j.id), ['neu', 'alt']);
  });

  test(
      'REGRESSION Reihenfolge über den App-Neustart: eine wiederhergestellte '
      '„fertig zur Ansicht"-Karte behält ihre Aufnahmezeit (vorher hatte sie '
      'gar keine und rutschte ans Ende — die Karten standen danach anders als '
      'vor dem Schließen)', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);
    final jobs = container.read(activeJobProvider.notifier);

    final alt = DateTime(2026, 7, 24, 9);
    final neu = DateTime(2026, 7, 24, 11);
    // Die ältere Notiz ist fertig zur Ansicht, die neuere wird noch verarbeitet.
    final readyId = jobs.enqueueReadyForReview(Recording(
      id: 'fertig', userId: 'u', createdAt: alt, updatedAt: alt,
      rawTranscript: 'roh', cleanedText: 'fertig',
      status: ProcessingStatus.ready,
    ));
    final laufend = ActiveJob(
      id: 'laufend',
      status: JobStatus.running,
      isText: true,
      step: 1,
      statements: const [],
      categories: const [],
      runCreatedAt: neu,
    );

    final ready = container.read(activeJobProvider).single;
    expect(ready.startedAt, alt, reason: 'Aufnahmezeit übernommen');
    expect(jobsNewestFirst([ready, laufend]).map((j) => j.id),
        ['laufend', readyId], reason: 'ältere „fertig"-Karte bleibt unten');
  });

  test('journalEntriesProvider blendet noch nicht fertige Aufnahmen aus', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    final now = DateTime(2026, 7, 16);
    await repo.saveRecording(Recording(
      id: 'in-progress',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'noch nicht fertig',
      status: ProcessingStatus.cleaning,
    ));
    await repo.saveRecording(Recording(
      id: 'finished',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'fertig',
      cleanedText: 'Fertig.',
      status: ProcessingStatus.done,
    ));

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
    ]);
    addTearDown(container.dispose);

    final entries = await container.read(journalEntriesProvider.future);
    expect(entries.map((e) => e.recording.id), ['finished']);
  });

  test(
      'Ein fertiger, aber noch nicht bestätigter Job steht nicht zusätzlich als '
      'normaler Listeneintrag da (kein Doppel-Eintrag)', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    final now = DateTime(2026, 7, 16);
    await repo.saveRecording(Recording(
      id: 'job-rec',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'fertig verarbeitet',
      cleanedText: 'Fertig verarbeitet.',
      status: ProcessingStatus.done,
    ));

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      // Simuliert: PipelineDone ist bereits durch (Status „done" in der DB),
      // aber der Nutzer hat im Ergebnis-Screen noch nicht gespeichert/
      // verworfen — der Job ist noch aktiv.
      activeJobProvider.overrideWith((ref) => _FixedJobs(ref, const [
            ActiveJob(
                id: 'job-1',
                status: JobStatus.done,
                isText: false,
                step: 4,
                statements: [],
                categories: [],
                recordingId: 'job-rec'),
          ])),
    ]);
    addTearDown(container.dispose);

    expect(await container.read(journalEntriesProvider.future), isEmpty);

    // Nutzer tippt „Im Journal speichern" (bzw. „Speichern & bearbeiten") —
    // das räumt den Job über clear() ab, s. ResultScreen._save.
    container.read(activeJobProvider.notifier).clear('job-1');

    final entries = await container.read(journalEntriesProvider.future);
    expect(entries.map((e) => e.recording.id), ['job-rec']);
  });

  test(
      'REGRESSION: ein früh persistierter (savedRecordingId), schon auf done '
      'stehender Eintrag blitzt NICHT in der Timeline auf — er bleibt versteckt, '
      'bis der Job bestätigt/abgeräumt ist', () async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    final now = DateTime(2026, 7, 19);
    // Die Pipeline setzt status=done bereits, BEVOR PipelineDone die recordingId
    // an den Job meldet — der Job trägt in diesem Fenster nur savedRecordingId.
    await repo.saveRecording(Recording(
      id: 'early-rec',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'früh gespeichert, schon fertig',
      cleanedText: 'Fertig.',
      status: ProcessingStatus.done,
    ));

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      activeJobProvider.overrideWith((ref) => _FixedJobs(ref, const [
            ActiveJob(
                id: 'job-1',
                status: JobStatus.running,
                isText: false,
                step: 3,
                statements: [],
                categories: [],
                // recordingId noch NICHT gesetzt (PipelineDone steht aus),
                // savedRecordingId schon.
                savedRecordingId: 'early-rec'),
          ])),
    ]);
    addTearDown(container.dispose);

    // Trotz status=done in der DB bleibt der Eintrag versteckt (kein Aufblitzen).
    expect(await container.read(journalEntriesProvider.future), isEmpty);
  });

  testWidgets(
      'Queue: eine zweite Aufnahme während die erste läuft überschreibt sie '
      'nicht — beide gehen durch', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      pipelineProvider.overrideWithValue(_fakePipeline(repo)),
    ]);
    addTearDown(container.dispose);

    // Ein Widget mounten, damit tester.pump die Timer (Anlauf-Delay) treibt.
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const SizedBox(),
    ));

    final ctrl = container.read(activeJobProvider.notifier);
    // Zwei Aufnahmen quasi gleichzeitig einreihen (zweite noch während die
    // erste im Anlauf-Delay/Verarbeitung steckt).
    ctrl.enqueue(rawText: 'Erste Aufnahme über das Büro.');
    ctrl.enqueue(rawText: 'Zweite Aufnahme über Gesundheit und joggen.');

    // Beide sind sofort in der Queue — die zweite hat die erste NICHT ersetzt.
    expect(container.read(activeJobProvider), hasLength(2));
    // Höchstens einer verarbeitet gleichzeitig (Geräte-Last).
    expect(
        container.read(activeJobProvider).where((j) => j.status == JobStatus.running),
        hasLength(lessThanOrEqualTo(1)));

    // Beide der Reihe nach fertig laufen lassen.
    for (var i = 0;
        i < 60 &&
            container.read(activeJobProvider).where((j) => j.done).length < 2;
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final jobs = container.read(activeJobProvider);
    expect(jobs.where((j) => j.done), hasLength(2));
    // Entscheidend: BEIDE Aufnahmen wurden persistiert (keine ging verloren).
    expect(repo.recordings, hasLength(2));
    expect(
      repo.recordings.map((r) => r.rawTranscript).toSet(),
      {'Erste Aufnahme über das Büro.', 'Zweite Aufnahme über Gesundheit und joggen.'},
    );
  });

  testWidgets(
      'Job-Sprache wird beim Einreihen eingefroren — ein Sprachwechsel, während '
      'der Job minimiert/in der Queue läuft, ändert seine Verarbeitungssprache '
      'NICHT mehr nachträglich (Geräte-Befund 2026-07-18)', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    final cleanup = FakeCleanupService();
    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      pipelineProvider.overrideWithValue(JournalPipeline(
        transcription: FakeTranscriptionService(failWith: 'STT darf nicht laufen'),
        cleanup: cleanup,
        classifier: KeywordClassifier(),
        repository: repo,
      )),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const SizedBox(),
    ));

    final ctrl = container.read(activeJobProvider.notifier);
    ctrl.enqueue(rawText: 'Ich habe heute im Büro gearbeitet.', language: 'en');

    // Die Job-Karte trägt sofort die beim Start eingefangene Sprache.
    expect(container.read(activeJobProvider).single.language, 'en');

    // Nutzer wechselt die App-Sprache, WÄHREND dieser Job noch läuft/wartet.
    container.read(languageProvider.notifier).setLanguage('de');

    for (var i = 0;
        i < 30 && !container.read(activeJobProvider).any((j) => j.done);
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(container.read(activeJobProvider).single.status, JobStatus.done);
    // Entscheidend: die Pipeline hat trotz des Sprachwechsels mit 'en'
    // verarbeitet — der Job bleibt bei seiner beim Start eingefangenen Sprache.
    expect(cleanup.lastCleanLanguage, 'en');
  });
}

class _FixedJobs extends ActiveJobController {
  _FixedJobs(super.ref, List<ActiveJob> initial) {
    state = initial;
  }
}
