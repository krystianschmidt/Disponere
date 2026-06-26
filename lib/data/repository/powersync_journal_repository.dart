import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:powersync/powersync.dart';
import 'package:uuid/uuid.dart';

// ignore_for_file: avoid_catches_without_on_clauses
class PowerSyncJournalRepository implements JournalRepository {
  const PowerSyncJournalRepository(this._db);

  final PowerSyncDatabase _db;
  static const _uuid = Uuid();

  @override
  Future<Result<void>> saveRecording(Recording r) async {
    try {
      await _db.execute(
        'INSERT OR REPLACE INTO recordings '
        '(id, user_id, created_at, updated_at, audio_path, raw_transcript, status) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          r.id, r.userId,
          r.createdAt.toIso8601String(), r.updatedAt.toIso8601String(),
          r.audioPath, r.rawTranscript, r.status.name,
        ],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<Recording>> getRecording(String id) async {
    try {
      final rows = await _db.getAll(
        'SELECT * FROM recordings WHERE id = ?', [id],
      );
      if (rows.isEmpty) return Err(StateError('Recording $id not found'));
      return Ok(_recordingFromRow(rows.first));
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Stream<List<Recording>> watchRecordings({String? userId}) =>
      _db.watch(
        'SELECT * FROM recordings${userId != null ? ' WHERE user_id = ?' : ''} ORDER BY created_at DESC',
        parameters: userId != null ? [userId] : [],
      ).map((r) => r.map(_recordingFromRow).toList());

  @override
  Future<Result<void>> saveStatement(Statement s) async {
    try {
      await _db.execute(
        'INSERT OR REPLACE INTO statements '
        '(id, recording_id, user_id, text, category_id, confidence, '
        'user_confirmed, order_index, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          s.id, s.recordingId, s.userId, s.text, s.categoryId,
          s.confidence, s.userConfirmed ? 1 : 0, s.orderIndex,
          s.createdAt.toIso8601String(), s.updatedAt.toIso8601String(),
        ],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<List<Statement>>> getStatementsForRecording(String recordingId) async {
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
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
  }) async {
    try {
      await _db.execute(
        'UPDATE statements SET category_id = ?, user_confirmed = ?, updated_at = ? WHERE id = ?',
        [categoryId, userConfirmed ? 1 : 0, DateTime.now().toIso8601String(), statementId],
      );
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Stream<List<Statement>> watchStatements({String? categoryId, String? userId}) {
    final where = [
      if (categoryId != null) 'category_id = ?',
      if (userId != null) 'user_id = ?',
    ];
    final params = [?categoryId, ?userId];
    final sql = 'SELECT * FROM statements'
        '${where.isNotEmpty ? ' WHERE ${where.join(' AND ')}' : ''}'
        ' ORDER BY created_at DESC, order_index';
    return _db.watch(sql, parameters: params).map((r) => r.map(_statementFromRow).toList());
  }

  @override
  Future<Result<void>> saveCategory(Category c) async {
    try {
      await _db.execute(
        'INSERT OR REPLACE INTO categories '
        '(id, user_id, name, color_value, description, sort_order, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?)',
        [c.id, c.userId, c.name, c.colorValue, c.description, c.sortOrder, DateTime.now().toIso8601String()],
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
  Future<Result<void>> seedDefaultCategories(String userId) async {
    try {
      final existing = await _db.getAll(
        'SELECT id FROM categories WHERE user_id = ? LIMIT 1', [userId],
      );
      if (existing.isNotEmpty) return const Ok(null);

      for (var i = 0; i < defaultCategories.length; i++) {
        final cat = defaultCategories[i];
        await saveCategory(Category(
          id: _uuid.v4(),
          userId: userId,
          name: cat.name,
          colorValue: cat.color,
          description: cat.description,
          sortOrder: i,
        ));
      }
      return const Ok(null);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  // ---- row mappers ----

  static Recording _recordingFromRow(Map<String, dynamic> row) {
    return Recording(
      id: row['id'] as String,
      userId: row['user_id'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      updatedAt: DateTime.parse(row['updated_at'] as String),
      audioPath: row['audio_path'] as String?,
      rawTranscript: row['raw_transcript'] as String,
      status: ProcessingStatus.values.byName(row['status'] as String),
    );
  }

  static Statement _statementFromRow(Map<String, dynamic> row) {
    return Statement(
      id: row['id'] as String,
      recordingId: row['recording_id'] as String,
      userId: row['user_id'] as String,
      text: row['text'] as String,
      categoryId: row['category_id'] as String,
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
    );
  }
}
