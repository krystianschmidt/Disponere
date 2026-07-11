// Widget-Test für die Tipp-Eingabe: Text eintippen → „Sortieren & speichern"
// → ProcessingScreen (runFromText, ohne Transkribieren-Schritt) → ResultScreen.
// Die Pipeline läuft mit Fakes + In-Memory-Repo — derselbe Orchestrierungs-Pfad
// wie in der App, nur ohne Modelle.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/features/capture/processing_screen.dart';
import 'package:disponere/features/capture/result_screen.dart';
import 'package:disponere/features/capture/typing_screen.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

void main() {
  testWidgets('Tippen → speichern → Eintrag landet im Result-Screen',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    final pipeline = JournalPipeline(
      // STT darf bei Tipp-Eingabe nie laufen — failWith würde es verraten.
      transcription: FakeTranscriptionService(failWith: 'STT darf nicht laufen'),
      cleanup: FakeCleanupService(),
      classifier: KeywordClassifier(),
      repository: repo,
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        pipelineProvider.overrideWithValue(pipeline),
      ],
      child: l10nApp(const TypingScreen()),
    ));
    await tester.pumpAndSettle();

    // Button ohne Text: gedimmt, tut nichts.
    await tester.tap(find.text('Sortieren & speichern'));
    await tester.pump();
    expect(find.byType(TypingScreen), findsOneWidget);

    await tester.enterText(
        find.byType(TextField), 'Heute war im Büro viel Stress.');
    await tester.pump();
    await tester.tap(find.text('Sortieren & speichern'));
    await tester.pump(); // Navigation → ProcessingScreen
    await tester.pump(const Duration(milliseconds: 500)); // Anlauf-Delay

    // Verarbeitung läuft mit Fakes in Mikrotasks durch → bis zum Result pumpen
    // (pumpAndSettle geht nicht: der Processing-Spinner animiert endlos).
    for (var i = 0;
        i < 20 && tester.any(find.byType(ProcessingScreen));
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(ResultScreen), findsOneWidget);
    // Eintrag ist persistiert: Rohtext = getippter Text, kein Audio.
    final rec = repo.recordings.single;
    expect(rec.rawTranscript, 'Heute war im Büro viel Stress.');
    expect(rec.audioPath ?? '', isEmpty);
    expect(repo.statements, isNotEmpty); // „Büro/Stress" → Arbeit
  });

  testWidgets('Text-Modus zeigt keinen „Transkribieren"-Schritt',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final pipeline = JournalPipeline(
      transcription: FakeTranscriptionService(failWith: 'unbenutzt'),
      cleanup: FakeCleanupService(),
      classifier: KeywordClassifier(),
      repository: repo,
    );

    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        pipelineProvider.overrideWithValue(pipeline),
      ],
      child: l10nApp(
        const ProcessingScreen(rawText: 'Ich war heute joggen.'),
      ),
    ));
    await tester.pump();

    expect(find.text('Transkribieren'), findsNothing);
    expect(find.text('Bereinigen'), findsOneWidget);
    expect(find.text('Sortieren'), findsOneWidget);
    expect(find.text('Zusammenfassen'), findsOneWidget);

    // Durchlaufen lassen, damit keine Timer/Streams offen bleiben.
    await tester.pump(const Duration(milliseconds: 500));
    for (var i = 0;
        i < 20 && tester.any(find.byType(ProcessingScreen));
        i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(ResultScreen), findsOneWidget);
  });
}
