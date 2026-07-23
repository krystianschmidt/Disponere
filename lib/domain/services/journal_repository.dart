import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';

abstract interface class JournalRepository {
  // Recordings
  Future<Result<void>> saveRecording(Recording recording);
  Future<Result<Recording>> getRecording(String id);
  Stream<List<Recording>> watchRecordings({String? userId});

  /// Timeline-Stream: eine Aufnahme = ein Eintrag, mit ihren Kategorien.
  Stream<List<JournalEntry>> watchJournalEntries({String? userId});

  // Statements
  Future<Result<void>> saveStatement(Statement statement);
  Future<Result<List<Statement>>> getStatementsForRecording(String recordingId);
  /// Ändert Kategorie (und Unterkategorie) einer Textstelle. Ein Kategoriewechsel
  /// setzt die Unterkategorie neu — `subcategory: null` = ohne Unterkategorie.
  // TODO(phase2): Aktuell KEIN Produktions-Aufrufer — der Bearbeiten-Modus
  //   persistiert Kategorie-Korrekturen über saveStatement (voller Rebuild).
  //   Vorgesehen für die Statement-Ebene-Unterkategorie-Auto-Zuordnung; nur
  //   durch Tests abgedeckt. Verdrahten oder mit watchStatements entfernen.
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  });
  // TODO(phase2): Aktuell KEIN Produktions-Aufrufer — die Detail-UI liest
  //   Statements über getStatementsForRecording. Vorgesehen für einen
  //   kategorie-gefilterten Live-Stream; nur durch Tests abgedeckt.
  Stream<List<Statement>> watchStatements({String? categoryId, String? userId});

  /// Entfernt EINE Kategorie-Zuordnung (Statement) — Bearbeiten-Modus:
  /// „Zuordnung entfernen". Der Eintrag selbst bleibt unberührt; die Textstelle
  /// verliert nur Farbe/Tag.
  Future<Result<void>> deleteStatement(String id);

  /// Wendet die Änderungen aus dem Bearbeiten-Modus ATOMAR an (eine Transaktion):
  /// ersetzt ALLE Statements der Aufnahme [recordingId] durch [statements],
  /// aktualisiert optional das [recording] (Text/Titel/Zusammenfassung) und
  /// legt [newTasks] an bzw. löscht [removedTaskIds]. So bleibt bei einem Fehler
  /// mittendrin kein halber Zustand zurück (früher: Schleife aus Einzel-Writes,
  /// bei der ein Abbruch nach dem Löschen die Textstellen verlieren konnte).
  Future<Result<void>> applyEntryEdit({
    required String recordingId,
    required List<Statement> statements,
    Recording? recording,
    List<Task> newTasks,
    List<String> removedTaskIds,
  });

  // Delete
  Future<Result<void>> deleteRecording(String id);

  // Categories
  Future<Result<void>> saveCategory(Category category);
  Future<Result<List<Category>>> getCategories({String? userId});
  /// Seedet die Default-Kategorien in [language] (Erststart) bzw. zieht deren
  /// Klassifikations-Prototypen nach. WICHTIG: immer mit der persistierten
  /// SEED-Sprache aufrufen (bootstrap), nie mit der aktuellen Einstellung —
  /// sonst würde ein Sprachwechsel die kalibrierten Prototypen bestehender
  /// Nutzer überschreiben und deren Klassifikation verändern.
  Future<Result<void>> seedDefaultCategories(String userId,
      {String language = 'de'});

  /// Löscht eine Kategorie und hängt ihre Statements auf [reassignToId] um
  /// (kein Datenverlust — die Textstellen behalten eine gültige Kategorie).
  Future<Result<void>> deleteCategory(String id, {required String reassignToId});

  /// AP-0 (Phase 2): schreibt alle Zeilen mit der Phase-1-Platzhalter-ID
  /// (`'local'`) auf die stabile [to]-User-ID um — einmalig beim Start nach dem
  /// Upgrade. Idempotent (nach dem Umschreiben gibt es keine `'local'`-Zeilen
  /// mehr) und atomar über alle Tabellen. Ein No-op, wenn [to] selbst die
  /// Platzhalter-ID ist. Betrifft categories/recordings/statements/tasks.
  Future<Result<void>> migrateLocalUserId({required String to});

  // Tasks (Phase 2)
  Future<Result<void>> saveTask(Task task);
  Stream<List<Task>> watchTasks({String? userId});
  Future<Result<void>> setTaskDone(String id, {required bool done});
  Future<Result<void>> deleteTask(String id);
}
