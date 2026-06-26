import 'package:disponere/core/db/database.dart';
import 'package:disponere/data/classifier/embedding_classifier.dart';
import 'package:disponere/data/cleanup/gemma_cleanup_service.dart';
import 'package:disponere/data/repository/powersync_journal_repository.dart';
import 'package:disponere/data/transcription/sherpa_transcription_service.dart';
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
