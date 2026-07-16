// Widget-Tests für die Mehrfachauswahl im Journal: Langdruck startet den
// Auswahl-Modus, Tap toggelt, „Alle auswählen", Sammel-Löschen (mit
// Bestätigung, gegen ein In-Memory-Repo) und Sammel-Teilen (über einen
// injizierten Sharer statt des echten Plattform-Sheets).

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/journal/journal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<InMemoryJournalRepository> _seedRepo() async {
  final repo = InMemoryJournalRepository();
  await repo.seedDefaultCategories('local');
  final cats = (await repo.getCategories(userId: 'local')).value;
  final c1 = cats[0].id;
  final c2 = cats[1].id;
  Future<void> add(String id, DateTime dt, String cat, String bullet, String cleaned) async {
    await repo.saveRecording(Recording(
      id: id, userId: 'local', createdAt: dt, updatedAt: dt,
      rawTranscript: 'roh $id', cleanedText: cleaned,
      summary: [SummaryBullet(text: bullet, categoryId: cat)],
      status: ProcessingStatus.done, language: 'de',
    ));
    await repo.saveStatement(Statement(
      id: 's-$id', recordingId: id, userId: 'local', text: cleaned,
      categoryId: cat, subcategory: null, confidence: 0.9, userConfirmed: false,
      orderIndex: 0, createdAt: dt, updatedAt: dt,
    ));
  }

  await add('r1', DateTime(2026, 7, 4), c1, 'Erster-Bullet', 'erster Eintrag');
  await add('r2', DateTime(2026, 7, 3), c2, 'Zweiter-Bullet', 'zweiter Eintrag');
  await add('r3', DateTime(2026, 7, 2), c1, 'Dritter-Bullet', 'dritter Eintrag');
  return repo;
}

class _RecordingSharer {
  String? markdown;
  String? fileName;
  int calls = 0;
  Future<void> call(String md, {required String fileName, String? subject}) async {
    markdown = md;
    this.fileName = fileName;
    calls++;
  }
}

Future<void> _pump(WidgetTester tester, InMemoryJournalRepository repo,
    {_RecordingSharer? sharer}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      if (sharer != null) markdownShareProvider.overrideWithValue(sharer.call),
    ],
    child: l10nApp(const JournalScreen()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Langdruck startet Auswahl, Tap toggelt, Löschen entfernt',
      (tester) async {
    final repo = await _seedRepo();
    addTearDown(repo.dispose);
    await _pump(tester, repo);

    // Kein Auswahl-Modus zu Beginn.
    expect(find.text('Alle auswählen'), findsNothing);

    // Langdruck auf den ersten Eintrag → Auswahl-Modus, 1 gewählt.
    await tester.longPress(find.text('Erster-Bullet'));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsOneWidget);
    expect(find.text('Alle auswählen'), findsOneWidget);

    // Zweiten dazu antippen → 2 gewählt.
    await tester.tap(find.text('Zweiter-Bullet'));
    await tester.pumpAndSettle();
    expect(find.text('2 ausgewählt'), findsOneWidget);

    // Löschen → Bestätigungsdialog → bestätigen.
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();
    expect(find.text('2 Notizen löschen?'), findsOneWidget);
    // Der rote Bestätigen-Button trägt ebenfalls „Löschen" — den im Dialog nehmen.
    await tester.tap(find.descendant(
        of: find.byType(Dialog), matching: find.text('Löschen')));
    await tester.pumpAndSettle();

    // Beide gelöscht, Auswahl-Modus verlassen, dritter bleibt.
    expect(repo.recordings.map((r) => r.id).toSet(), {'r3'});
    expect(find.text('1 ausgewählt'), findsNothing);
    expect(find.text('Dritter-Bullet'), findsOneWidget);
  });

  testWidgets('Alle auswählen + Teilen exportiert alle sichtbaren Einträge',
      (tester) async {
    final repo = await _seedRepo();
    addTearDown(repo.dispose);
    final sharer = _RecordingSharer();
    await _pump(tester, repo, sharer: sharer);

    await tester.longPress(find.text('Erster-Bullet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alle auswählen'));
    await tester.pumpAndSettle();
    expect(find.text('3 ausgewählt'), findsOneWidget);

    await tester.tap(find.text('Teilen'));
    await tester.pumpAndSettle();

    expect(sharer.calls, 1);
    expect(sharer.fileName, endsWith('.md'));
    // Alle drei Einträge stecken im Markdown.
    expect(sharer.markdown, contains('erster Eintrag'));
    expect(sharer.markdown, contains('zweiter Eintrag'));
    expect(sharer.markdown, contains('dritter Eintrag'));
    // Nach dem Teilen ist der Auswahl-Modus verlassen.
    expect(find.text('3 ausgewählt'), findsNothing);
  });

  testWidgets('Abbrechen (X) verlässt den Auswahl-Modus', (tester) async {
    final repo = await _seedRepo();
    addTearDown(repo.dispose);
    await _pump(tester, repo);

    await tester.longPress(find.text('Erster-Bullet'));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsNothing);
    // Normale Kopfzeile wieder da.
    expect(find.text('Journal'), findsOneWidget);
  });
}
