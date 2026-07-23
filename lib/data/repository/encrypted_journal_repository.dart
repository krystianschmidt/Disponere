import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/domain/services/content_cipher.dart';
import 'package:disponere/domain/services/journal_repository.dart';

/// AP-2 — die E2EE-Grenze als **Decorator** um ein beliebiges [JournalRepository].
///
/// Verschlüsselt die **inhaltstragenden Textfelder** beim Schreiben und
/// entschlüsselt sie beim Lesen; die Domain-Modelle bleiben nach außen Klartext,
/// die darunterliegende Persistenz (SQL-Spalten bzw. später der Sync-Server) sieht
/// nur Chiffrat. **Metadaten bleiben Klartext** (id, user_id, Zeitstempel, status,
/// language, category_id/subcategory, confidence, order_index, Farben, sort_order)
/// — die Sync-Rules brauchen sie und sie sind nicht inhaltstragend.
///
/// Verschlüsselt: `recordings.rawTranscript/cleanedText/title/summary[].text`,
/// `statements.text`, `tasks.text`. **Kategorien bleiben Klartext** (strukturelle
/// App-Config; die `description` = Classifier-Prototyp, und `seedDefaultCategories`
/// vergleicht `description` in SQL — Verschlüsselung bräche das. Ob die Kategorie-
/// Verteilung selbst schützenswert ist, ist eine offene Entscheidung, Implementierung §11).
///
/// **Isoliert (noch nicht live):** Der Decorator wird in Phase 2 erst kurz vor dem
/// Sync (AP-4) um das echte Repo gelegt + mit einem entsperrten [ContentCipher]
/// versorgt. Bis dahin läuft die App unverändert auf dem Klartext-Repo (SQLCipher
/// schützt at-rest). `TODO(ap4)`: in `providers.dart` einhängen, sobald Vault/Unlock steht.
class EncryptedJournalRepository implements JournalRepository {
  EncryptedJournalRepository(this._inner, this._cipher);

  final JournalRepository _inner;
  final ContentCipher _cipher;

  /// Schema-Präfix VOR dem Chiffrat. Zweck: Lesen bleibt tolerant — ein Wert OHNE
  /// Präfix ist Alt-Klartext (vor der Verschlüsselung geschrieben) und wird
  /// unverändert durchgereicht. So ist die spätere Live-Migration additiv (alte
  /// Zeilen lesbar, beim nächsten Schreiben verschlüsselt). Base64 enthält kein
  /// ':' → das Präfix ist eindeutig.
  static const _scheme = 'enc:v1:';

  String _enc(String plain) => '$_scheme${_cipher.encrypt(plain)}';
  String? _encN(String? plain) => plain == null ? null : _enc(plain);

  String _dec(String value) => value.startsWith(_scheme)
      ? _cipher.decrypt(value.substring(_scheme.length))
      : value; // ohne Präfix: Alt-Klartext, unverändert durchreichen
  String? _decN(String? value) => value == null ? null : _dec(value);

  // ── Inhalts-Transformationen je Entität ──────────────────────────────────
  Recording _encRec(Recording r) => r.copyWith(
        rawTranscript: _enc(r.rawTranscript),
        cleanedText: _encN(r.cleanedText),
        // titleConfirmed ist Metadatum und bleibt Klartext.
        title: _encN(r.title),
        summary: [
          for (final b in r.summary)
            SummaryBullet(text: _enc(b.text), categoryId: b.categoryId),
        ],
      );
  Recording _decRec(Recording r) => r.copyWith(
        rawTranscript: _dec(r.rawTranscript),
        cleanedText: _decN(r.cleanedText),
        title: _decN(r.title),
        summary: [
          for (final b in r.summary)
            SummaryBullet(text: _dec(b.text), categoryId: b.categoryId),
        ],
      );

  Statement _encStmt(Statement s) => s.copyWith(text: _enc(s.text));
  Statement _decStmt(Statement s) => s.copyWith(text: _dec(s.text));

  // text UND sourceText sind Notiz-Inhalt → beide verschlüsseln. sourceText ist
  // nullable: null bleibt null (copyWith(sourceText: null) lässt den Wert
  // unverändert, und der ist dann bereits null).
  Task _encTask(Task t) => t.copyWith(
      text: _enc(t.text),
      sourceText: t.sourceText == null ? null : _enc(t.sourceText!));
  Task _decTask(Task t) => t.copyWith(
      text: _dec(t.text),
      sourceText: t.sourceText == null ? null : _dec(t.sourceText!));

