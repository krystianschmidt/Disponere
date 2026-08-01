// Contract-Tests für das In-Memory-Repository. Es erfüllt dasselbe Interface
// wie das echte PowerSync-Repo; diese Tests fixieren das erwartete Verhalten
// (Watch-Streams, Kategorie-Aggregation pro Eintrag, Korrektur, Seeding).

import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/test_data.dart';

Recording _rec(String id, {DateTime? at}) => Recording(
  id: id,
  userId: 'local',
  createdAt: at ?? DateTime(2026, 6, 28, 12),
  updatedAt: at ?? DateTime(2026, 6, 28, 12),
  rawTranscript: 'roh $id',
  status: ProcessingStatus.done,
);

Statement _stmt(String id, String recId, String catId) => Statement(
  id: id,
  recordingId: recId,
  userId: 'local',
  text: 'text $id',
  categoryId: catId,
  confidence: 0.2,
  userConfirmed: false,
  orderIndex: 0,
  createdAt: DateTime(2026, 6, 28, 12),
  updatedAt: DateTime(2026, 6, 28, 12),
);

void main() {
  late InMemoryJournalRepository repo;

  setUp(() => repo = InMemoryJournalRepository());
  tearDown(() => repo.dispose());

  test('saveRecording / getRecording roundtrip', () async {
    await repo.saveRecording(_rec('r1'));
    final res = await repo.getRecording('r1');
    expect(res.isOk, isTrue);
    expect(res.value.rawTranscript, 'roh r1');
  });

  test('getRecording auf Unbekanntes liefert Err', () async {
    expect((await repo.getRecording('nope')).isErr, isTrue);
  });

  test('watchRecordings emittiert initial und bei Änderung', () async {
    final emissions = <int>[];
    final sub = repo.watchRecordings(userId: 'local').listen((r) {
      emissions.add(r.length);
    });
    await Future<void>.delayed(Duration.zero); // initiale Emission (leer)
    await repo.saveRecording(_rec('r1'));
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    expect(emissions, [0, 1]);
  });

  test('watchJournalEntries aggregiert Kategorien je Aufnahme', () async {
    final beruf = categoryIdByName('Arbeit');
    final familie = categoryIdByName('Familie');
    await repo.saveRecording(_rec('r1'));
    await repo.saveStatement(_stmt('s1', 'r1', beruf));
    await repo.saveStatement(_stmt('s2', 'r1', familie));
    await repo.saveStatement(_stmt('s3', 'r1', beruf)); // Duplikat → distinct

    final entries = await repo.watchJournalEntries(userId: 'local').first;
    expect(entries, hasLength(1));
    expect(entries.single.categoryIds.toSet(), {beruf, familie});
  });

  test('updateStatementCategory ändert Kategorie + Bestätigung', () async {
    final beruf = categoryIdByName('Arbeit');
    final familie = categoryIdByName('Familie');
    await repo.saveStatement(_stmt('s1', 'r1', beruf));

    final res = await repo.updateStatementCategory(
      's1',
      familie,
      userConfirmed: true,
    );
    expect(res.isOk, isTrue);

    final stmt = repo.statementsFor('r1').single;
    expect(stmt.categoryId, familie);
    expect(stmt.userConfirmed, isTrue);
  });

  test('updateStatementCategory setzt und entfernt die Unterkategorie', () async {
    final beruf = categoryIdByName('Arbeit');
    final familie = categoryIdByName('Familie');
    await repo.saveStatement(_stmt('s1', 'r1', beruf));

    // Unterkategorie setzen.
    await repo.updateStatementCategory(
      's1',
      beruf,
      userConfirmed: true,
      subcategory: 'Hauptjob',
    );
    expect(repo.statementsFor('r1').single.subcategory, 'Hauptjob');

    // Kategoriewechsel ohne subcategory → alte (jetzt fremde) Unterkategorie fällt weg.
    await repo.updateStatementCategory('s1', familie, userConfirmed: true);
    final s = repo.statementsFor('r1').single;
    expect(s.categoryId, familie);
    expect(s.subcategory, isNull);
  });

  test('deleteStatement entfernt genau eine Zuordnung', () async {
    await repo.saveRecording(_rec('r1'));
    await repo.saveStatement(_stmt('s1', 'r1', 'cat-a'));
    await repo.saveStatement(_stmt('s2', 'r1', 'cat-b'));

    expect((await repo.deleteStatement('s1')).isOk, isTrue);
    expect(repo.statementsFor('r1').map((s) => s.id), ['s2']);
    // Unbekannte ID → Err (kein stilles Nichtstun).
    expect((await repo.deleteStatement('s1')).isErr, isTrue);
  });

  test('deleteRecording entfernt Recording + zugehörige Statements', () async {
    await repo.saveRecording(_rec('r1'));
    await repo.saveStatement(_stmt('s1', 'r1', categoryIdByName('Familie')));

    await repo.deleteRecording('r1');

    expect(repo.recordings, isEmpty);
    expect(repo.statementsFor('r1'), isEmpty);
  });

  test(
    'seedDefaultCategories legt 7 Kategorien an und ist idempotent',
    () async {
      await repo.seedDefaultCategories('local');
      final first = (await repo.getCategories(userId: 'local')).value;
      expect(first, hasLength(7));
      final firstIds = first.map((c) => c.id).toList();

      // Zweiter Seed: gleiche IDs (kein Verlust der Verknüpfungen).
      await repo.seedDefaultCategories('local');
      final second = (await repo.getCategories(userId: 'local')).value;
      expect(second.map((c) => c.id).toList(), firstIds);
    },
  );

  test(
    'seedDefaultCategories überschreibt Nutzer-Edits beim Neustart nicht',
    () async {
      await repo.seedDefaultCategories('local');
      final arbeit = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.name == 'Arbeit');
      // Nutzer benennt um + färbt neu.
      await repo.saveCategory(
        arbeit.copyWith(name: 'Job', colorValue: 0xFFCF6A5C),
      );

      // „Neustart": erneut seeden — darf den Edit NICHT überschreiben.
      await repo.seedDefaultCategories('local');
      final after = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.id == arbeit.id);
      expect(after.name, 'Job');
      expect(after.colorValue, 0xFFCF6A5C);
      expect((await repo.getCategories(userId: 'local')).value, hasLength(7));
    },
  );

  test(
    'seedDefaultCategories zieht veraltete Beschreibungen (Prototypen) nach',
    () async {
      // Beschreibungen sind App-Config (Classifier-Prototyp), im UI nicht
      // editierbar — Prototyp-Tuning im Code muss Bestands-Installationen
      // erreichen, sonst klassifiziert ein App-Update nie besser (2026-07-06).
      await repo.seedDefaultCategories('local');
      final arbeit = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.name == 'Arbeit');
      // Simuliert eine Alt-Installation: veralteter Prototyp + Nutzer-Rename.
      await repo.saveCategory(
        arbeit.copyWith(name: 'Job', description: 'alter Prototyp v1'),
      );

      // „App-Update + Neustart": erneut seeden.
      await repo.seedDefaultCategories('local');
      final after = (await repo.getCategories(
        userId: 'local',
      )).value.firstWhere((c) => c.id == arbeit.id);
      expect(
        after.description,
        arbeit.description,
        reason: 'Beschreibung muss auf den Code-Stand aktualisiert werden',
      );
      expect(after.name, 'Job', reason: 'Nutzer-Rename bleibt erhalten');
    },
  );

  test('injizierter Fehler liefert Err ohne zu speichern', () async {
    final failing = InMemoryJournalRepository(failMethods: {'saveRecording'});
    addTearDown(failing.dispose);
    expect((await failing.saveRecording(_rec('r1'))).isErr, isTrue);
    expect(failing.recordings, isEmpty);
  });

  test('deleteCategory hängt Statements auf die Ersatz-Kategorie um', () async {
    await repo.seedDefaultCategories('local');
    final cats = (await repo.getCategories(userId: 'local')).value;
    final arbeit = cats.firstWhere((c) => c.name == 'Arbeit');
    final alltag = cats.firstWhere((c) => c.name == 'Alltag');
    await repo.saveRecording(_rec('r1'));
    await repo.saveStatement(_stmt('s1', 'r1', arbeit.id));

    final res = await repo.deleteCategory(arbeit.id, reassignToId: alltag.id);
    expect(res.isOk, isTrue);

    final after = (await repo.getCategories(userId: 'local')).value;
    expect(after.any((c) => c.id == arbeit.id), isFalse); // Kategorie weg
    expect(after, hasLength(6));
    expect(repo.statements.single.categoryId, alltag.id); // Statement umgehängt
  });

  test('Tasks: speichern, abhaken, löschen', () async {
    final now = DateTime(2026, 7, 5);
    await repo.saveTask(_task('t1', 'Zahnarzt anrufen', now));
    await repo.saveTask(_task('t2', 'Einkaufen', now));
    expect(repo.tasks, hasLength(2));

    await repo.setTaskDone('t1', done: true);
    final watched = await repo.watchTasks(userId: 'local').first;
    expect(watched.firstWhere((t) => t.id == 't1').done, isTrue);
    expect(watched.firstWhere((t) => t.id == 't2').done, isFalse);

    await repo.deleteTask('t2');
    expect(repo.tasks.map((t) => t.id).toList(), ['t1']);
  });

  test('setTaskDone auf unbekannte Aufgabe liefert Err', () async {
    expect((await repo.setTaskDone('nope', done: true)).isErr, isTrue);
  });

  group('migrateLocalUserId (AP-0)', () {
    test('schreibt alle Tabellen von local auf die neue ID um', () async {
      const target = 'user-abc-123';
      await repo.seedDefaultCategories('local');
      final beruf = categoryIdByName('Arbeit');
      await repo.saveRecording(_rec('r1'));
      await repo.saveStatement(_stmt('s1', 'r1', beruf));
      await repo.saveTask(
        _task('t1', 'Zahnarzt anrufen', DateTime(2026, 7, 5)),
      );

      final res = await repo.migrateLocalUserId(to: target);
      expect(res.isOk, isTrue);

      // Unter der neuen ID vollständig da …
      expect((await repo.getCategories(userId: target)).value, hasLength(7));
      expect(await repo.watchRecordings(userId: target).first, hasLength(1));
      expect(await repo.watchStatements(userId: target).first, hasLength(1));
      expect(await repo.watchTasks(userId: target).first, hasLength(1));
      // … und unter 'local' nichts mehr.
      expect((await repo.getCategories(userId: 'local')).value, isEmpty);
      expect(await repo.watchRecordings(userId: 'local').first, isEmpty);
      expect(await repo.watchStatements(userId: 'local').first, isEmpty);
      expect(await repo.watchTasks(userId: 'local').first, isEmpty);
    });

    test('ist idempotent (2. Aufruf = No-op)', () async {
      const target = 'user-abc-123';
      await repo.seedDefaultCategories('local');
      await repo.migrateLocalUserId(to: target);
      final res = await repo.migrateLocalUserId(to: target);
      expect(res.isOk, isTrue);
      expect((await repo.getCategories(userId: target)).value, hasLength(7));
    });

    test('Ziel == local ist ein No-op (Default nicht überschrieben)', () async {
      await repo.seedDefaultCategories('local');
      final res = await repo.migrateLocalUserId(to: 'local');
      expect(res.isOk, isTrue);
      expect((await repo.getCategories(userId: 'local')).value, hasLength(7));
    });
  });

  test(
    'applyEntryEdit ersetzt Statements DIESER Aufnahme + wendet Tasks atomar '
    'an; fremde Aufnahmen bleiben unberührt',
    () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final now = DateTime(2026, 7, 23, 9);
      await repo.saveRecording(_rec('r1', at: now));
      await repo.saveStatement(_stmt('old0', 'r1', 'c'));
      await repo.saveStatement(_stmt('old1', 'r1', 'c'));
      await repo.saveStatement(_stmt('other', 'r2', 'c')); // andere Aufnahme
      await repo.saveTask(_task('keep', 'bleibt', now));
      await repo.saveTask(_task('gone', 'weg', now));

      final res = await repo.applyEntryEdit(
        recordingId: 'r1',
        statements: [_stmt('neu', 'r1', 'c')],
        recording: _rec('r1', at: now).copyWith(cleanedText: 'NEU'),
        newTasks: [_task('add', 'neue Aufgabe', now)],
        removedTaskIds: ['gone'],
      );
      expect(res.isOk, isTrue);
      // Statements von r1 komplett ersetzt; r2 unberührt.
      expect(repo.statementsFor('r1').map((s) => s.id), ['neu']);
      expect(repo.statementsFor('r2').map((s) => s.id), ['other']);
      // Recording aktualisiert.
      expect((await repo.getRecording('r1')).value.cleanedText, 'NEU');
      // Aufgaben: 'gone' gelöscht, 'keep' + 'add' da.
      expect(repo.tasks.map((t) => t.id).toSet(), {'keep', 'add'});
    },
  );

  test(
    'completeProcessing ersetzt Recording + Statements als ein Paket',
    () async {
      final now = DateTime(2026, 8, 1, 10);
      await repo.saveRecording(_rec('r1', at: now));
      await repo.saveStatement(_stmt('old', 'r1', 'c'));
      await repo.saveStatement(_stmt('other', 'r2', 'c'));

      final ready = _rec(
        'r1',
        at: now,
      ).copyWith(cleanedText: 'fertig', status: ProcessingStatus.ready);
      final result = await repo.completeProcessing(
        recording: ready,
        statements: [_stmt('new', 'r1', 'c')],
      );

      expect(result.isOk, isTrue);
      expect(repo.callCount('completeProcessing'), 1);
      expect(repo.statementsFor('r1').map((s) => s.id), ['new']);
      expect(repo.statementsFor('r2').map((s) => s.id), ['other']);
      expect(
        (await repo.getRecording('r1')).value.status,
        ProcessingStatus.ready,
      );
    },
  );

  test(
    'completeProcessing-Fehler rollt das gestagte Paket vollständig zurück',
    () async {
      final failing = InMemoryJournalRepository(
        failMethods: {'completeProcessingAfterStatements'},
      );
      addTearDown(failing.dispose);
      final old = _rec('r1');
      await failing.saveRecording(old);
      await failing.saveStatement(_stmt('old', 'r1', 'c'));

      final result = await failing.completeProcessing(
        recording: old.copyWith(
          cleanedText: 'darf nicht erscheinen',
          status: ProcessingStatus.ready,
        ),
        statements: [_stmt('new', 'r1', 'c')],
      );

      expect(result.isErr, isTrue);
      expect(failing.callCount('completeProcessing'), 1);
      expect(failing.statementsFor('r1').map((s) => s.id), ['old']);
      expect((await failing.getRecording('r1')).value.cleanedText, isNull);
    },
  );
}

Task _task(String id, String text, DateTime now) => Task(
  id: id,
  userId: 'local',
  text: text,
  done: false,
  createdAt: now,
  updatedAt: now,
);
