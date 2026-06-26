import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/services/classifier.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:disponere/domain/services/journal_repository.dart';
import 'package:disponere/domain/services/transcription_service.dart';
import 'package:uuid/uuid.dart';

sealed class PipelineEvent {
  const PipelineEvent();
}

final class PipelineStage extends PipelineEvent {
  const PipelineStage(this.stage);
  final ProcessingStatus stage;
}

final class PipelineStatementReady extends PipelineEvent {
  const PipelineStatementReady(this.statement);
  final Statement statement;
}

final class PipelineError extends PipelineEvent {
  const PipelineError(this.stage, this.error);
  final ProcessingStatus stage;
  final Object error;
}

final class PipelineDone extends PipelineEvent {
  const PipelineDone(this.recordingId);
  final String recordingId;
}

class JournalPipeline {
  const JournalPipeline({
    required this.transcription,
    required this.cleanup,
    required this.classifier,
    required this.repository,
  });

  final TranscriptionService transcription;
  final CleanupService cleanup;
  final Classifier classifier;
  final JournalRepository repository;

  static const _uuid = Uuid();

  /// Schwelle für den Confidence-Gap (Top-1↔Top-2). Liegt der Gap darunter,
  /// markiert die UI die Aussage zur Bestätigung („nachfragen"). Aus Spike 3:
  /// dort lagen alle Fehlklassifikationen unter ~0.015. In Phase 1 gegen einen
  /// größeren gelabelten Satz feinkalibrieren.
  static const lowConfidenceThreshold = 0.05;

  Stream<PipelineEvent> run({
    required String audioPath,
    required String userId,
    required List<Category> categories,
  }) async* {
    final recordingId = _uuid.v4();
    final now = DateTime.now();

    // --- Stufe 2: Transkription ---
    yield const PipelineStage(ProcessingStatus.transcribing);
    final transcriptResult = await transcription.transcribe(audioPath);
    if (transcriptResult.isErr) {
      yield PipelineError(ProcessingStatus.transcribing, transcriptResult.error);
      return;
    }
    final rawTranscript = transcriptResult.value;

    // Rohtranskript SOFORT persistieren — danach darf nichts mehr verloren gehen
    final recording = Recording(
      id: recordingId,
      userId: userId,
      createdAt: now,
      updatedAt: now,
      audioPath: audioPath,
      rawTranscript: rawTranscript,
      status: ProcessingStatus.cleaning,
    );
    final saveResult = await repository.saveRecording(recording);
    if (saveResult.isErr) {
      yield PipelineError(ProcessingStatus.transcribing, saveResult.error);
      return;
    }

    // --- Stufe 3: Cleanup & Segmentierung ---
    yield const PipelineStage(ProcessingStatus.cleaning);
    final cleanupResult = await cleanup.cleanAndSegment(rawTranscript);
    if (cleanupResult.isErr) {
      // Transkript ist gesichert — Fehler melden, aber nicht abbrechen
      yield PipelineError(ProcessingStatus.cleaning, cleanupResult.error);
      yield PipelineDone(recordingId);
      return;
    }
    final segments = cleanupResult.value.isEmpty
        ? [rawTranscript] // Fallback: ganzes Transkript als eine Aussage
        : cleanupResult.value;

    // --- Stufe 4: Klassifikation ---
    yield const PipelineStage(ProcessingStatus.classifying);
    await classifier.warmUp(categories);
    for (var i = 0; i < segments.length; i++) {
      final classResult = await classifier.classify(segments[i], categories);
      if (classResult.isErr) {
        yield PipelineError(ProcessingStatus.classifying, classResult.error);
        continue; // nächste Aussage versuchen
      }
      final cr = classResult.value;
      // Bei Erstellung ist nie etwas „vom Nutzer bestätigt" — das setzt erst die
      // User-Korrektur. Ob nachgefragt werden soll, leitet die UI aus
      // confidence < lowConfidenceThreshold ab (kein separates DB-Feld nötig).
      final stmt = Statement(
        id: _uuid.v4(),
        recordingId: recordingId,
        userId: userId,
        text: segments[i],
        categoryId: cr.categoryId,
        confidence: cr.confidence,
        userConfirmed: false,
        orderIndex: i,
        createdAt: now,
        updatedAt: now,
      );
      await repository.saveStatement(stmt);
      yield PipelineStatementReady(stmt); // live in die UI
    }

    yield PipelineDone(recordingId);
  }
}