  JournalEntry _decEntry(JournalEntry e) => JournalEntry(
        recording: _decRec(e.recording),
        categoryIds: e.categoryIds,
        subcategories: e.subcategories,
      );

  // ── Recordings ───────────────────────────────────────────────────────────
  @override
  Future<Result<void>> saveRecording(Recording recording) =>
      _inner.saveRecording(_encRec(recording));

  @override
  Future<Result<Recording>> getRecording(String id) async {
    final r = await _inner.getRecording(id);
    return r.isErr ? r : Ok(_decRec(r.value));
  }

  @override
  Stream<List<Recording>> watchRecordings({String? userId}) => _inner
      .watchRecordings(userId: userId)
      .map((list) => list.map(_decRec).toList());

  @override
  Stream<List<JournalEntry>> watchJournalEntries({String? userId}) => _inner
      .watchJournalEntries(userId: userId)
      .map((list) => list.map(_decEntry).toList());

  // ── Statements ───────────────────────────────────────────────────────────
  @override
  Future<Result<void>> saveStatement(Statement statement) =>
      _inner.saveStatement(_encStmt(statement));

  @override
  Future<Result<List<Statement>>> getStatementsForRecording(
      String recordingId) async {
    final r = await _inner.getStatementsForRecording(recordingId);
    return r.isErr ? r : Ok(r.value.map(_decStmt).toList());
  }

  @override
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  }) =>
      // Nur Metadaten (Kategorie/Unterkategorie) — kein Inhalt, durchreichen.
      _inner.updateStatementCategory(statementId, categoryId,
          userConfirmed: userConfirmed, subcategory: subcategory);

  @override
  Stream<List<Statement>> watchStatements({String? categoryId, String? userId}) =>
      _inner
          .watchStatements(categoryId: categoryId, userId: userId)
          .map((list) => list.map(_decStmt).toList());

  @override
  Future<Result<void>> deleteStatement(String id) => _inner.deleteStatement(id);

  @override
  Future<Result<void>> applyEntryEdit({
    required String recordingId,
    required List<Statement> statements,
    Recording? recording,
    List<Task> newTasks = const [],
    List<String> removedTaskIds = const [],
  }) =>
      // Inhalt (Statements/Recording/Tasks) verschlüsseln, dann atomar durchreichen.
      _inner.applyEntryEdit(
        recordingId: recordingId,
        statements: statements.map(_encStmt).toList(),
        recording: recording == null ? null : _encRec(recording),
        newTasks: newTasks.map(_encTask).toList(),
        removedTaskIds: removedTaskIds,
      );

  // ── Delete / Migration (Metadaten, durchreichen) ─────────────────────────
  @override
  Future<Result<void>> deleteRecording(String id) => _inner.deleteRecording(id);

  @override
  Future<Result<void>> migrateLocalUserId({required String to}) =>
      _inner.migrateLocalUserId(to: to);

  // ── Categories (Klartext, durchreichen) ──────────────────────────────────
  @override
  Future<Result<void>> saveCategory(Category category) =>
      _inner.saveCategory(category);

  @override
  Future<Result<List<Category>>> getCategories({String? userId}) =>
      _inner.getCategories(userId: userId);

  @override
  Future<Result<void>> seedDefaultCategories(String userId,
          {String language = 'de'}) =>
      _inner.seedDefaultCategories(userId, language: language);

  @override
  Future<Result<void>> deleteCategory(String id,
          {required String reassignToId}) =>
      _inner.deleteCategory(id, reassignToId: reassignToId);

  // ── Tasks ────────────────────────────────────────────────────────────────
  @override
  Future<Result<void>> saveTask(Task task) => _inner.saveTask(_encTask(task));

  @override
  Stream<List<Task>> watchTasks({String? userId}) =>
      _inner.watchTasks(userId: userId).map((list) => list.map(_decTask).toList());

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) =>
      _inner.setTaskDone(id, done: done);

  @override
  Future<Result<void>> deleteTask(String id) => _inner.deleteTask(id);
}
