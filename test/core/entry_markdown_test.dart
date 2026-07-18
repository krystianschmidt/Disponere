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
  String? title,
}) =>
    Recording(
      id: 'r1', userId: 'local',
      createdAt: DateTime(2026, 7, 5, 9, 41), updatedAt: DateTime(2026, 7, 5, 9, 41),
      rawTranscript: raw, cleanedText: cleaned, summary: summary,
      status: ProcessingStatus.done, title: title,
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

  test('Titel ersetzt die generische „# Eintrag"-Überschrift', () {
    final md = buildEntryMarkdown(
      recording: _rec(title: 'Im Büro gewesen'),
      categories: const [_arbeit],
    );
    expect(md, contains('# Im Büro gewesen'));
    expect(md, isNot(contains('# Eintrag')));
  });

  test('leerer/whitespace-Titel fällt auf „# Eintrag" zurück', () {
    final md = buildEntryMarkdown(
      recording: _rec(title: '   '),
      categories: const [_arbeit],
    );
    expect(md, contains('# Eintrag'));
  });

  group('entryExportFileName', () {
    test('mit Titel: Datum + Slug', () {
      expect(entryExportFileName(_rec(title: 'Angst vor der Präsentation!')),
          'disponere-2026-07-05-angst-vor-der-praesentation.md');
    });

    test('ohne Titel: nur Datum (bisheriges Format)', () {
      expect(entryExportFileName(_rec()), 'disponere-2026-07-05.md');
    });

    test('Slug wird auf 40 Zeichen gekürzt, ohne Trenner am Ende', () {
      final name = entryExportFileName(
          _rec(title: 'Ein sehr langer Titel der definitiv gekuerzt werden muss'));
      final slug = name.replaceFirst('disponere-2026-07-05-', '')
          .replaceFirst('.md', '');
      expect(slug.length, lessThanOrEqualTo(40));
      expect(slug, isNot(endsWith('-')));
    });
  });
}
