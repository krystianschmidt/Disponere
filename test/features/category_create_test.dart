// Widget-Test: neue Kategorie anlegen + Unterkategorien (Phase 2, Mockup).
// EditCategoryScreen ohne `category` = Anlege-Modus.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

void main() {
  testWidgets('Anlege-Modus: Titel „Neue Kategorie", kein Löschen', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(const EditCategoryScreen()),
    ));
    await tester.pump();

    expect(find.text('Neue Kategorie'), findsOneWidget);
    expect(find.text('Kategorie löschen'), findsNothing);
  });

  testWidgets('neue Kategorie + Unterkategorie speichert über das Repository',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(const EditCategoryScreen()),
    ));
    await tester.pump();

    // Name (erstes TextField).
    await tester.enterText(find.byType(TextField).first, 'Reisen');
    await tester.pump();

    // Unterkategorie hinzufügen → Feld erscheint → ausfüllen.
    await tester.tap(find.text('Unterkategorie hinzufügen'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).last, 'Urlaub');
    await tester.pump();

    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();

    final cats = (await repo.getCategories(userId: 'local')).value;
    final reisen = cats.firstWhere((c) => c.name == 'Reisen');
    expect(reisen.subcategories, ['Urlaub']);
    expect(reisen.description, ''); // Prototyp wird abgeleitet, nicht gesetzt
    expect(reisen.userId, 'local');
    // ans Ende sortiert (nach den 7 Defaults 0..6).
    expect(reisen.sortOrder, greaterThan(6));
  });

  testWidgets('leere Unterkategorie-Felder werden nicht gespeichert', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(const EditCategoryScreen()),
    ));
    await tester.pump();

    await tester.enterText(find.byType(TextField).first, 'Hobbys');
    await tester.pump();
    // Zwei leere Sub-Felder hinzufügen, aber nicht ausfüllen.
    await tester.tap(find.text('Unterkategorie hinzufügen'));
    await tester.pump();
    await tester.tap(find.text('Unterkategorie hinzufügen'));
    await tester.pump();

    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();

    final reisen = (await repo.getCategories(userId: 'local')).value
        .firstWhere((c) => c.name == 'Hobbys');
    expect(reisen.subcategories, isEmpty);
  });
}
