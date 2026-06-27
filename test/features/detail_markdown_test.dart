// Widget-Test für die Markdown-Ansicht der Detail-Ansicht: Fließtext↔Markdown
// umschalten, gerenderte Blöcke sehen, kopieren.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';

void main() {
  testWidgets('Markdown-Ansicht rendern + kopieren', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit = (await repo.getCategories(userId: 'local')).value
        .firstWhere((c) => c.name == 'Arbeit');
    final now = DateTime(2026, 7, 5, 9, 41);
    await repo.saveRecording(Recording(
      id: 'r1', userId: 'local', createdAt: now, updatedAt: now,
      rawTranscript: 'roh', cleanedText: 'Ich war heute im Büro.',
      summary: const [SummaryBullet(text: 'Im Büro gewesen', categoryId: 's-local-1')],
      status: ProcessingStatus.done,
    ));
    await repo.saveStatement(Statement(
      id: 's1', recordingId: 'r1', userId: 'local', text: 'im Büro',
      categoryId: arbeit.id, confidence: 0.5, userConfirmed: false,
      orderIndex: 0, createdAt: now, updatedAt: now,
    ));

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: DetailScreen(recordingId: 'r1')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    // In den Markdown-Modus wechseln.
    await tester.tap(find.text('Markdown'));
    await tester.pump();

    // Gerenderte Blöcke: H1 „Eintrag", Abschnitts-Überschrift, Bullet-Text.
    expect(find.text('Eintrag'), findsOneWidget);
    expect(find.text('ZUSAMMENFASSUNG'), findsOneWidget);
    expect(find.text('Im Büro gewesen'), findsOneWidget);

    // Kopieren zeigt Bestätigung (Button ggf. erst in den Blick scrollen).
    await tester.ensureVisible(find.text('Markdown kopieren'));
    await tester.pump();
    await tester.tap(find.text('Markdown kopieren'));
    await tester.pump(); // Snackbar einblenden
    expect(find.text('Markdown kopiert'), findsOneWidget);
  });
}
