// In-Memory-JournalRepository — erfüllt dasselbe Interface wie das echte
// PowerSync-Repo, aber komplett im RAM. Damit braucht der Pipeline-Test KEINE
// native SQLite/SQLCipher (die im `flutter test` auf dem Host ohnehin
// stolpert). Verschlüsselung wird hier bewusst ausgeklammert — die DB-Crypto
// wird separat auf dem Gerät verifiziert (siehe Doku / powersync_repository_test).

import 'dart:async';

import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/domain/services/journal_repository.dart';

class InMemoryJournalRepository implements JournalRepository {
  final Map<String, Recording> _recordings = {};
  final Map<String, Statement> _statements = {};
  final Map<String, Category> _categories = {};
  final Map<String, Task> _tasks = {};

  // Stößt alle watch()-Streams zur Neuberechnung an.
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Optionale Fehler-Injektion: Methoden in diesem Set liefern `Err`.
  /// z. B. {'saveRecording'} testet einen Persistenz-Fehler.
  final Set<String> failMethods;
  final Map<String, int> _callCounts = {};

  InMemoryJournalRepository({this.failMethods = const {}});

  Err<T> _fail<T>(String method) =>
      Err(StateError('InMemoryJournalRepository.$method failed (injected)'));

  void _called(String method) =>
      _callCounts[method] = (_callCounts[method] ?? 0) + 1;

  int callCount(String method) => _callCounts[method] ?? 0;

  void dispose() => _changes.close();

  // Lese-Helfer für Assertions in Tests.
  List<Recording> get recordings => _recordings.values.toList();
  List<Statement> get statements => _statements.values.toList();
  List<Task> get tasks => _tasks.values.toList();
  List<Statement> statementsFor(String recordingId) =>
      _statements.values.where((s) => s.recordingId == recordingId).toList()
        ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

  // ── Recordings ──────────────────────────────────────────────────────────

