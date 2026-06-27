// Widget-Test: der Journal-Unterkategorie-Filter erscheint bei gewählter
// Kategorie (mit Unterkategorien) und grenzt die Timeline ein.

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/journal/journal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';

void main() {
  testWidgets('Unterkategorie-Chips erscheinen und filtern die Timeline',
      (tester) async {
    final repo = InMemoryJournalRepository();
    addTearDown(repo.dispose);
    await repo.seedDefaultCategories('local');
    final arbeit =
        (await repo.getCategories(userId: 'local')).value.firstWhere((c) => c.name == 'Arbeit');
    // Kategorie „Arbeit" bekommt zwei Unterkategorien.
    await repo.saveCategory(arbeit.copyWith(subcategories: ['Hauptjob', 'Nebenjob']));

    final now = DateTime(2026, 7, 5);
    Future<void> entry(String id, String bullet, String sub) async {
      await repo.saveRecording(Recording(
        id: id, userId: 'local', createdAt: now, updatedAt: now,
        rawTranscript: 'x', cleanedText: 'x',
        summary: [SummaryBullet(text: bullet, categoryId: arbeit.id)],
        status: ProcessingStatus.done,
      ));
      await repo.saveStatement(Statement(
        id: '$id-s', recordingId: id, userId: 'local', text: 'Büro',
        categoryId: arbeit.id, subcategory: sub, confidence: 1, userConfirmed: true,
        orderIndex: 0, createdAt: now, updatedAt: now,
      ));
    }

    await entry('r1', 'Alpha Punkt', 'Hauptjob');
    await entry('r2', 'Beta Punkt', 'Nebenjob');

    await tester.pumpWidget(ProviderScope(
      overrides: [repositoryProvider.overrideWithValue(repo)],
      child: const MaterialApp(home: JournalScreen()),
    ));
    await tester.pumpAndSettle();

    // Beide Einträge sichtbar, noch keine Unterkategorie-Chips.
    expect(find.text('Alpha Punkt'), findsOneWidget);
    expect(find.text('Beta Punkt'), findsOneWidget);
    expect(find.text('› Hauptjob'), findsNothing);

    // Kategorie „Arbeit" wählen (der Filter-Chip steht vor der Karten-Beschriftung).
    await tester.tap(find.text('Arbeit').first);
    await tester.pumpAndSettle();
    expect(find.text('› Hauptjob'), findsOneWidget);
    expect(find.text('› Nebenjob'), findsOneWidget);

    // „› Hauptjob" filtern → nur r1 bleibt.
    await tester.tap(find.text('› Hauptjob'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha Punkt'), findsOneWidget);
    expect(find.text('Beta Punkt'), findsNothing);
  });
}
