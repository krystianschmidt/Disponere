// Widget-Test für den Kategorie-Editor (Phase 2): Name ändern → über das
// Repository gespeichert; die description (Classifier-Prototyp) bleibt.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/settings/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

void main() {
  testWidgets('Kategorie umbenennen speichert über das Repository', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit = (await repo.getCategories(userId: 'local')).value
        .firstWhere((c) => c.name == 'Arbeit');

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(EditCategoryScreen(category: arbeit)),
    ));
    await tester.pump();

    expect(find.text('Kategorie bearbeiten'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Job');
    await tester.pump();
    await tester.tap(find.text('Speichern'));
    await tester.pump();
    await tester.pump();

    final updated = (await repo.getCategories(userId: 'local')).value
        .firstWhere((c) => c.id == arbeit.id);
    expect(updated.name, 'Job');
    expect(updated.colorValue, arbeit.colorValue); // Farbe unverändert (nicht getippt)
    expect(updated.description, arbeit.description); // Prototyp bleibt
  });

  testWidgets('Kategorie löschen (mit Bestätigung) hängt Statements um', (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final cats = (await repo.getCategories(userId: 'local')).value;
    final arbeit = cats.firstWhere((c) => c.name == 'Arbeit');
    final alltag = cats.firstWhere((c) => c.name == 'Alltag');
    final now = DateTime(2026, 7, 5);
    await repo.saveRecording(Recording(
      id: 'r1', userId: 'local', createdAt: now, updatedAt: now,
      rawTranscript: 'roh', status: ProcessingStatus.done,
    ));
    await repo.saveStatement(Statement(
      id: 's1', recordingId: 'r1', userId: 'local', text: 'im Büro',
      categoryId: arbeit.id, confidence: 0.5, userConfirmed: false,
      orderIndex: 0, createdAt: now, updatedAt: now,
    ));

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: l10nApp(EditCategoryScreen(category: arbeit)),
    ));
    await tester.pump();

    await tester.tap(find.text('Kategorie löschen'));
    await tester.pumpAndSettle();
    expect(find.text('„Arbeit" löschen?'), findsOneWidget);
    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    final after = (await repo.getCategories(userId: 'local')).value;
    expect(after.any((c) => c.id == arbeit.id), isFalse);
    expect(repo.statements.single.categoryId, alltag.id);
  });
}
