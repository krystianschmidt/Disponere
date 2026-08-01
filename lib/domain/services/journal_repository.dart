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

  /// Schließt die Verarbeitung EINER Aufnahme atomar ab: ersetzt sämtliche
  /// Statements von [recording.id] durch [statements] und persistiert dasselbe
  /// Recording als finales `ready`-Paket. Entweder werden beide Teile sichtbar
  /// oder keiner. Der frühe Recording-/Rohtranskript-Anker bleibt bewusst ein
  /// separater Write, damit Recovery auch bei einem Fehler hier möglich ist.
  Future<Result<void>> completeProcessing({
    required Recording recording,
    required List<Statement> statements,
  });

  /// Ändert Kategorie (und Unterkategorie) einer Textstelle. Ein Kategoriewechsel
  /// setzt die Unterkategorie neu — `subcategory: null` = ohne Unterkategorie.
  // TODO(phase3): Aktuell KEIN Produktions-Aufrufer — der Bearbeiten-Modus
  //   persistiert Kategorie-Korrekturen über saveStatement (voller Rebuild).
  //   Vorgesehen für die Statement-Ebene-Unterkategorie-Auto-Zuordnung; nur
  //   durch Tests abgedeckt. Verdrahten oder mit watchStatements entfernen.
  Future<Result<void>> updateStatementCategory(
    String statementId,
    String categoryId, {
    required bool userConfirmed,
    String? subcategory,
  });
  // TODO(phase3): Aktuell KEIN Produktions-Aufrufer — die Detail-UI liest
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
  ///
  /// [defaults] überschreibt den einzusetzenden Katalog. Existiert **wegen der
  /// E2EE-Grenze**: Kategorie-Namen sind Nutzerdaten und müssen verschlüsselt
  /// sein, bevor sie in SQL landen. Erzeugte die Implementierung sie wie früher
  /// selbst, entstünden sie *unterhalb* des `EncryptedJournalRepository` — der
  /// Decorator bekäme sie nie zu sehen und könnte sie nicht chiffrieren.
  /// Deshalb reicht der Decorator die bereits chiffrierte Liste hier durch.
  /// `null` = Katalog selbst bilden (undekorierter Betrieb, Tests).
  ///
  /// Die `description` bleibt dabei **Klartext** — sie ist der Classifier-
  /// Prototyp (Konstante bzw. leer, nie Nutzertext) und wird beim Refresh
  /// bestehender Kategorien in SQL verglichen. Siehe
  /// `docs/konzept/Sicherheits-Register.md` (S-2).
  Future<Result<void>> seedDefaultCategories(
    String userId, {
    String language = 'de',
    List<DefaultCategorySeed>? defaults,
  });

  /// Löscht eine Kategorie und hängt ihre Statements auf [reassignToId] um
  /// (kein Datenverlust — die Textstellen behalten eine gültige Kategorie).
  Future<Result<void>> deleteCategory(
    String id, {
    required String reassignToId,
  });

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
