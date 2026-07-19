import 'package:disponere/core/db/database.dart';
import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:disponere/data/repository/powersync_journal_repository.dart';
import 'package:disponere/data/transcription/sherpa_transcription_service.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/journal_entry.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/domain/services/classifier.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:disponere/domain/services/transcription_service.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:powersync/powersync.dart';

final databaseProvider = FutureProvider<PowerSyncDatabase>((ref) async {
  return openEncryptedDatabase();
});

final repositoryProvider = Provider<JournalRepository>((ref) {
  final db = ref.watch(databaseProvider).requireValue;
  return PowerSyncJournalRepository(db);
});

final transcriptionProvider = Provider<TranscriptionService>((ref) {
  return SherpaTranscriptionService();
});

final cleanupProvider = Provider<CleanupService>((ref) {
  return GemmaCleanupService();
});

final classifierProvider = Provider<Classifier>((ref) {
  return EmbeddingClassifier();
});

final pipelineProvider = Provider<JournalPipeline>((ref) {
  return JournalPipeline(
    transcription: ref.watch(transcriptionProvider),
    cleanup: ref.watch(cleanupProvider),
    classifier: ref.watch(classifierProvider),
    repository: ref.watch(repositoryProvider),
  );
});

/// Timeline-Stream: eine Aufnahme = ein Eintrag (mit Kategorien). Noch nicht
/// fertig verarbeitete Aufnahmen (Status != done) werden herausgefiltert —
/// das Rohtranskript wird schon vor Cleanup/Klassifikation persistiert
/// (Pipeline-Kontrakt), soll aber erst als Eintrag erscheinen, wenn die
/// Pipeline durchgelaufen ist. Solange läuft sie sichtbar als Job-Karte
/// (`activeJobProvider`, „Ladeprozess minimieren").
///
/// Zusätzlich bleiben die Aufnahmen ALLER aktiven Jobs ausgeblendet, selbst
/// wenn die Pipeline sie schon auf `done` gesetzt hat — sonst stünde eine
/// doppelt da: einmal als Job-Karte („Fertig · Bereit zur Ansicht"), einmal
/// als normaler Listeneintrag. Aus Nutzersicht ist der Eintrag erst „richtig"
/// gespeichert, wenn im Ergebnis-Screen „Speichern"/„Speichern & bearbeiten"
/// getippt wurde (das räumt den Job über `.clear()` ab) — bis dahin bleibt
/// er exklusiv die Job-Karte, ganz unabhängig davon, dass die Pipeline ihn
/// technisch schon fertig persistiert hat (Rohtranskript darf nie verloren
/// gehen, auch nicht bei einem App-Neustart mitten in der Verarbeitung —
/// das ist bereits durch die frühe Persistenz in der Pipeline abgedeckt).
///
/// `select` auf einen sortierten, komma-verbundenen String der recordingIds
/// (String hat Wert-Gleichheit — anders als Set/List): so re-subscribed der
/// Timeline-Stream NUR, wenn ein Job fertig wird (recordingId erscheint) oder
/// abgeräumt wird — nicht bei jedem Stufen-Wechsel (recordingId bleibt dabei null).
final journalEntriesProvider =
    StreamProvider.autoDispose<List<JournalEntry>>((ref) {
  final repo = ref.watch(repositoryProvider);
  final activeRecIds = ref.watch(activeJobProvider.select((jobs) {
    final ids = <String>[];
    for (final j in jobs) {
      // savedRecordingId ist bereits gesetzt, sobald die Pipeline den Eintrag
      // früh persistiert (PipelineRecordingSaved) — also BEVOR sie ihn mit
      // status=done überschreibt und lange vor PipelineDone/recordingId. Ohne
      // das Verstecken über savedRecordingId blitzte der fertige, aber noch
      // nicht bestätigte Eintrag kurz in der Timeline auf, bis recordingId
      // ankam (Geräte-Befund). Beide Ids in die Hidden-Menge.
      final r = j.recordingId ?? j.savedRecordingId;
      if (r != null) ids.add(r);
    }
    ids.sort();
    return ids.join(',');
  }));
  final hidden =
      activeRecIds.isEmpty ? const <String>{} : activeRecIds.split(',').toSet();
  return repo
      .watchJournalEntries(userId: ref.watch(currentUserIdProvider))
      .map((entries) => entries
          .where((e) =>
              e.recording.status == ProcessingStatus.done &&
              !hidden.contains(e.recording.id))
          .toList());
});

final categoriesListProvider = FutureProvider<List<Category>>((ref) async {
  final repo = ref.watch(repositoryProvider);
  final result =
      await repo.getCategories(userId: ref.watch(currentUserIdProvider));
  if (result.isErr) return <Category>[];
  return result.value;
});

/// Aufgaben-Stream (Phase 2).
final tasksProvider = StreamProvider.autoDispose<List<Task>>((ref) {
  final repo = ref.watch(repositoryProvider);
  return repo.watchTasks(userId: ref.watch(currentUserIdProvider));
});
