import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/recording.dart';

/// Baut den Markdown-Quelltext EINES Eintrags — deterministisch aus den bereits
/// vorhandenen Daten (Datum, Kategorien, extraktiv/LLM-verdichtete Stichpunkte,
/// bereinigter Fließtext). Rein textuell und damit host-testbar; die Detail-
/// Ansicht rendert daraus die „Ansicht" und zeigt/kopiert den „Quelltext".
///
/// Bewusst KEIN externer Markdown-Parser: Wir erzeugen den Text selbst, die
/// Struktur ist einfach (Frontmatter, `#`/`##`, `-`, Absatz) — ein winziger
/// zeilenweiser Renderer reicht (siehe detail_screen `_MarkdownView`).
String buildEntryMarkdown({
  required Recording recording,
  required List<Category> categories,
}) {
  const months = [
    'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
    'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'
  ];
  final dt = recording.createdAt;
  final date = '${dt.day}. ${months[dt.month - 1]} ${dt.year}';
  final time =
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  final catNames = categories.map((c) => c.name).join(', ');

  final b = StringBuffer()
    ..writeln('---')
    ..writeln('Datum: $date, $time Uhr');
  if (catNames.isNotEmpty) b.writeln('Kategorien: $catNames');
  b
    ..writeln('---')
    ..writeln()
    ..writeln('# Eintrag')
    ..writeln();

  if (recording.summary.isNotEmpty) {
    b.writeln('## Zusammenfassung');
    for (final s in recording.summary) {
      b.writeln('- ${s.text}');
    }
    b.writeln();
  }

  final clean = (recording.cleanedText ?? recording.rawTranscript).trim();
  if (clean.isNotEmpty) {
    b
      ..writeln('## Bereinigt')
      ..writeln(clean);
  }

  return b.toString().trimRight();
}
