import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

const markdownExportDirectoryName = 'disponere_markdown_exports';

typedef TemporaryDirectoryProvider = Future<Directory> Function();
typedef ShareInvoker = Future<void> Function(ShareParams params);

/// Teilt/exportiert den Markdown EINES Eintrags als `.md`-Datei über das System-
/// Teilen-Sheet (Android `ACTION_SEND`: Messenger, Notizen, „In Dateien
/// speichern", Drive …). Der Markdown-Text kommt aus `buildEntryMarkdown`.
typedef MarkdownSharer =
    Future<void> Function(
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
}) => shareMarkdownAsFileWith(
  markdown,
  fileName: fileName,
  subject: subject,
  temporaryDirectory: getTemporaryDirectory,
  share: SharePlus.instance.share,
);

/// Testbarer Kern des Exports. Der Nutzername wird nur als Anzeigename an das
/// Teilen-Sheet übergeben; der lokale Pfad ist immer eine unabhängige UUID.
Future<void> shareMarkdownAsFileWith(
  String markdown, {
  required String fileName,
  String? subject,
  required TemporaryDirectoryProvider temporaryDirectory,
  required ShareInvoker share,
}) async {
  final root = await temporaryDirectory();
  final exportDirectory = Directory(
    p.join(root.path, markdownExportDirectoryName),
  );
  await exportDirectory.create(recursive: true);
  final file = File(p.join(exportDirectory.path, '${const Uuid().v4()}.md'));
  try {
    await file.writeAsString(markdown, flush: true);
    await share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/markdown')],
        fileNameOverrides: [fileName],
        subject: subject,
      ),
    );
  } finally {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Startup-Sweep räumt einen bei hartem Abbruch verbliebenen Export auf.
    }
  }
}

/// Entfernt ausschließlich den app-eigenen Export-Unterordner. Fehler sind
/// best-effort und dürfen den Bootstrap nicht blockieren.
Future<void> cleanupStaleMarkdownExports({
  TemporaryDirectoryProvider temporaryDirectory = getTemporaryDirectory,
}) async {
  try {
    final root = await temporaryDirectory();
    final exportDirectory = Directory(
      p.join(root.path, markdownExportDirectoryName),
    );
    if (await exportDirectory.exists()) {
      await exportDirectory.delete(recursive: true);
    }
  } catch (_) {
    // Temp-Bereinigung ist nie startkritisch.
  }
}

/// Injizierbarer Seam fürs Teilen. Produktion nutzt [shareMarkdownAsFile];
/// Widget-Tests überschreiben den Provider mit einem Recorder — so ist die
/// Verdrahtung host-testbar, ohne den Plattform-Kanal des Teilen-Sheets.
final markdownShareProvider = Provider<MarkdownSharer>(
  (_) => shareMarkdownAsFile,
);
