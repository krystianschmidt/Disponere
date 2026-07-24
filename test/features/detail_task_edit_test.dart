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

    // „+ Aufgabe"-Chip ist da; Auswahl-Fläche noch nicht.
    expect(find.text('Aufgabe'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-select-text')), findsNothing);

    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // Bottom-Sheet öffnen
    // Kurzes Kategorie-Menü erscheint.
    expect(find.text('Aufgabe – Kategorie'), findsOneWidget);

    // Kategorie wählen → Aufgaben-Modus aktiv: Auswahl-Fläche + Hinweiszeile
    // (die frühere „… für Aufgabe in <Kategorie>"-Zeile ist ersetzt durch den
    // pulsierenden Chip).
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400)); // Sheet schließen
    expect(find.byKey(const ValueKey('task-select-text')), findsOneWidget);
    expect(find.textContaining('um daraus eine Aufgabe'), findsOneWidget);
  });

  testWidgets('Aufgaben-Auswahl: dasselbe Wort nochmal antippen hebt sie auf '
      '(letztes Wort blieb sonst hängen)', (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byIcon(Icons.check_rounded), findsOneWidget, reason: 'ausgewählt');

    // Nochmal auf dasselbe Wort → Auswahl weg, Modus bleibt an.
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    expect(find.byKey(const ValueKey('task-select-text')), findsOneWidget,
        reason: 'Aufgaben-Modus bleibt aktiv');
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

  testWidgets('Bearbeiten: bestehende Aufgabe antippen → ✕-Sprechblase → '
      '„Fertig" löscht sie', (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    final (repo, arbeit) = await _setup(tester);
    // Anker = das ERSTE Wort, damit der Tap oben links sicher darauf landet.
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Heute', done: false,
      recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last); // Kategorie im Menü
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Auf die bestehende Aufgabe tippen → ✕-Sprechblase (KEINE neue Auswahl).
    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('remove-task-bubble')), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNothing,
        reason: 'kein Setzen-Haken — die Stelle ist schon eine Aufgabe');

    await tester.tap(find.byKey(const ValueKey('remove-task-bubble')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.tasks.where((t) => t.id == 't1'), isEmpty);
  });

  testWidgets('LÖSCH-MODUS: Sheet → „Aufgabe entfernen" → antippen → ✕ löscht, '
      'Modus bleibt an', (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    final (repo, arbeit) = await _setup(tester);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Heute', done: false,
      recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe')); // Chip → Sheet
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Aufgabe entfernen')); // Aktion rechts oben
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Lösch-Modus: eigene Hinweiszeile, Auswahl-Fläche da.
    expect(find.textContaining('um sie zu entfernen'), findsOneWidget);
    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.byKey(const ValueKey('remove-task-bubble')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('remove-task-bubble')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    // Modus bleibt an (man will oft mehrere löschen).
    expect(find.textContaining('um sie zu entfernen'), findsOneWidget);

    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.tasks.where((t) => t.id == 't1'), isEmpty);
  });

  // Die ✕-Sprechblase muss sich per erneutem Antippen wieder schließen — in
  // BEIDEN Modi. Vorher unmöglich: onPanDown (Fingerauflegen) räumte den
  // Schlüssel weg, bevor onTapUp umschalten konnte.
  for (final deleteMode in [false, true]) {
    testWidgets(
        'REGRESSION ✕-Sprechblase schließt beim erneuten Antippen '
        '(${deleteMode ? "Lösch-Modus" : "beim Hinzufügen"})', (tester) async {
      final now = DateTime(2026, 7, 4, 9);
      final (repo, arbeit) = await _setup(tester);
      await repo.saveTask(Task(
        id: 't1', userId: 'local', text: 'Heute', done: false,
        recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
        createdAt: now, updatedAt: now,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));

      await tester.tap(find.text('Bearbeiten'));
      await tester.pump();
      await tester.tap(find.text('Aufgabe'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(deleteMode
          ? find.text('Aufgabe entfernen')
          : find.text('Arbeit').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
      final onTask = rect.topLeft + const Offset(10, 12);

      await tester.tapAt(onTask);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byKey(const ValueKey('remove-task-bubble')), findsOneWidget);

      await tester.tapAt(onTask); // nochmal dieselbe Aufgabe
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));
      expect(find.byKey(const ValueKey('remove-task-bubble')), findsNothing,
          reason: 'Sprechblase geschlossen');
      // Nicht versehentlich gelöscht.
      expect(repo.tasks.where((t) => t.id == 't1'), hasLength(1));
    });
  }

  testWidgets('RANDFALL: Aufgabe im Lösch-Modus entfernt, dann „Zurück" → '
      'die Aufgabe bleibt (Verwerfen darf NICHTS löschen)', (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    final (repo, arbeit) = await _setup(tester);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Heute', done: false,
      recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Aufgabe entfernen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('remove-task-bubble')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    // Zurück → Rückfrage → Verwerfen.
    await tester.tap(find.text('Journal'));
    await tester.pump();
    await tester.tap(find.text('Verwerfen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.tasks.where((t) => t.id == 't1'), hasLength(1),
        reason: 'nicht gespeichert = nicht gelöscht');
  });

  testWidgets('RANDFALL: neue Aufgabe gesetzt, dann „Zurück" → nichts angelegt',
      (tester) async {
    final (repo, _) = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final rect = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    await tester.tapAt(rect.topLeft + const Offset(10, 12));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Journal'));
    await tester.pump();
    await tester.tap(find.text('Verwerfen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(repo.tasks.where((t) => t.recordingId == 'r1'), isEmpty);
  });

  testWidgets('RANDFALL: Tab-Wechsel beendet den Lösch-Modus', (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Aufgabe entfernen'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('um sie zu entfernen'), findsOneWidget);

    await tester.tap(find.text('Zusammenfassung'));
    await tester.pump();
    await tester.tap(find.text('Bereinigt'));
    await tester.pump();
    expect(find.textContaining('um sie zu entfernen'), findsNothing,
        reason: 'nicht in einen unsichtbaren Modus zurückkehren');
  });

  testWidgets('SPERRE: Pinsel über eine Aufgaben-Stelle wird abgelehnt (Hinweis)',
      (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    final (repo, arbeit) = await _setup(tester);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Heute', done: false,
      recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    // „Freizeit" als Pinsel wählen und über das Aufgaben-Wort streichen.
    await tester.tap(find.text('Arbeit')); // Tag = Pinsel an
    await tester.pump();
    final rect = tester.getRect(find.byKey(const ValueKey('word-mark-text')));
    await tester.tapAt(rect.topLeft + const Offset(6, 10));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    expect(find.textContaining('gehört zu einer Aufgabe'), findsOneWidget);
  });

  testWidgets('SPERRE: Tag-× mit Aufgabe an der Kategorie wird abgelehnt (Hinweis)',
      (tester) async {
    final now = DateTime(2026, 7, 4, 9);
    final (repo, arbeit) = await _setup(tester);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Heute', done: false,
      recordingId: 'r1', categoryId: arbeit.id, sourceText: 'Heute',
      createdAt: now, updatedAt: now,
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('remove-tag-${arbeit.id}')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));

    expect(find.textContaining('hat eine Aufgabe im Text'), findsOneWidget);
    expect(find.text('Arbeit'), findsOneWidget, reason: 'Tag bleibt stehen');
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
