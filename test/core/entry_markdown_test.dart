// Unit-Test für den Markdown-Export EINES Eintrags (rein textuell, host-testbar).

import 'package:disponere/core/text/entry_markdown.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:flutter_test/flutter_test.dart';

const _arbeit = Category(id: 'c1', userId: 'local', name: 'Arbeit', colorValue: 0xFF6BA3D6, description: '', sortOrder: 0);

Recording _rec({
  List<SummaryBullet> summary = const [],
  String? cleaned = 'Ich war heute im Büro.',
  String raw = 'roh text',
}) =>
    Recording(
      id: 'r1', userId: 'local',
      createdAt: DateTime(2026, 7, 5, 9, 41), updatedAt: DateTime(2026, 7, 5, 9, 41),
      rawTranscript: raw, cleanedText: cleaned, summary: summary,
      status: ProcessingStatus.done,
    );

void main() {
  test('baut Frontmatter, Überschriften, Bullets und Fließtext', () {
    final md = buildEntryMarkdown(
      recording: _rec(summary: const [
        SummaryBullet(text: 'Im Büro gewesen', categoryId: 'c1'),
        SummaryBullet(text: 'Chef gesprochen', categoryId: 'c1'),
      ]),
      categories: const [_arbeit],
    );

    expect(md, contains('Datum: 5. Juli 2026, 09:41 Uhr'));
    expect(md, contains('Kategorien: Arbeit'));
    expect(md, contains('# Eintrag'));
    expect(md, contains('## Zusammenfassung'));
    expect(md, contains('- Im Büro gewesen'));
    expect(md, contains('- Chef gesprochen'));
    expect(md, contains('## Bereinigt'));
    expect(md, contains('Ich war heute im Büro.'));
  });

  test('ohne Zusammenfassung keine Zusammenfassungs-Überschrift', () {
    final md = buildEntryMarkdown(recording: _rec(), categories: const [_arbeit]);
    expect(md, isNot(contains('## Zusammenfassung')));
    expect(md, contains('## Bereinigt'));
  });

  test('ohne Kategorien keine Kategorien-Zeile; Fallback auf Rohtext', () {
    final md = buildEntryMarkdown(
      recording: _rec(cleaned: null, raw: 'Nur der Rohtext.'),
      categories: const [],
    );
    expect(md, isNot(contains('Kategorien:')));
    expect(md, contains('Nur der Rohtext.'));
  });
}
