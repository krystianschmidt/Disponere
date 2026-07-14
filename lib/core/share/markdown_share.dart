import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Teilt/exportiert den Markdown EINES Eintrags als `.md`-Datei über das System-
/// Teilen-Sheet (Android `ACTION_SEND`: Messenger, Notizen, „In Dateien
/// speichern", Drive …). Der Markdown-Text kommt aus `buildEntryMarkdown`.
typedef MarkdownSharer = Future<void> Function(
  String markdown, {
  required String fileName,
  String? subject,
});

/// Schreibt den Markdown in eine temporäre `.md`-Datei und öffnet das Teilen-Sheet.
/// Bewusst eine Datei (nicht nur Text): „Export" = eine `.md`, die der Nutzer
/// speichern/versenden kann; reines Kopieren gibt es daneben schon.
Future<void> shareMarkdownAsFile(
  String markdown, {
  required String fileName,
  String? subject,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File(p.join(dir.path, fileName));
  await file.writeAsString(markdown);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: 'text/markdown', name: fileName)],
    subject: subject,
  ));
}

/// Injizierbarer Seam fürs Teilen. Produktion nutzt [shareMarkdownAsFile];
/// Widget-Tests überschreiben den Provider mit einem Recorder — so ist die
/// Verdrahtung host-testbar, ohne den Plattform-Kanal des Teilen-Sheets.
final markdownShareProvider =
    Provider<MarkdownSharer>((_) => shareMarkdownAsFile);
