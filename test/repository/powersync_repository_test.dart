// Smoke-Test des ECHTEN PowerSync-Repos gegen eine unverschlüsselte Test-DB.
//
// Hängt davon ab, dass die native sqlite3-Lib im Host-`flutter test` ladbar ist.
// Ist sie es nicht (häufig auf Windows-Host), wird der Test SAUBER ÜBERSPRUNGEN
// statt rot — die Repo-Logik ist parallel vollständig über das In-Memory-Repo
// abgedeckt, und auf dem Gerät läuft das echte Repo im App-Flow.
//
// Verschlüsselung ist hier bewusst aus (siehe test/support/test_database.dart).

import 'package:disponere/data/repository/powersync_journal_repository.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/core/result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync/powersync.dart';

import '../support/test_database.dart';

void main() {
  test(
    'PowerSync-Repo: Recording + Statement Roundtrip (unverschlüsselt)',
    () async {
      // Native DB ggf. nicht ladbar → Test überspringen, nicht scheitern.
      final ({PowerSyncDatabase db, Future<void> Function() cleanup})? opened =
          await _tryOpen();
      if (opened == null) {
        markTestSkipped(
          'PowerSync native sqlite im Host-Test nicht verfügbar.',
        );
        return;
      }
      addTearDown(opened.cleanup);

      final repo = PowerSyncJournalRepository(opened.db);
      await repo.seedDefaultCategories('local');

      final cats = (await repo.getCategories(userId: 'local')).value;
      expect(cats, hasLength(7));
      final beruf = cats.firstWhere((c) => c.name == 'Arbeit').id;

      final now = DateTime(2026, 6, 28, 12);
      await repo.saveRecording(
        Recording(
          id: 'r1',
          userId: 'local',
          createdAt: now,
          updatedAt: now,
          rawTranscript: 'roh',
          cleanedText: 'sauber',
          status: ProcessingStatus.done,
          title: 'Stress im Büro',
          titleConfirmed: true,
        ),
      );
      await repo.saveStatement(
        Statement(
          id: 's1',
          recordingId: 'r1',
          userId: 'local',
          text: 'Büro Stress',
          categoryId: beruf,
          subcategory: 'Hauptjob',
          confidence: 0.4,
          userConfirmed: false,
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Unterkategorie übersteht den Roundtrip (Schema-Spalte + Mapper).
      final stmts = (await repo.getStatementsForRecording('r1')).value;
      expect(stmts.single.subcategory, 'Hauptjob');

      // Titel + title_confirmed überstehen den Roundtrip (Schema-Spalten + Mapper).
      final rec = (await repo.getRecording('r1')).value;
      expect(rec.title, 'Stress im Büro');
      expect(rec.titleConfirmed, isTrue);

      final entries = await repo.watchJournalEntries(userId: 'local').first;
      expect(entries, hasLength(1));
      expect(entries.single.recording.rawTranscript, 'roh');
      expect(entries.single.recording.title, 'Stress im Büro');
      expect(entries.single.categoryIds, [beruf]);
      expect(entries.single.subcategories, ['Hauptjob']);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'PowerSync-Repo: neue Kategorie mit Unterkategorien (JSON) roundtrip',
    () async {
      final opened = await _tryOpen();
      if (opened == null) {
        markTestSkipped(
          'PowerSync native sqlite im Host-Test nicht verfügbar.',
        );
        return;
      }
      addTearDown(opened.cleanup);

      final repo = PowerSyncJournalRepository(opened.db);

      // Defaults zuerst seeden (seed-once) → deren Unterkategorien sind leer,
      // nicht null (Alt-Zeilen-Fall wird vom Mapper abgedeckt).
      await repo.seedDefaultCategories('local');
      final arbeit = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.name == 'Arbeit');
      expect(arbeit.subcategories, isEmpty);

      // Neue Nutzer-Kategorie: leere description, Unterkategorien gesetzt.
      final saveRes = await repo.saveCategory(
        const Category(
          id: 'c-neu',
          userId: 'local',
          name: 'Reisen',
          colorValue: 0xFF6F9BC4,
          description: '',
          sortOrder: 99,
          subcategories: ['Urlaub', 'Geschäftsreise'],
        ),
      );
      expect(
        saveRes.isOk,
        isTrue,
        reason: 'saveCategory: ${saveRes.isErr ? saveRes.error : ''}',
      );

      // JSON-Unterkategorien überstehen den Roundtrip (Schema-Spalte + Mapper).
      final loaded = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.id == 'c-neu');
      expect(loaded.name, 'Reisen');
      expect(loaded.description, '');
      expect(loaded.subcategories, ['Urlaub', 'Geschäftsreise']);
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'PowerSync-Repo: migrateLocalUserId schreibt alle Tabellen um (AP-0)',
    () async {
      final opened = await _tryOpen();
      if (opened == null) {
        markTestSkipped(
          'PowerSync native sqlite im Host-Test nicht verfügbar.',
        );
        return;
      }
      addTearDown(opened.cleanup);

      final repo = PowerSyncJournalRepository(opened.db);
      const target = 'user-abc-123';
      final now = DateTime(2026, 7, 13, 10);

      await repo.seedDefaultCategories('local');
      final beruf = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.name == 'Arbeit').id;
      await repo.saveRecording(
        Recording(
          id: 'r1',
          userId: 'local',
          createdAt: now,
          updatedAt: now,
          rawTranscript: 'roh',
          status: ProcessingStatus.done,
        ),
      );
      await repo.saveStatement(
        Statement(
          id: 's1',
          recordingId: 'r1',
          userId: 'local',
          text: 'Büro',
          categoryId: beruf,
          confidence: 0.4,
          userConfirmed: false,
          orderIndex: 0,
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.saveTask(
        Task(
          id: 't1',
          userId: 'local',
          text: 'Zahnarzt anrufen',
          done: false,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final res = await repo.migrateLocalUserId(to: target);
      expect(res.isOk, isTrue, reason: '${res.isErr ? res.error : ''}');

      // Alles unter der neuen ID …
      expect((await repo.getCategories(userId: target)).value, hasLength(7));
      expect(await repo.watchRecordings(userId: target).first, hasLength(1));
      expect(await repo.watchStatements(userId: target).first, hasLength(1));
      expect(await repo.watchTasks(userId: target).first, hasLength(1));
      // … nichts mehr unter 'local'.
      expect((await repo.getCategories(userId: 'local')).value, isEmpty);
      expect(await repo.watchRecordings(userId: 'local').first, isEmpty);

      // Idempotent: 2. Aufruf ändert nichts.
      expect((await repo.migrateLocalUserId(to: target)).isOk, isTrue);
      expect((await repo.getCategories(userId: target)).value, hasLength(7));
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test(
    'PowerSync-Repo: applyEntryEdit ersetzt Statements + wendet Tasks atomar an',
    () async {
      final opened = await _tryOpen();
      if (opened == null) {
        markTestSkipped(
          'PowerSync native sqlite im Host-Test nicht verfügbar.',
        );
        return;
      }
      addTearDown(opened.cleanup);

      final repo = PowerSyncJournalRepository(opened.db);
      await repo.seedDefaultCategories('local');
      final beruf = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.name == 'Arbeit').id;
      final now = DateTime(2026, 7, 23, 9);

      await repo.saveRecording(
        Recording(
          id: 'r1',
          userId: 'local',
          createdAt: now,
          updatedAt: now,
          rawTranscript: 'roh',
          cleanedText: 'alt',
          status: ProcessingStatus.done,
        ),
      );
      // Zwei alte Statements + zwei alte Aufgaben.
      for (final i in [0, 1]) {
        await repo.saveStatement(
          Statement(
            id: 'old-$i',
            recordingId: 'r1',
            userId: 'local',
            text: 'alt $i',
            categoryId: beruf,
            confidence: 0.4,
            userConfirmed: false,
            orderIndex: i,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      await repo.saveTask(
        Task(
          id: 'keep',
          userId: 'local',
          text: 'bleibt',
          done: false,
          recordingId: 'r1',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await repo.saveTask(
        Task(
          id: 'gone',
          userId: 'local',
          text: 'weg',
          done: false,
          recordingId: 'r1',
          createdAt: now,
          updatedAt: now,
        ),
      );

      final res = await repo.applyEntryEdit(
        recordingId: 'r1',
        statements: [
          Statement(
            id: 'neu',
            recordingId: 'r1',
            userId: 'local',
            text: 'neu',
            categoryId: beruf,
            confidence: 1,
            userConfirmed: true,
            orderIndex: 0,
            createdAt: now,
            updatedAt: now,
          ),
        ],
        recording: Recording(
          id: 'r1',
          userId: 'local',
          createdAt: now,
          updatedAt: now,
          rawTranscript: 'roh',
          cleanedText: 'NEU',
          status: ProcessingStatus.done,
        ),
        newTasks: [
          Task(
            id: 'add',
            userId: 'local',
            text: 'neue Aufgabe',
            done: false,
            recordingId: 'r1',
            sourceText: 'neu',
            createdAt: now,
            updatedAt: now,
          ),
        ],
        removedTaskIds: ['gone'],
      );
      expect(res.isOk, isTrue, reason: '${res.isErr ? res.error : ''}');

      // Statements komplett ersetzt (alte weg, nur die neue da).
      final stmts = (await repo.getStatementsForRecording('r1')).value;
      expect(stmts.map((s) => s.id), ['neu']);
      // Recording aktualisiert.
      expect((await repo.getRecording('r1')).value.cleanedText, 'NEU');
      // Aufgaben: 'gone' gelöscht, 'keep' + 'add' da.
      final taskIds = (await repo.watchTasks(userId: 'local').first)
          .map((t) => t.id)
          .toSet();
      expect(taskIds, {'keep', 'add'});
    },
    timeout: const Timeout(Duration(seconds: 30)),
  );

  test('PowerSync-Repo: completeProcessing ersetzt das Paket atomar und rollt '
      'bei Recording-Fehler zurück', () async {
    final opened = await _tryOpen();
    if (opened == null) {
      markTestSkipped('PowerSync native sqlite im Host-Test nicht verfügbar.');
      return;
    }
    addTearDown(opened.cleanup);
    final repo = PowerSyncJournalRepository(opened.db);
    await repo.seedDefaultCategories('local');
    final categoryId = (await repo.getCategories(
      userId: 'local',
    )).value.first.id;
    final now = DateTime(2026, 8, 1, 10);
    Recording recording(String cleaned, ProcessingStatus status) => Recording(
      id: 'r-atomic',
      userId: 'local',
      createdAt: now,
      updatedAt: now,
      rawTranscript: 'roh',
      cleanedText: cleaned,
      status: status,
    );
    Statement statement(String id, String text) => Statement(
      id: id,
      recordingId: 'r-atomic',
      userId: 'local',
      text: text,
      categoryId: categoryId,
      confidence: 1,
      userConfirmed: false,
      orderIndex: 0,
      createdAt: now,
      updatedAt: now,
    );

    await repo.saveRecording(recording('alt', ProcessingStatus.cleaning));
    await repo.saveStatement(statement('old', 'alt'));
    final ok = await repo.completeProcessing(
      recording: recording('neu', ProcessingStatus.ready),
      statements: [statement('new', 'neu')],
    );
    expect(ok.isOk, isTrue);
    expect(
      (await repo.getStatementsForRecording('r-atomic')).value.map((s) => s.id),
      ['new'],
    );

    await opened.db.execute(
      "CREATE TRIGGER fail_atomic_recording INSTEAD OF INSERT ON recordings "
      "WHEN NEW.id = 'r-atomic' BEGIN SELECT RAISE(ABORT, 'injected'); END",
    );
    final failed = await repo.completeProcessing(
      recording: recording('darf nicht erscheinen', ProcessingStatus.ready),
      statements: [statement('rolled-back', 'darf nicht erscheinen')],
    );
    expect(failed.isErr, isTrue);
    expect((await repo.getRecording('r-atomic')).value.cleanedText, 'neu');
    expect(
      (await repo.getStatementsForRecording('r-atomic')).value.map((s) => s.id),
      ['new'],
    );
    await opened.db.execute('DROP TRIGGER fail_atomic_recording');
  }, timeout: const Timeout(Duration(seconds: 30)));
}

/// Versucht, die Test-DB zu öffnen; liefert null bei jedem Fehler.
Future<({PowerSyncDatabase db, Future<void> Function() cleanup})?>
_tryOpen() async {
  try {
    final r = await openUnencryptedTestDatabase();
    return (db: r.db, cleanup: r.cleanup);
  } catch (_) {
    return null;
  }
}
