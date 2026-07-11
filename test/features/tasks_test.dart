// Widget-Test für den Aufgaben-Tab (Phase 2) — nach Kategorie gruppiert:
// Übersicht (Kategorie-Liste) → Detail (Offen/Erledigt) → Edit-Sheet (Kat+Sub).

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/features/tasks/tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<void> _pump(WidgetTester tester, InMemoryJournalRepository repo) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: l10nApp(const TasksScreen()),
  ));
  await tester.pumpAndSettle();
}

Future<Category> _cat(InMemoryJournalRepository repo, String name) async =>
    (await repo.getCategories(userId: 'local')).value.firstWhere((c) => c.name == name);

void main() {
  testWidgets('Übersicht = Kategorie-Liste; Detail zeigt Aufgabe; Abhaken → Erledigt',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit = await _cat(repo, 'Arbeit');
    final now = DateTime(2026, 7, 5);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Bericht schreiben', done: false,
      categoryId: arbeit.id, createdAt: now, updatedAt: now,
    ));
    await _pump(tester, repo);

    // Übersicht: Karte „Arbeit", aber der Aufgabentext erst im Detail.
    expect(find.text('Arbeit'), findsOneWidget);
    expect(find.text('Bericht schreiben'), findsNothing);

    // Liste öffnen → Detail zeigt die Aufgabe.
    await tester.tap(find.text('Arbeit'));
    await tester.pumpAndSettle();
    expect(find.text('Bericht schreiben'), findsOneWidget);

    // Abhaken → raus aus „Offen", im „Erledigt"-Tab wieder da.
    await tester.tap(find.byKey(const ValueKey('toggle-t1')));
    await tester.pumpAndSettle();
    expect(find.text('Bericht schreiben'), findsNothing);
    await tester.tap(find.text('Erledigt (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Bericht schreiben'), findsOneWidget);
  });

  testWidgets('neue Aufgabe mit Kategorie über das Edit-Sheet', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    await _pump(tester, repo);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Neue Aufgabe'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Zahnarzt anrufen');
    await tester.tap(find.text('Gesundheit')); // Kategorie-Pill wählen
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    final saved = repo.tasks.singleWhere((t) => t.text == 'Zahnarzt anrufen');
    expect(saved.categoryId, (await _cat(repo, 'Gesundheit')).id);
    expect(saved.done, isFalse);
  });

  testWidgets('Aufgabe im Detail bearbeiten/löschen', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit = await _cat(repo, 'Arbeit');
    final now = DateTime(2026, 7, 5);
    await repo.saveTask(Task(
      id: 't1', userId: 'local', text: 'Einkaufen', done: false,
      categoryId: arbeit.id, createdAt: now, updatedAt: now,
    ));
    await _pump(tester, repo);

    await tester.tap(find.text('Arbeit'));
    await tester.pumpAndSettle();

    // Zeile antippen → Edit-Sheet → löschen (mit Bestätigung).
    await tester.tap(find.byKey(const ValueKey('edit-t1')));
    await tester.pumpAndSettle();
    expect(find.text('Aufgabe bearbeiten'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(repo.tasks, isEmpty);
  });
}
