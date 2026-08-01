import 'dart:convert';

import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:powersync/powersync.dart';
import 'package:uuid/uuid.dart';

/// Gebundenes `execute` — entweder von `_db` (Auto-Transaktion) oder von einem
/// Transaktions-`tx`. So brauchen die geteilten Row-Writer den sqlite_async-
/// Kontexttyp (`SqliteWriteContext`, nur transitiv verfügbar) nicht zu importieren.
typedef _Exec = Future<Object?> Function(String sql, [List<Object?> params]);

// ignore_for_file: avoid_catches_without_on_clauses
class PowerSyncJournalRepository implements JournalRepository {
  const PowerSyncJournalRepository(this._db);

  final PowerSyncDatabase _db;
  static const _uuid = Uuid();

  // ── Row-Writer (geteilt) ────────────────────────────────────────────────────
  // EINE Quelle für das INSERT je Tabelle, damit save*() UND applyEntryEdit()
  // (Transaktion) dieselbe Spaltenliste nutzen — kein Auseinanderdriften bei
  // Schema-Änderungen. [exec] ist `_db.execute` (Auto-Transaktion) oder `tx.execute`.
  Future<void> _writeRecordingRow(_Exec exec, Recording r) => exec(
    'INSERT OR REPLACE INTO recordings '
    '(id, user_id, created_at, updated_at, audio_path, raw_transcript, '
    'cleaned_text, summary, status, language, title, title_confirmed) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      r.id,
      r.userId,
      r.createdAt.toIso8601String(),
      r.updatedAt.toIso8601String(),
      r.audioPath,
      r.rawTranscript,
      r.cleanedText,
      jsonEncode(r.summary.map((b) => b.toJson()).toList()),
      r.status.name,
      r.language,
      r.title,
      r.titleConfirmed ? 1 : 0,
    ],
  );

  Future<void> _writeStatementRow(_Exec exec, Statement s) => exec(
    'INSERT OR REPLACE INTO statements '
    '(id, recording_id, user_id, text, category_id, subcategory, confidence, '
    'user_confirmed, order_index, created_at, updated_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      s.id,
      s.recordingId,
      s.userId,
      s.text,
      s.categoryId,
      s.subcategory,
      s.confidence,
      s.userConfirmed ? 1 : 0,
      s.orderIndex,
      s.createdAt.toIso8601String(),
      s.updatedAt.toIso8601String(),
    ],
  );

  Future<void> _writeTaskRow(_Exec exec, Task t) => exec(
    'INSERT OR REPLACE INTO tasks '
    '(id, user_id, text, done, recording_id, category_id, subcategory, source_text, created_at, updated_at) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      t.id,
      t.userId,
      t.text,
      t.done ? 1 : 0,
      t.recordingId,
      t.categoryId,
      t.subcategory,
      t.sourceText,
      t.createdAt.toIso8601String(),
      t.updatedAt.toIso8601String(),
    ],
  );

  @override
  Future<Result<void>> saveRecording(Recording r) async {
    try {
      await _writeRecordingRow(_db.execute, r);
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<Recording>> getRecording(String id) async {
    try {
      final rows = await _db.getAll('SELECT * FROM recordings WHERE id = ?', [
        id,
      ]);
      if (rows.isEmpty) return Err(StateError('Recording $id not found'));
      return Ok(_recordingFromRow(rows.first));
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Stream<List<Recording>> watchRecordings({String? userId}) => _db
      .watch(
        'SELECT * FROM recordings${userId != null ? ' WHERE user_id = ?' : ''} ORDER BY created_at DESC',
        parameters: userId != null ? [userId] : [],
      )
      .map((r) => r.map(_recordingFromRow).toList());

  @override
  Stream<List<JournalEntry>> watchJournalEntries({String? userId}) {
    // Eine Aufnahme = ein Eintrag. group_concat sammelt die Kategorien ihrer
    // klassifizierten Phrasen für die farbigen Punkte. Re-emittet bei Änderung
    // an recordings ODER statements (PowerSync verfolgt beide Tabellen).
    final where = userId != null ? ' WHERE r.user_id = ?' : '';
    final sql =
        'SELECT r.*, '
        '(SELECT group_concat(DISTINCT s.category_id) FROM statements s '
        'WHERE s.recording_id = r.id) AS category_ids, '
        // TODO(bug): ERREICHBARER FEHLER, kein bloß aufgeschobener Ausbau —
        //   Unterkategorie-Namen werden per Komma zusammengefasst und app-seitig
        //   an ',' gesplittet. Nennt ein Nutzer eine Unterkategorie „Haus, Garten",
        //   zerfällt sie hier in zwei falsche Einträge. Der Kategorie-Editor
        //   verbietet das Komma NICHT.
        //   SQLite erlaubt bei group_concat(DISTINCT …) keinen eigenen Trenner;
        //   Auswege: Aggregat über eine Join-Query ODER Komma im Editor sperren
        //   (Letzteres braucht eine l10n-Fehlermeldung → eigener Change, deshalb
        //   im Aufräum-Schnitt `.89` bewusst NICHT mitgebaut).
        '(SELECT group_concat(DISTINCT s.subcategory) FROM statements s '
        'WHERE s.recording_id = r.id AND s.subcategory IS NOT NULL) AS subcats '
        'FROM recordings r$where ORDER BY r.created_at DESC';
    return _db
        .watch(sql, parameters: userId != null ? [userId] : [])
        .map(
          (rows) => rows.map((row) {
            final ids =
                (row['category_ids'] as String?)?.split(',') ?? const [];
            final subs = (row['subcats'] as String?)?.split(',') ?? const [];
            return JournalEntry(
              recording: _recordingFromRow(row),
              categoryIds: ids.where((s) => s.isNotEmpty).toList(),
              subcategories: subs.where((s) => s.isNotEmpty).toList(),
            );
          }).toList(),
        );
  }

  @override
  Future<Result<void>> saveStatement(Statement s) async {
    try {
      await _writeStatementRow(_db.execute, s);
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<List<Statement>>> getStatementsForRecording(
    String recordingId,
  ) async {
    try {
      final rows = await _db.getAll(
        'SELECT * FROM statements WHERE recording_id = ? ORDER BY order_index',
        [recordingId],
      );
      return Ok(rows.map(_statementFromRow).toList());
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> completeProcessing({
    required Recording recording,
    required List<Statement> statements,
  }) async {
    try {
      await _db.writeTransaction((tx) async {
        await tx.execute('DELETE FROM statements WHERE recording_id = ?', [
          recording.id,
        ]);
        for (final statement in statements) {
          await _writeStatementRow(tx.execute, statement);
        }
        await _writeRecordingRow(tx.execute, recording);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  }) async {
    try {
      // Kategoriewechsel setzt die Unterkategorie neu (null = ohne) — die alte
      // gehörte zur alten Kategorie und wäre sonst inkonsistent.
      await _db.execute(
        'UPDATE statements SET category_id = ?, subcategory = ?, user_confirmed = ?, updated_at = ? WHERE id = ?',
        [
          categoryId,
          subcategory,
          userConfirmed ? 1 : 0,
          DateTime.now().toIso8601String(),
          statementId,
        ],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Stream<List<Statement>> watchStatements({
    String? categoryId,
    String? userId,
  }) {
    final where = [
      if (categoryId != null) 'category_id = ?',
      if (userId != null) 'user_id = ?',
    ];
    final params = [?categoryId, ?userId];
    final sql =
        'SELECT * FROM statements'
        '${where.isNotEmpty ? ' WHERE ${where.join(' AND ')}' : ''}'
        ' ORDER BY created_at DESC, order_index';
    return _db
        .watch(sql, parameters: params)
        .map((r) => r.map(_statementFromRow).toList());
  }

  @override
  Future<Result<void>> deleteStatement(String id) async {
    try {
      await _db.execute('DELETE FROM statements WHERE id = ?', [id]);
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> deleteRecording(String id) async {
    try {
      // Atomar: ein Abbruch zwischen den beiden Writes würde sonst verwaiste
      // Statements (ohne Recording) hinterlassen.
      await _db.writeTransaction((tx) async {
        await tx.execute('DELETE FROM statements WHERE recording_id = ?', [id]);
        await tx.execute('DELETE FROM recordings WHERE id = ?', [id]);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> saveCategory(Category c) async {
    try {
      await _db.execute(
        'INSERT OR REPLACE INTO categories '
        '(id, user_id, name, color_value, description, sort_order, subcategories, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          c.id,
          c.userId,
          c.name,
          c.colorValue,
          c.description,
          c.sortOrder,
          jsonEncode(c.subcategories),
          DateTime.now().toIso8601String(),
        ],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<List<Category>>> getCategories({String? userId}) async {
    try {
      final rows = await _db.getAll(
        'SELECT * FROM categories${userId != null ? ' WHERE user_id = ?' : ''} ORDER BY sort_order',
        userId != null ? [userId] : [],
      );
      return Ok(rows.map(_categoryFromRow).toList());
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> seedDefaultCategories(
    String userId, {
    String language = 'de',
    List<DefaultCategorySeed>? defaults,
  }) async {
    try {
      // Defaults in der SEED-Sprache (Aufrufer übergibt die persistierte
      // Seed-Sprache — NIE die aktuelle Einstellung, s. Interface-Doku).
      // Übergibt der Aufrufer eine Liste, gilt DIESE: der E2EE-Decorator reicht
      // hier bereits chiffrierte Namen durch (s. Interface-Doku). Die
      // `description` ist auch dann Klartext — der Refresh unten vergleicht sie.
      final cats = defaults ?? defaultCategoriesFor(language);
      // Nur beim ERSTEN Start seeden: sind schon Kategorien da, nichts anfassen —
      // sonst würde der Nutzer-Edit (Name/Farbe im Bearbeiten-Screen) bei jedem
      // Start überschrieben. Idempotent (2. Aufruf = No-op).
      final existing = await _db.getAll(
        'SELECT id FROM categories WHERE user_id = ? LIMIT 1',
        [userId],
      );
      if (existing.isNotEmpty) {
        // Beschreibungen (= Classifier-Prototypen) sind in Phase 1 App-Config
        // und im UI NICHT editierbar → beim Start auf den aktuellen Code-Stand
        // ziehen. Ohne diesen Refresh erreicht Prototyp-Tuning Bestands-
        // Installationen nie (seed-once; Geräte-Befund 2026-07-06). Nutzer-Edits
        // (Name/Farbe) bleiben unangetastet; Zuordnung über die stabile
        // sort_order der Defaults (0..6); gelöschte Defaults bleiben gelöscht.
        for (var i = 0; i < cats.length; i++) {
          await _db.execute(
            'UPDATE categories SET description = ?, updated_at = ? '
            'WHERE user_id = ? AND sort_order = ? AND description != ?',
            [
              cats[i].description,
              DateTime.now().toIso8601String(),
              userId,
              i,
              cats[i].description,
            ],
          );
        }
        return const Ok(null);
      }

      // Atomar: bräche das Seeding nach z.B. 3 von 7 Kategorien ab, sähe der
      // nächste Start „schon Kategorien da" (seed-once) und die restlichen
      // Kategorien würden NIE angelegt.
      await _db.writeTransaction((tx) async {
        for (var i = 0; i < cats.length; i++) {
          final cat = cats[i];
          await tx.execute(
            'INSERT OR REPLACE INTO categories '
            '(id, user_id, name, color_value, description, sort_order, subcategories, updated_at) '
            'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
            [
              _uuid.v4(),
              userId,
              cat.name,
              cat.color,
              cat.description,
              i,
              '[]',
              DateTime.now().toIso8601String(),
            ],
          );
        }
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> deleteCategory(
    String id, {
    required String reassignToId,
  }) async {
    try {
      // Atomar: Umhängen + Löschen gehören zusammen — sonst könnten Statements
      // kurzzeitig (oder nach Abbruch dauerhaft) auf eine gelöschte Kategorie zeigen.
      await _db.writeTransaction((tx) async {
        final ts = DateTime.now().toIso8601String();
        await tx.execute(
          'UPDATE statements SET category_id = ?, subcategory = NULL, updated_at = ? WHERE category_id = ?',
          [reassignToId, ts, id],
        );
        // Aufgaben der gelöschten Kategorie → „Ohne Kategorie" (kein Datenverlust;
        // sie referenzieren sonst eine tote Kategorie-ID).
        await tx.execute(
          'UPDATE tasks SET category_id = NULL, subcategory = NULL, updated_at = ? WHERE category_id = ?',
          [ts, id],
        );
        await tx.execute('DELETE FROM categories WHERE id = ?', [id]);
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> migrateLocalUserId({required String to}) async {
    // Kein Selbst-Update, wenn die Ziel-ID der Platzhalter ist (Default nicht
    // überschrieben) — sonst schriebe man 'local' auf 'local'.
    if (to == kLegacyLocalUserId) return const Ok(null);
    try {
      // Atomar über alle Tabellen: ein Abbruch mittendrin ließe sonst einen
      // Teil der Zeilen unter 'local' zurück (halb-migrierter Bestand). Nach
      // dem Lauf existieren keine 'local'-Zeilen mehr → 2. Aufruf = No-op.
      await _db.writeTransaction((tx) async {
        for (final table in const [
          'categories',
          'recordings',
          'statements',
          'tasks',
        ]) {
          await tx.execute('UPDATE $table SET user_id = ? WHERE user_id = ?', [
            to,
            kLegacyLocalUserId,
          ]);
        }
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  // ---- Tasks (Phase 2) ----

  @override
  Future<Result<void>> saveTask(Task t) async {
    try {
      await _writeTaskRow(_db.execute, t);
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> applyEntryEdit({
    required String recordingId,
    required List<Statement> statements,
    Recording? recording,
    List<Task> newTasks = const [],
    List<String> removedTaskIds = const [],
  }) async {
    try {
      await _db.writeTransaction((tx) async {
        // Alle Statements der Aufnahme ersetzen (Rebuild aus den Marks).
        await tx.execute('DELETE FROM statements WHERE recording_id = ?', [
          recordingId,
        ]);
        for (final s in statements) {
          await _writeStatementRow(tx.execute, s);
        }
        if (recording != null) await _writeRecordingRow(tx.execute, recording);
        for (final id in removedTaskIds) {
          await tx.execute('DELETE FROM tasks WHERE id = ?', [id]);
        }
        for (final t in newTasks) {
          await _writeTaskRow(tx.execute, t);
        }
      });
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Stream<List<Task>> watchTasks({String? userId}) => _db
      .watch(
        'SELECT * FROM tasks${userId != null ? ' WHERE user_id = ?' : ''} ORDER BY created_at DESC',
        parameters: userId != null ? [userId] : [],
      )
      .map((rows) => rows.map(_taskFromRow).toList());

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) async {
    try {
      await _db.execute(
        'UPDATE tasks SET done = ?, updated_at = ? WHERE id = ?',
        [done ? 1 : 0, DateTime.now().toIso8601String(), id],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<void>> deleteTask(String id) async {
    try {
      await _db.execute('DELETE FROM tasks WHERE id = ?', [id]);
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  static Task _taskFromRow(Map<String, dynamic> row) => Task(
    id: row['id'] as String,
    userId: row['user_id'] as String,
    text: row['text'] as String,
    done: (row['done'] as int? ?? 0) == 1,
    recordingId: row['recording_id'] as String?,
    categoryId: row['category_id'] as String?,
    subcategory: row['subcategory'] as String?,
    sourceText: row['source_text'] as String?,
    createdAt: DateTime.parse(row['created_at'] as String),
    updatedAt: DateTime.parse(row['updated_at'] as String),
  );

  // ---- row mappers ----

  static Recording _recordingFromRow(Map<String, dynamic> row) {
    return Recording(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      audioPath: row['audio_path'] as String?,
      rawTranscript: row['raw_transcript'] as String,
      cleanedText: row['cleaned_text'] as String?,
      summary: _summaryFromJson(row['summary'] as String?),
      // Robust statt byName(): ein unbekannter Status-String (z.B. aus einer
      // neueren App-Version nach Downgrade) darf das Laden nicht crashen.
      status:
          ProcessingStatus.values.asNameMap()[row['status'] as String] ??
          ProcessingStatus.done,
      // Altbestand (Spalte neu, NULL) ist deutsch.
      language: row['language'] as String? ?? 'de',
      title: row['title'] as String?,
      titleConfirmed: (row['title_confirmed'] as int? ?? 0) == 1,
    );
  }

  static List<SummaryBullet> _summaryFromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => SummaryBullet.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Statement _statementFromRow(Map<String, dynamic> row) {
    return Statement(
      id: row['id'] as String,
      recordingId: row['recording_id'] as String,
      userId: row['user_id'] as String,
      text: row['text'] as String,
      categoryId: row['category_id'] as String,
      subcategory: row['subcategory'] as String?,
      confidence: (row['confidence'] as num).toDouble(),
      userConfirmed: (row['user_confirmed'] as int) == 1,
      orderIndex: row['order_index'] as int,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
    );
  }

  static Category _categoryFromRow(Map<String, dynamic> row) {
    return Category(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      name: row['name'] as String,
      colorValue: row['color_value'] as int,
      description: row['description'] as String,
      sortOrder: row['sort_order'] as int,
      subcategories: _decodeSubcategories(row['subcategories']),
    );
  }

  // Unterkategorien-JSON → Liste. Null (Alt-Zeile ohne Spalte), leer oder
  // kaputtes JSON ergeben eine leere Liste (best-effort, kein Crash beim Laden).
  static List<String> _decodeSubcategories(Object? raw) {
    if (raw is! String || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toList();
      }
    } catch (_) {
      /* kaputtes JSON → leer */
    }
    return const [];
  }
}
