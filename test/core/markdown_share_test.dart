import 'dart:io';

import 'package:disponere/core/share/markdown_share.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'disponere-markdown-share-',
    );
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('Export nutzt UUID-Pfad und löscht die Datei nach dem Teilen', () async {
    String? sharedPath;
    String? sharedName;

    await shareMarkdownAsFileWith(
      '# Inhalt',
      fileName: 'Meine Notiz.md',
      subject: 'Betreff',
      temporaryDirectory: () async => temporaryRoot,
      share: (params) async {
        final sharedFile = params.files!.single;
        sharedPath = sharedFile.path;
        sharedName = params.fileNameOverrides!.single;
        expect(await File(sharedFile.path).readAsString(), '# Inhalt');
        expect(params.subject, 'Betreff');
      },
    );

    expect(sharedName, 'Meine Notiz.md');
    expect(
      p.dirname(sharedPath!),
      p.join(temporaryRoot.path, markdownExportDirectoryName),
    );
    expect(p.basename(sharedPath!), isNot('Meine Notiz.md'));
    expect(p.extension(sharedPath!), '.md');
    expect(await File(sharedPath!).exists(), isFalse);
  });

  test('gleiche Anzeigenamen erzeugen unterschiedliche lokale Pfade', () async {
    final sharedPaths = <String>[];

    for (var index = 0; index < 2; index++) {
      await shareMarkdownAsFileWith(
        'Inhalt $index',
        fileName: 'Gleicher Name.md',
        temporaryDirectory: () async => temporaryRoot,
        share: (params) async => sharedPaths.add(params.files!.single.path),
      );
    }

    expect(sharedPaths.toSet(), hasLength(2));
  });

  test('Share-Fehler wird weitergereicht und löscht die Exportdatei', () async {
    String? sharedPath;

    await expectLater(
      shareMarkdownAsFileWith(
        'Inhalt',
        fileName: r'..\fremd.md',
        temporaryDirectory: () async => temporaryRoot,
        share: (params) async {
          sharedPath = params.files!.single.path;
          throw StateError('Share nicht verfügbar');
        },
      ),
      throwsA(isA<StateError>()),
    );

    expect(
      p.dirname(sharedPath!),
      p.join(temporaryRoot.path, markdownExportDirectoryName),
    );
    expect(await File(sharedPath!).exists(), isFalse);
  });

  test('Startup-Sweep entfernt nur den app-eigenen Exportordner', () async {
    final exportDirectory = Directory(
      p.join(temporaryRoot.path, markdownExportDirectoryName),
    );
    await exportDirectory.create();
    await File(p.join(exportDirectory.path, 'stale.md')).writeAsString('alt');
    final sibling = File(p.join(temporaryRoot.path, 'fremd.tmp'));
    await sibling.writeAsString('behalten');

    await cleanupStaleMarkdownExports(
      temporaryDirectory: () async => temporaryRoot,
    );

    expect(await exportDirectory.exists(), isFalse);
    expect(await sibling.readAsString(), 'behalten');
  });
}
