// Widget-Test für die Markdown-Ansicht der Detail-Ansicht: Fließtext↔Markdown
// umschalten, gerenderte Blöcke sehen, kopieren.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<InMemoryJournalRepository> _seededRepo() async {
  final repo = InMemoryJournalRepository();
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
  return repo;
}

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
      child: l10nApp(const DetailScreen(recordingId: 'r1')),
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

  testWidgets('Teilen ruft den Sharer mit Markdown + .md-Dateiname', (tester) async {
    final repo = await _seededRepo();
    addTearDown(repo.dispose);

    String? sharedMd;
    String? sharedFile;
    Future<void> recorder(String md,
        {required String fileName, String? subject}) async {
      sharedMd = md;
      sharedFile = fileName;
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        markdownShareProvider.overrideWithValue(recorder),
      ],
      child: l10nApp(const DetailScreen(recordingId: 'r1')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Markdown'));
    await tester.pump();

    await tester.ensureVisible(find.text('Markdown teilen'));
    await tester.pump();
    await tester.tap(find.text('Markdown teilen'));
    await tester.pump();

    expect(sharedMd, isNotNull);
    expect(sharedMd, contains('Im Büro gewesen')); // Bullet aus dem Markdown
    expect(sharedFile, endsWith('.md'));
    expect(sharedFile, contains('2026-07-05')); // Dateiname aus dem Eintragsdatum
  });

  testWidgets('Share-Fehler bleibt im Detail-Screen fachlich sichtbar',
      (tester) async {
    final repo = await _seededRepo();
    addTearDown(repo.dispose);

    Future<void> failingSharer(String markdown,
        {required String fileName, String? subject}) async {
      throw StateError('Share nicht verfügbar');
    }

    await tester.pumpWidget(ProviderScope(
      overrides: [
        repositoryProvider.overrideWithValue(repo),
        markdownShareProvider.overrideWithValue(failingSharer),
      ],
      child: l10nApp(const DetailScreen(recordingId: 'r1')),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.text('Markdown'));
    await tester.pump();
    await tester.ensureVisible(find.text('Markdown teilen'));
    await tester.pump();

    await tester.tap(find.text('Markdown teilen'));
    await tester.pump();

    expect(find.byType(DetailScreen), findsOneWidget);
    expect(find.textContaining('fehlgeschlagen'), findsOneWidget);
  });
}