  @override
  Future<Result<void>> saveRecording(Recording recording) async {
    _called('saveRecording');
    if (failMethods.contains('saveRecording')) return _fail('saveRecording');
    _recordings[recording.id] = recording;
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<Recording>> getRecording(String id) async {
    _called('getRecording');
    if (failMethods.contains('getRecording')) return _fail('getRecording');
    final r = _recordings[id];
    if (r == null) return Err(StateError('Recording $id not found'));
    return Ok(r);
  }

  @override
  Stream<List<Recording>> watchRecordings({String? userId}) async* {
    yield _recordingSnapshot(userId);
    yield* _changes.stream.map((_) => _recordingSnapshot(userId));
  }

  List<Recording> _recordingSnapshot(String? userId) {
    final list =
        _recordings.values
            .where((r) => userId == null || r.userId == userId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Stream<List<JournalEntry>> watchJournalEntries({String? userId}) async* {
    yield _journalSnapshot(userId);
    yield* _changes.stream.map((_) => _journalSnapshot(userId));
  }

  List<JournalEntry> _journalSnapshot(String? userId) {
    return _recordingSnapshot(userId).map((r) {
      final stmts = statementsFor(r.id);
      final ids = stmts.map((s) => s.categoryId).toSet().toList();
      final subs = stmts
          .map((s) => s.subcategory)
          .whereType<String>()
          .toSet()
          .toList();
      return JournalEntry(recording: r, categoryIds: ids, subcategories: subs);
    }).toList();
  }

  // ── Statements ──────────────────────────────────────────────────────────

  @override
  Future<Result<void>> saveStatement(Statement statement) async {
    _called('saveStatement');
    if (failMethods.contains('saveStatement')) return _fail('saveStatement');
    _statements[statement.id] = statement;
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<List<Statement>>> getStatementsForRecording(
    String recordingId,
  ) async {
    return Ok(statementsFor(recordingId));
  }

  @override
  Future<Result<void>> completeProcessing({
    required Recording recording,
    required List<Statement> statements,
  }) async {
    _called('completeProcessing');
    if (failMethods.contains('completeProcessing')) {
      return _fail('completeProcessing');
    }

    // Erst in Kopien aufbauen und ganz am Ende gemeinsam veröffentlichen. So
    // kann auch eine injizierte Störung "mitten" im Paket keinen Teilzustand
    // im Test-Repository hinterlassen.
    final nextRecordings = Map<String, Recording>.of(_recordings);
    final nextStatements = Map<String, Statement>.of(_statements)
      ..removeWhere((_, s) => s.recordingId == recording.id);
    for (final statement in statements) {
      nextStatements[statement.id] = statement;
    }
    if (failMethods.contains('completeProcessingAfterStatements')) {
      return _fail('completeProcessingAfterStatements');
    }
    nextRecordings[recording.id] = recording;

    _recordings
      ..clear()
      ..addAll(nextRecordings);
    _statements
      ..clear()
      ..addAll(nextStatements);
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  }) async {
    final s = _statements[statementId];
    if (s == null) return Err(StateError('Statement $statementId not found'));
    _statements[statementId] = s.copyWith(
      categoryId: categoryId,
      subcategory: subcategory, // Kategoriewechsel setzt die Unterkategorie neu
      userConfirmed: userConfirmed,
      updatedAt: DateTime.now(),
    );
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> deleteStatement(String id) async {
    if (failMethods.contains('deleteStatement')) {
      return _fail('deleteStatement');
    }
    if (_statements.remove(id) == null) {
      return Err(StateError('Statement $id not found'));
    }
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> applyEntryEdit({
    required String recordingId,
    required List<Statement> statements,
    Recording? recording,
    List<Task> newTasks = const [],
    List<String> removedTaskIds = const [],
  }) async {
    if (failMethods.contains('applyEntryEdit')) return _fail('applyEntryEdit');
    // Atomar (in-memory synchron): alle Statements der Aufnahme ersetzen,
    // optional Recording aktualisieren, Aufgaben löschen/anlegen.
    _statements.removeWhere((_, s) => s.recordingId == recordingId);
    for (final s in statements) {
      _statements[s.id] = s;
    }
    if (recording != null) _recordings[recording.id] = recording;
    for (final id in removedTaskIds) {
      _tasks.remove(id);
    }
    for (final t in newTasks) {
      _tasks[t.id] = t;
    }
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Stream<List<Statement>> watchStatements({
    String? categoryId,
    String? userId,
  }) async* {
    List<Statement> snap() =>
        _statements.values
            .where((s) => categoryId == null || s.categoryId == categoryId)
            .where((s) => userId == null || s.userId == userId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    yield snap();
    yield* _changes.stream.map((_) => snap());
  }

  // ── Delete ──────────────────────────────────────────────────────────────

  @override
  Future<Result<void>> deleteRecording(String id) async {
    _called('deleteRecording');
    if (failMethods.contains('deleteRecording')) {
      return _fail('deleteRecording');
    }
    _recordings.remove(id);
    _statements.removeWhere((_, s) => s.recordingId == id);
    _changes.add(null);
    return const Ok(null);
  }

  // ── Categories ──────────────────────────────────────────────────────────

  @override
  Future<Result<void>> saveCategory(Category category) async {
    _categories[category.id] = category;
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<List<Category>>> getCategories({String? userId}) async {
    final list =
        _categories.values
            .where((c) => userId == null || c.userId == userId)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return Ok(list);
  }

  // ── Tasks ─────────────────────────────────────────────────────────────────

  @override
  Future<Result<void>> saveTask(Task task) async {
    _called('saveTask');
    if (failMethods.contains('saveTask')) return _fail('saveTask');
    _tasks[task.id] = task;
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Stream<List<Task>> watchTasks({String? userId}) async* {
    List<Task> snap() =>
        _tasks.values
            .where((t) => userId == null || t.userId == userId)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    yield snap();
    yield* _changes.stream.map((_) => snap());
  }

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) async {
    final t = _tasks[id];
    if (t == null) return Err(StateError('Task $id not found'));
    _tasks[id] = t.copyWith(done: done, updatedAt: DateTime.now());
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> deleteTask(String id) async {
    _tasks.remove(id);
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> deleteCategory(
    String id, {
    required String reassignToId,
  }) async {
    if (!_categories.containsKey(id)) {
      return Err(StateError('Category $id not found'));
    }
    for (final s
        in _statements.values.where((s) => s.categoryId == id).toList()) {
      _statements[s.id] = s.copyWith(
        categoryId: reassignToId,
        subcategory: null,
        updatedAt: DateTime.now(),
      );
    }
    // Aufgaben der gelöschten Kategorie → „Ohne Kategorie".
    for (final t in _tasks.values.where((t) => t.categoryId == id).toList()) {
      _tasks[t.id] = Task(
        id: t.id,
        userId: t.userId,
        text: t.text,
        done: t.done,
        recordingId: t.recordingId,
        categoryId: null,
        subcategory: null,
        sourceText: t.sourceText,
        createdAt: t.createdAt,
        updatedAt: DateTime.now(),
      );
    }
    _categories.remove(id);
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> migrateLocalUserId({required String to}) async {
    _called('migrateLocalUserId');
    if (failMethods.contains('migrateLocalUserId')) {
      return _fail('migrateLocalUserId');
    }
    if (to == kLegacyLocalUserId) return const Ok(null);
    for (final r
        in _recordings.values
            .where((r) => r.userId == kLegacyLocalUserId)
            .toList()) {
      _recordings[r.id] = r.copyWith(userId: to);
    }
    for (final s
        in _statements.values
            .where((s) => s.userId == kLegacyLocalUserId)
            .toList()) {
      _statements[s.id] = s.copyWith(userId: to);
    }
    for (final c
        in _categories.values
            .where((c) => c.userId == kLegacyLocalUserId)
            .toList()) {
      _categories[c.id] = c.copyWith(userId: to);
    }
    for (final t
        in _tasks.values
            .where((t) => t.userId == kLegacyLocalUserId)
            .toList()) {
      // Task.copyWith führt userId nicht — bewusst neu aufbauen.
      _tasks[t.id] = Task(
        id: t.id,
        userId: to,
        text: t.text,
        done: t.done,
        createdAt: t.createdAt,
        updatedAt: t.updatedAt,
        recordingId: t.recordingId,
        categoryId: t.categoryId,
        subcategory: t.subcategory,
        sourceText: t.sourceText,
      );
    }
    _changes.add(null);
    return const Ok(null);
  }

  @override
  Future<Result<void>> seedDefaultCategories(
    String userId, {
    String language = 'de',
    List<DefaultCategorySeed>? defaults,
  }) async {
    _called('seedDefaultCategories');
    if (failMethods.contains('seedDefaultCategories')) {
      return _fail('seedDefaultCategories');
    }
    // Übergebene Liste hat Vorrang: der E2EE-Decorator reicht hier bereits
    // chiffrierte Namen durch (s. Interface-Doku). description bleibt Klartext.
    final cats = defaults ?? defaultCategoriesFor(language);
    // Seed-once (wie das echte Repo): schon Kategorien da → nur die
    // Beschreibungen (Classifier-Prototypen = App-Config, im UI nicht
    // editierbar) auf den aktuellen Code-Stand ziehen; Name/Farbe (Nutzer-
    // Edits) bleiben. Zuordnung über sort_order — wie PowersyncJournalRepository.
    if (_categories.values.any((c) => c.userId == userId)) {
      for (var i = 0; i < cats.length; i++) {
        final match = _categories.values
            .where((c) => c.userId == userId && c.sortOrder == i)
            .firstOrNull;
        if (match != null && match.description != cats[i].description) {
          _categories[match.id] = match.copyWith(
            description: cats[i].description,
          );
        }
      }
      _changes.add(null);
      return const Ok(null);
    }
    for (var i = 0; i < cats.length; i++) {
      final cat = cats[i];
      final id = 'seed-$userId-$i';
      _categories[id] = Category(
        id: id,
        userId: userId,
        name: cat.name,
        colorValue: cat.color,
        description: cat.description,
        sortOrder: i,
      );
    }
    _changes.add(null);
    return const Ok(null);
  }
}
