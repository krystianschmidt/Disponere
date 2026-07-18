import 'package:disponere/core/l10n/date_text.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/recording.dart';

/// Beschriftungen des Markdown-Exports. Default = Deutsch (Quellsprache) —
/// so bleiben die bestehenden Host-Tests unverändert gültig; die Detail-Ansicht
/// übergibt die lokalisierten Labels aus den ARB-Texten.
class EntryMarkdownLabels {
  const EntryMarkdownLabels({
    this.date = 'Datum',
    this.categories = 'Kategorien',
    this.entry = 'Eintrag',
    this.summary = 'Zusammenfassung',
    this.cleaned = 'Bereinigt',
    this.timeSuffix = ' Uhr',
  });

  final String date;
  final String categories;
  final String entry;
  final String summary;
  final String cleaned;

  /// Deutsch hängt „ Uhr" an die Zeit; andere Sprachen lassen das leer.
  final String timeSuffix;
}

/// Baut den Markdown-Quelltext EINES Eintrags — deterministisch aus den bereits
/// vorhandenen Daten (Datum, Kategorien, extraktiv/LLM-verdichtete Stichpunkte,
/// bereinigter Fließtext). Rein textuell und damit host-testbar; die Detail-
/// Ansicht rendert daraus die „Ansicht" und zeigt/kopiert den „Quelltext".
///
/// Bewusst KEIN externer Markdown-Parser: Wir erzeugen den Text selbst, die
/// Struktur ist einfach (Frontmatter, `#`/`##`, `-`, Absatz) — ein winziger
/// zeilenweiser Renderer reicht (siehe detail_screen `_MarkdownView`).
///
/// [language] steuert den Monatsnamen (date_text); [labels] die Überschriften.
String buildEntryMarkdown({
  required Recording recording,
  required List<Category> categories,
  EntryMarkdownLabels labels = const EntryMarkdownLabels(),
  String language = 'de',
}) {
  final dt = recording.createdAt;
  final date = '${dt.day}. ${monthLong(dt, language)} ${dt.year}';
  final time = timeHm(dt, language);
  final catNames = categories.map((c) => c.name).join(', ');

  // Überschrift: der (LLM-generierte bzw. nutzer-editierte) Titel des Eintrags;
  // ohne Titel das generische lokalisierte Label (bisheriges Verhalten).
  final title = recording.title?.trim();
  final heading = (title != null && title.isNotEmpty) ? title : labels.entry;

  final b = StringBuffer()
    ..writeln('---')
    ..writeln('${labels.date}: $date, $time${labels.timeSuffix}');
  if (catNames.isNotEmpty) b.writeln('${labels.categories}: $catNames');
  b
    ..writeln('---')
    ..writeln()
    ..writeln('# $heading')
    ..writeln();

  if (recording.summary.isNotEmpty) {
    b.writeln('## ${labels.summary}');
    for (final s in recording.summary) {
      b.writeln('- ${s.text}');
    }
    b.writeln();
  }

  final clean = (recording.cleanedText ?? recording.rawTranscript).trim();
  if (clean.isNotEmpty) {
    b
      ..writeln('## ${labels.cleaned}')
      ..writeln(clean);
  }

  return b.toString().trimRight();
}

/// Dateiname des Einzel-Exports: `disponere-<datum>[-<slug>].md` — der Slug
/// kommt aus dem Titel (nur a-z0-9 und '-', max 40 Zeichen; Diakritika werden
/// grob auf ASCII reduziert). Ohne (verwertbaren) Titel bleibt das bisherige
/// Datums-Format. Rein textuell → host-testbar.
String entryExportFileName(Recording recording) {
  final date = recording.createdAt.toIso8601String().split('T').first;
  final slug = _slugify(recording.title ?? '');
  return slug.isEmpty ? 'disponere-$date.md' : 'disponere-$date-$slug.md';
}

String _slugify(String s) {
  var t = s.toLowerCase();
  // Häufige Diakritika der 6 App-Sprachen → ASCII (best-effort; alles
  // Unbekannte fällt gleich unter [^a-z0-9]).
  const map = {
    'ä': 'ae', 'ö': 'oe', 'ü': 'ue', 'ß': 'ss',
    'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'å': 'a',
    'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
    'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
    'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o',
    'ú': 'u', 'ù': 'u', 'û': 'u', 'ñ': 'n', 'ç': 'c', 'œ': 'oe',
  };
  map.forEach((from, to) => t = t.replaceAll(from, to));
  t = t
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'-{2,}'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (t.length > 40) {
    t = t.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
  }
  return t;
}
