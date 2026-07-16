// Widget-Test für den Aufgaben-Tab (Phase 2) — nach Kategorie gruppiert:
// Übersicht (Kategorie-Liste) → Detail (Offen/Erledigt) → Edit-Sheet (Kat+Sub).

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/features/tasks/tasks_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<void> _pump(WidgetTester tester, InMemoryJournalRepository repo,
    {String? userId}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      if (userId != null) currentUserIdProvider.overrideWithValue(userId),
    ],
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

  // REGRESSION (Geräte-Befund 2026-07-16): Neue Aufgaben wurden mit dem harten
  // Phase-1-Platzhalter `userId: 'local'` gespeichert, während die Liste seit
  // AP-0 auf die stabile User-ID filtert → am Gerät war das Anlegen scheinbar
  // wirkungslos (Aufgabe gespeichert, aber nie sichtbar). Die alten Tests haben
  // das NICHT gefangen, weil `currentUserIdProvider` im Test auf 'local'
  // defaultet — deshalb hier explizit eine echte (nicht-'local') ID.
  testWidgets('REGRESSION: neue Aufgabe bekommt die echte User-ID und erscheint '
      'in der Liste (nicht das harte "local")', (tester) async {
    const realUserId = '3f9a1c2e-0000-4000-8000-abcdefabcdef';
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories(realUserId);
    await _pump(tester, repo, userId: realUserId);

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Zahnarzt anrufen');
    await tester.tap(find.text('Gesundheit'));
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    // Unter der ECHTEN User-ID gespeichert …
    final saved = repo.tasks.singleWhere((t) => t.text == 'Zahnarzt anrufen');
    expect(saved.userId, realUserId);
    // … und damit in der (nach User-ID gefilterten) Übersicht sichtbar.
    expect(find.text('Gesundheit'), findsOneWidget);
    await tester.tap(find.text('Gesundheit'));
    await tester.pumpAndSettle();
    expect(find.text('Zahnarzt anrufen'), findsOneWidget);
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
