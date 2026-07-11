// Widget-Tests für die interaktive Journal-Filterung: Kategorie-Chips, Suche
// (Text/Kategorie), Zeit-Filter (Jahr→Monat) und der Kein-Treffer-Zustand.
// Die Provider werden mit festen Testdaten überschrieben (kein echtes Repo/DB).

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/features/journal/journal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/l10n_app.dart';

const _cats = [
  Category(id: 'c1', userId: 'local', name: 'Gefühle', colorValue: 0xFFEC9AB8, description: '', sortOrder: 0),
  Category(id: 'c2', userId: 'local', name: 'Arbeit', colorValue: 0xFF6BA3D6, description: '', sortOrder: 1),
];

JournalEntry _entry(String id, DateTime dt, List<String> catIds,
    {required String bullet, required String cleaned}) {
  return JournalEntry(
    recording: Recording(
      id: id, userId: 'local', createdAt: dt, updatedAt: dt,
      rawTranscript: 'roh', cleanedText: cleaned,
      summary: [SummaryBullet(text: bullet, categoryId: catIds.isNotEmpty ? catIds.first : null)],
      status: ProcessingStatus.done,
    ),
    categoryIds: catIds,
  );
}

final _entries = [
  _entry('r1', DateTime(2026, 7, 4), ['c1'], bullet: 'Gefühls-Bullet', cleaned: 'nervös vor der Präsentation'),
  _entry('r2', DateTime(2026, 6, 18), ['c2'], bullet: 'Arbeits-Bullet', cleaned: 'Meeting im Büro'),
  _entry('r3', DateTime(2025, 12, 1), ['c1', 'c2'], bullet: 'Misch-Bullet', cleaned: 'gemischter Tag'),
];

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      journalEntriesProvider.overrideWith((ref) => Stream.value(_entries)),
      categoriesListProvider.overrideWith((ref) async => _cats),
    ],
    child: l10nApp(const JournalScreen()),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Kategorie-Chip filtert die Timeline', (tester) async {
    await _pump(tester);
    expect(find.text('Gefühls-Bullet'), findsOneWidget);
    expect(find.text('Arbeits-Bullet'), findsOneWidget);

    await tester.tap(find.widgetWithText(GestureDetector, 'Arbeit').first);
    await tester.pumpAndSettle();

    expect(find.text('Gefühls-Bullet'), findsNothing); // nur c1 → raus
    expect(find.text('Arbeits-Bullet'), findsOneWidget);
    expect(find.text('Misch-Bullet'), findsOneWidget); // hat auch c2
  });

  testWidgets('Suche filtert über den Text', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'büro');
    await tester.pumpAndSettle();

    expect(find.text('Arbeits-Bullet'), findsOneWidget);
    expect(find.text('Gefühls-Bullet'), findsNothing);
  });

  testWidgets('kein Treffer → Leerzustand + Zurücksetzen', (tester) async {
    await _pump(tester);
    await tester.enterText(find.byType(TextField), 'gibtsnicht');
    await tester.pumpAndSettle();

    expect(find.text('Keine Einträge gefunden'), findsOneWidget);
    await tester.tap(find.text('Filter zurücksetzen'));
    await tester.pumpAndSettle();
    expect(find.text('Gefühls-Bullet'), findsOneWidget);
  });

  testWidgets('Zeit-Filter: Jahr wählen → Monat eingrenzen', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('2026'));
    await tester.pumpAndSettle();
    expect(find.text('Misch-Bullet'), findsNothing); // 2025 raus
    expect(find.text('Jul'), findsOneWidget);
    expect(find.text('Jun'), findsOneWidget);

    await tester.tap(find.text('Jul'));
    await tester.pumpAndSettle();
    expect(find.text('Gefühls-Bullet'), findsOneWidget);
    expect(find.text('Arbeits-Bullet'), findsNothing); // Juni raus
  });
}
