// Aufgaben in der Detail-/Bearbeiten-Ansicht:
//  - View-Modus: eine Aufgabe der Notiz unterstreicht ihren sourceText im
//    Fließtext (End-to-End über das gerenderte SelectableText.rich).
//  - Bearbeiten: „+ Aufgabe" öffnet das Kategorie-Menü und schaltet in den
//    Aufgaben-Modus (Hinweiszeile erscheint). Das Wisch-Markieren + die
//    Sprechblasen-Interaktion sind gestenlastig → am Gerät geprüft.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<(InMemoryJournalRepository, Category)> _setup(
  WidgetTester tester, {
  Task? task,
}) async {
  final repo = InMemoryJournalRepository();
  addTearDown(repo.dispose);
  await repo.seedDefaultCategories('local');
  final arbeit = (await repo.getCategories(userId: 'local')).value
      .firstWhere((c) => c.name == 'Arbeit');
  final now = DateTime(2026, 7, 4, 9);
  await repo.saveRecording(Recording(
    id: 'r1', userId: 'local', createdAt: now, updatedAt: now,
    rawTranscript: 'roh',
    cleanedText: 'Heute war ich im Büro. Danach war ich noch joggen.',
    status: ProcessingStatus.done,
  ));
  await repo.saveStatement(Statement(
    id: 's1', recordingId: 'r1', userId: 'local',
    text: 'Heute war ich im Büro.',
    categoryId: arbeit.id, confidence: 0.5, userConfirmed: false,
    orderIndex: 0, createdAt: now, updatedAt: now,
  ));
  if (task != null) await repo.saveTask(task);

  await tester.pumpWidget(ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: l10nApp(const DetailScreen(recordingId: 'r1')),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
  return (repo, arbeit);
}

bool _spanHasUnderline(InlineSpan s) {
  if (s is TextSpan) {
    if (s.style?.decoration == TextDecoration.underline) return true;
    for (final ch in s.children ?? const <InlineSpan>[]) {
      if (_spanHasUnderline(ch)) return true;
    }
  }
  return false;
}

void main() {
  testWidgets('View-Modus: Aufgabe unterstreicht ihren sourceText im Fließtext',
      (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    // Kategorie wird erst im Setup bekannt → Task nachträglich mit ihr speichern.
    final (repo, arbeit) = await _setup(tester);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'joggen gehen', done: false,
      recordingId: 'r1', categoryId: arbeit.id,
      sourceText: 'Danach war ich noch joggen.',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump(); // tasksProvider-Stream aktualisiert die Ansicht
    await tester.pump(const Duration(milliseconds: 30));

    final st = tester.widget<SelectableText>(find.byType(SelectableText).first);
    expect(st.textSpan, isNotNull);
    expect(_spanHasUnderline(st.textSpan!), isTrue,
        reason: 'Der sourceText der Aufgabe sollte unterstrichen sein');
  });

  testWidgets('Bearbeiten: „+ Aufgabe" öffnet Kategorie-Menü → Aufgaben-Modus',
      (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // „+ Aufgabe"-Chip ist da; Aufgaben-Hinweis noch nicht.
    expect(find.text('Aufgabe'), findsOneWidget);
    expect(find.textContaining('Text markieren für Aufgabe'), findsNothing);

    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // Bottom-Sheet öffnen
    // Kurzes Kategorie-Menü erscheint.
    expect(find.text('Aufgabe – Kategorie'), findsOneWidget);

    // Kategorie wählen → Aufgaben-Modus aktiv (Hinweiszeile erscheint).
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // Sheet schließen
    expect(find.textContaining('Text markieren für Aufgabe'), findsOneWidget);
  });

  testWidgets('Bearbeiten: Wort markieren → ✓ → „Fertig" speichert Task + Statement',
      (tester) async {
    final (repo, arbeit) = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last); // Kategorie im Menü
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Erstes Wort in der Auswahl-Ansicht antippen → wählt ein (zusammenhängendes) Wort.
    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    // ✓-Sprechblase → bestätigen.
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    // „Fertig" → Commit.
    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Genau eine neue Aufgabe (Text = markierter Bereich, mit sourceText-Anker
    // + Kategorie); Q1: die Stelle ist auch als Kategorie-Statement da.
    final tasks = repo.tasks.where((t) => t.recordingId == 'r1').toList();
    expect(tasks, hasLength(1));
    expect(tasks.single.sourceText, isNotNull);
    expect(tasks.single.sourceText, tasks.single.text);
    expect(tasks.single.categoryId, arbeit.id);
    expect(repo.statements.where((s) => s.recordingId == 'r1'), isNotEmpty);
  });

  testWidgets('REGRESSION: Text VOR der Aufgabe ändern verschiebt ihren '
      'sourceText nicht (Wort-Marks werden mit-remappt)', (tester) async {
    final (repo, _) = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Erstes Wort („Heute") als Aufgabe wählen → ✓.
    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    // Zurück im Textfeld: vorne ein Wort ergänzen → alle Wort-Indizes +1.
    await tester.enterText(find.byType(TextField),
        'Notiz: Heute war ich im Büro. Danach war ich noch joggen.');
    await tester.pump();
    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Ohne Remap wäre der Anker „Notiz:" (falsches, verschobenes Wort).
    final task = repo.tasks.firstWhere((t) => t.recordingId == 'r1');
    expect(task.sourceText, 'Heute');
  });
}
