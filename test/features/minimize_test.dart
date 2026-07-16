// Minimieren-Flow: die Pipeline überlebt Navigator.pop (Minimieren) und läuft
// im activeJobProvider weiter bis PipelineDone — der zentrale Verhaltensvertrag
// hinter "Ladeprozess minimieren". Der erste Test minimiert sogar VOR dem
// Anlauf-Delay (deckt den Fall ab, dass der Job noch gar nicht gestartet
// wurde, als der Screen verschwand — der Job darf trotzdem starten, s.
// ProcessingScreen._start).
//
// Zweiter Test: journalEntriesProvider blendet noch nicht fertige Aufnahmen
// aus (sonst würde eine minimierte, laufende Aufnahme parallel als
// unvollständiger Eintrag in Home/Journal auftauchen).

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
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

void main() {
  testWidgets(
      'Minimieren (auch vor dem Anlauf-Delay) lässt die Pipeline im Hintergrund fertig laufen',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    final pipeline = JournalPipeline(
      transcription: FakeTranscriptionService(failWith: 'STT darf nicht laufen'),
      cleanup: FakeCleanupService(),
      classifier: KeywordClassifier(),
      repository: repo,
    );

    final container = ProviderContainer(overrides: [
      repositoryProvider.overrideWithValue(repo),
      pipelineProvider.overrideWithValue(pipeline),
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

    // Minimieren, BEVOR das 400-ms-Anlauf-Delay verstrichen ist (bisher 300ms
    // Route-Transition) — der Job wurde noch gar nicht im Provider gestartet.
    // Antippbar ist nur der Kreis-Button (Icon), nicht das "Minimieren"-Label
    // daneben — wie im Mockup, wo nur das <button>-Element den Klick trägt.
    expect(container.read(activeJobProvider), isNull);
    expect(find.byKey(const Key('minimizeButton')), findsOneWidget);
    await tester.tap(find.byKey(const Key('minimizeButton')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1)); // Pop-Transition abschließen
    expect(find.byType(ProcessingScreen), findsNothing);

    // Pipeline im Hintergrund fertig laufen lassen, ganz ohne ProcessingScreen.
    for (var i = 0;
        i < 20 &&
            (container.read(activeJobProvider) == null ||
                !container.read(activeJobProvider)!.done);
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    final job = container.read(activeJobProvider);
    expect(job, isNotNull);
    expect(job!.done, isTrue);
    expect(repo.recordings.single.status, ProcessingStatus.done);
    expect(repo.recordings.single.rawTranscript, 'Heute war im Büro viel Stress.');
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
}
