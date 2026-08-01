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
/// Welche Felder Chiffrat sind und welche bewusst Klartext bleiben, führt **eine**
/// Stelle: [docs/phase2/AP3-Backend-Plan.md § 1] („Die Zero-Knowledge-Grenze").
/// Hier nur der Grundsatz: **inhaltstragender Text wird verschlüsselt** — inklusive
/// `categories.name` und `categories.subcategories` (Gate S-2, geschlossen). Die
/// Kategorie-`description` bleibt begründet Klartext; die Begründung steht am
/// Kategorie-Abschnitt weiter unten und wird von einem Test wachgehalten.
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

  String _dec(String value) {
    if (!value.startsWith(_scheme)) {
      return value; // ohne Präfix: Alt-Klartext, unverändert durchreichen
    }
    try {
      return _cipher.decrypt(value.substring(_scheme.length));
    } catch (_) {
      // Das Präfix ist ein HEURISTIK, kein Beweis. Bei Transkripten ist ein
      // Klartext, der zufällig mit `enc:v1:` beginnt, praktisch ausgeschlossen —
      // ein KATEGORIE-NAME ist dagegen eine kurze, frei tippbare Zeichenkette:
      // jemand kann „enc:v1:test" schlicht eintippen. Würde hier geworfen, wäre
      // mit dieser einen Eingabe die ganze Kategorie-Liste unbenutzbar.
      // Deshalb: Rohwert zurückgeben statt werfen — lieber ein seltsam
      // aussehender Name als eine unlesbare App.
      return value;
    }
  }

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
    sourceText: t.sourceText == null ? null : _enc(t.sourceText!),
  );
  Task _decTask(Task t) => t.copyWith(
    text: _dec(t.text),
    sourceText: t.sourceText == null ? null : _dec(t.sourceText!),
  );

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
    String recordingId,
  ) async {
    final r = await _inner.getStatementsForRecording(recordingId);
    return r.isErr ? r : Ok(r.value.map(_decStmt).toList());
  }

  @override
  Future<Result<void>> completeProcessing({
    required Recording recording,
    required List<Statement> statements,
  }) => _inner.completeProcessing(
    recording: _encRec(recording),
    statements: statements.map(_encStmt).toList(),
  );

  @override
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  }) =>
      // Nur Metadaten (Kategorie/Unterkategorie) — kein Inhalt, durchreichen.
      _inner.updateStatementCategory(
        statementId,
        categoryId,
        userConfirmed: userConfirmed,
        subcategory: subcategory,
      );

  @override
  Stream<List<Statement>> watchStatements({
    String? categoryId,
    String? userId,
  }) => _inner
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

  // ── Categories ───────────────────────────────────────────────────────────
  // Verschlüsselt: `name`, `subcategories` — das sind Nutzerdaten. Ein selbst
  // benannter Bereich („Therapie", „Scheidung") ist oft aussagekräftiger als der
  // Text darunter; ihn im Klartext zum Server zu schicken hätte das
  // Kernversprechen an der sichtbarsten Stelle gebrochen (Gate S-2).
  //
  // KLARTEXT bleibt bewusst `description` — und zwar aus zwei Gründen, die beide
  // gelten müssen:
  //   1. Sie trägt KEINE Nutzerinformation. Sie ist entweder eine einkompilierte
  //      Konstante aus `defaultCategoriesFor(...)` oder bei selbst angelegten
  //      Kategorien leer; die UI bietet kein Eingabefeld dafür. Derselbe String
  //      steht im herunterladbaren App-Binary — verschlüsseln schützt nichts.
  //   2. `seedDefaultCategories` vergleicht sie in SQL
  //      (`WHERE … AND description != ?`), um Classifier-Prototypen bei
  //      Bestands-Installationen nachzuziehen. Chiffriert (Nonce pro Blob) wäre
  //      der Vergleich IMMER wahr und der Refresh liefe bei jedem Start ins Leere.
  // Punkt 1 ist eine Tatsache über die UI, keine Naturkonstante — deshalb hält
  // ihn ein TEST wach: `test/features/category_description_riegel_test.dart`.
  // Fällt der um, ist diese Entscheidung ungültig.
  //
  // `colorValue`/`sortOrder` sind Anzeige-Metadaten. Struktur-Metadaten (WIE VIELE
  // Kategorien, Farbe, Reihenfolge) bleiben damit sichtbar — bewusste Grenze,
  // siehe `docs/konzept/Sicherheits-Register.md`.
  Category _encCat(Category c) => c.copyWith(
    name: _enc(c.name),
    subcategories: c.subcategories.map(_enc).toList(),
  );
  Category _decCat(Category c) => c.copyWith(
    name: _dec(c.name),
    subcategories: c.subcategories.map(_dec).toList(),
  );

  @override
  Future<Result<void>> saveCategory(Category category) =>
      _inner.saveCategory(_encCat(category));

  @override
  Future<Result<List<Category>>> getCategories({String? userId}) async {
    final r = await _inner.getCategories(userId: userId);
    return r.isErr ? r : Ok(r.value.map(_decCat).toList());
  }

  @override
  Future<Result<void>> seedDefaultCategories(
    String userId, {
    String language = 'de',
    List<DefaultCategorySeed>? defaults,
  }) {
    // Der Katalog wird HIER gebildet und chiffriert, nicht unten: entstünden die
    // Namen erst in der SQL-Implementierung, lägen sie unterhalb dieser Grenze
    // und wären nie verschlüsselt worden. `description` bleibt unangetastet,
    // damit der Prototyp-Refresh weiter vergleichen kann (s. oben).
    final catalog = defaults ?? defaultCategoriesFor(language);
    return _inner.seedDefaultCategories(
      userId,
      language: language,
      defaults: [
        for (final c in catalog)
          (name: _enc(c.name), color: c.color, description: c.description),
      ],
    );
  }

  @override
  Future<Result<void>> deleteCategory(
    String id, {
    required String reassignToId,
  }) => _inner.deleteCategory(id, reassignToId: reassignToId);

  /// Überführt Bestands-Kategorien, die noch im Klartext liegen, in Chiffrat.
  ///
  /// **Wird hier NICHT aufgerufen.** Der Decorator ist noch nicht verdrahtet;
  /// ohne freigeschalteten DEK gäbe es nichts zu verschlüsseln. AP-4 ruft diese
  /// Methode gemeinsam mit der Bestands-Migration der Inhaltsfelder auf
  /// (`TODO(ap4)`).
  ///
  /// **Idempotent** über das Schema-Präfix: bereits migrierte Zeilen werden
  /// übersprungen, ein zweiter Lauf ist ein No-op und nichts wird doppelt
  /// verschlüsselt.
  ///
  /// **Zeile für Zeile, kein Alles-oder-nichts.** Ein Abbruch hinterlässt einen
  /// gemischten Bestand — genau den trägt das tolerante Lesen in [_dec], und der
  /// nächste Lauf macht dort weiter, wo er aufhörte. Eine große Transaktion würde
  /// bei vielen Kategorien nur die Abbruchwahrscheinlichkeit erhöhen, ohne einen
  /// Zustand zu verhindern, den wir ohnehin lesen können.
  Future<Result<int>> migrateCategoriesToCiphertext({String? userId}) async {
    final read = await _inner.getCategories(userId: userId);
    if (read.isErr) return Err(read.error);

    var migrated = 0;
    for (final raw in read.value) {
      final needsName = !raw.name.startsWith(_scheme);
      final needsSubs = raw.subcategories.any((s) => !s.startsWith(_scheme));
      if (!needsName && !needsSubs) continue;

      // Nur die noch unverschlüsselten Felder anfassen — sonst würde eine
      // teilmigrierte Zeile beim zweiten Lauf doppelt chiffriert.
      final next = raw.copyWith(
        name: needsName ? _enc(raw.name) : raw.name,
        subcategories: [
          for (final s in raw.subcategories)
            s.startsWith(_scheme) ? s : _enc(s),
        ],
      );
      final w = await _inner.saveCategory(next);
      if (w.isErr) return Err(w.error);
      migrated++;
    }
    return Ok(migrated);
  }

  // ── Tasks ────────────────────────────────────────────────────────────────
  @override
  Future<Result<void>> saveTask(Task task) => _inner.saveTask(_encTask(task));

  @override
  Stream<List<Task>> watchTasks({String? userId}) => _inner
      .watchTasks(userId: userId)
      .map((list) => list.map(_decTask).toList());

  @override
  Future<Result<void>> setTaskDone(String id, {required bool done}) =>
      _inner.setTaskDone(id, done: done);

  @override
  Future<Result<void>> deleteTask(String id) => _inner.deleteTask(id);
}
