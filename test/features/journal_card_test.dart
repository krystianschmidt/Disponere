// Widget-Tests für die neu gestaltete Journal-Karte (Design-Mockup): farbige
// Kategorie-Namen mit „·", Bullet-Zusammenfassung statt Text-Preview, Fallback
// auf den bereinigten Text, wenn keine Zusammenfassung existiert.

import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/features/journal/journal_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/l10n_app.dart';

final _cats = [
  const Category(id: 'c1', userId: 'local', name: 'Gefühle', colorValue: 0xFFEC9AB8, description: '', sortOrder: 0),
  const Category(id: 'c2', userId: 'local', name: 'Arbeit', colorValue: 0xFF6BA3D6, description: '', sortOrder: 1),
];
final _catMap = {for (final c in _cats) c.id: c};

JournalEntry _entry({
  List<SummaryBullet> summary = const [],
  String cleaned = 'Bereinigter Text.',
  String? title,
}) {
  final now = DateTime(2026, 7, 4, 9, 41);
  return JournalEntry(
    recording: Recording(
      id: 'r1',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'Rohtext.',
      cleanedText: cleaned,
      summary: summary,
      status: ProcessingStatus.done,
      title: title,
    ),
    categoryIds: const ['c1', 'c2'],
  );
}

Future<void> _pump(WidgetTester tester, JournalEntry entry) => tester.pumpWidget(
      l10nApp(Scaffold(body: JournalEntryCard(entry: entry, catMap: _catMap))),
    );

bool _richContains(String needle) =>
    find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains(needle)).evaluate().isNotEmpty;

void main() {
  testWidgets('zeigt Kategorie-Namen (mit ·) und Bullet-Zusammenfassung', (tester) async {
    await _pump(tester, _entry(summary: const [
      SummaryBullet(text: 'Vor der Präsentation nervös', categoryId: 'c1'),
      SummaryBullet(text: 'Café-Schicht anrufen', categoryId: 'c2'),
    ]));

    // Kategorie-Namen liegen als farbige Spans in einer RichText-Zeile.
    expect(_richContains('Gefühle'), isTrue);
    expect(_richContains('Arbeit'), isTrue);
    expect(_richContains('·'), isTrue);

    // Bullets sind einzelne Text-Widgets.
    expect(find.text('Vor der Präsentation nervös'), findsOneWidget);
    expect(find.text('Café-Schicht anrufen'), findsOneWidget);

    // Karten-Datum endet auf den Tag.
    expect(find.textContaining('· 4.'), findsOneWidget);
  });

  testWidgets('ohne Zusammenfassung → Fallback auf bereinigten Text', (tester) async {
    await _pump(tester, _entry(summary: const [], cleaned: 'Nur ein bereinigter Satz.'));
    expect(find.text('Nur ein bereinigter Satz.'), findsOneWidget);
  });

  testWidgets('Titel erscheint als eigene Zeile; ohne Titel keine Zeile', (tester) async {
    await _pump(tester, _entry(title: 'Präsentation überstanden'));
    expect(find.text('Präsentation überstanden'), findsOneWidget);

    await _pump(tester, _entry());
    expect(find.text('Präsentation überstanden'), findsNothing);
  });

  testWidgets('höchstens drei Bullets werden gezeigt', (tester) async {
    await _pump(tester, _entry(summary: const [
      SummaryBullet(text: 'Punkt eins', categoryId: 'c1'),
      SummaryBullet(text: 'Punkt zwei', categoryId: 'c1'),
      SummaryBullet(text: 'Punkt drei', categoryId: 'c2'),
      SummaryBullet(text: 'Punkt vier', categoryId: 'c2'),
    ]));
    expect(find.text('Punkt eins'), findsOneWidget);
    expect(find.text('Punkt drei'), findsOneWidget);
    expect(find.text('Punkt vier'), findsNothing);
  });
}
