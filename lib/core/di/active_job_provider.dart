import 'dart:async';

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/l10n/app_localizations.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ladeprozess minimieren (Phase 2): der Pipeline-Fortschritt lebt hier statt
/// im `State` von `ProcessingScreen`, damit er die Navigation überlebt — der
/// Nutzer kann den Ladescreen wegtippen (Minimieren) und die App weiter
/// nutzen, während Transkription/Cleanup/Klassifikation im Hintergrund
/// weiterlaufen. `null` = kein Job aktiv.
class ActiveJob {
  const ActiveJob({
    required this.isText,
    required this.step,
    required this.statements,
    required this.categories,
    this.restrictCategoryId,
    this.error,
    this.recordingId,
  });

  /// Getippte Notiz (kein STT, „Transkribieren" entfällt) vs. Aufnahme.
  final bool isText;

  /// Aktueller Stufen-Index (Semantik wie das frühere `_step` in
  /// ProcessingScreen: 0 = erste Stufe aktiv, `totalSteps` = alles fertig).
  final int step;
  final List<Statement> statements;
  final List<Category> categories;
  final String? restrictCategoryId;
  final Object? error;

  /// Non-null erst nach `PipelineDone` — der Eintrag ist dann vollständig
  /// gespeichert und über `repositoryProvider.getRecording` abrufbar.
  final String? recordingId;

  bool get done => recordingId != null;

  int get totalSteps => isText ? 3 : 4;

  ActiveJob copyWith({
    int? step,
    List<Statement>? statements,
    Object? error,
    String? recordingId,
  }) =>
      ActiveJob(
        isText: isText,
        step: step ?? this.step,
        statements: statements ?? this.statements,
        categories: categories,
        restrictCategoryId: restrictCategoryId,
        error: error ?? this.error,
        recordingId: recordingId ?? this.recordingId,
      );
}

/// Stufen-Labels wie im (früheren) `_steps`-Getter von ProcessingScreen —
/// gemeinsam genutzt von ProcessingScreen und der Job-Karte (Home/Journal).
List<String> stepLabels(AppLocalizations l10n, {required bool isText}) => [
      if (!isText) l10n.stepTranscribe,
      l10n.stepClean,
      l10n.stepClassify,
      l10n.stepSummarize,
    ];

class ActiveJobController extends StateNotifier<ActiveJob?> {
  ActiveJobController(this._ref) : super(null);
  final Ref _ref;
  StreamSubscription<PipelineEvent>? _sub;

  /// Startet einen neuen Job. Genau EINE Quelle: [audioPath] ODER [rawText]
  /// (wie `ProcessingScreen` zuvor). TODO(phase2): ein zweiter Start während
  /// ein Job noch läuft ersetzt ihn hier stillschweigend (die alte Pipeline
  /// läuft ab dem Abbruch der Subscription nicht mehr weiter) — nebenläufige
  /// Jobs werden nicht verfolgt/eingereiht.
  Future<void> start({
    String? audioPath,
    String? rawText,
    String? restrictCategoryId,
    String? restrictSubcategory,
  }) async {
    assert((audioPath != null) != (rawText != null),
        'Entweder audioPath ODER rawText angeben');
    await _sub?.cancel();

    final isText = rawText != null;
    final repo = _ref.read(repositoryProvider);
    final userId = _ref.read(currentUserIdProvider);
    final catsResult = await repo.getCategories(userId: userId);
    final categories = catsResult.isErr ? const <Category>[] : catsResult.value;

    state = ActiveJob(
      isText: isText,
      step: 0,
      statements: const [],
      categories: categories,
      restrictCategoryId: restrictCategoryId,
    );

    final pipeline = _ref.read(pipelineProvider);
    final language = _ref.read(languageProvider);
    final stream = isText
        ? pipeline.runFromText(
            rawText: rawText,
            userId: userId,
            categories: categories,
            restrictCategoryId: restrictCategoryId,
            restrictSubcategory: restrictSubcategory,
            language: language,
          )
        : pipeline.run(
            audioPath: audioPath!,
            userId: userId,
            categories: categories,
            restrictCategoryId: restrictCategoryId,
            restrictSubcategory: restrictSubcategory,
            language: language,
          );

    // Bei Text-Eingabe ist „Transkribieren" nicht in der Liste → Stufen-Index
    // um 1 nach vorn schieben (wie zuvor in ProcessingScreen._run).
    final off = isText ? 1 : 0;
    _sub = stream.listen((event) {
      switch (event) {
        case PipelineStage(:final stage):
          final newStep = switch (stage) {
            ProcessingStatus.transcribing => 0,
            ProcessingStatus.cleaning => 1 - off,
            ProcessingStatus.classifying => 2 - off,
            ProcessingStatus.summarizing => 3 - off,
            _ => state?.step ?? 0,
          };
          state = state?.copyWith(step: newStep);
        case PipelineStatementReady(:final statement):
          state = state?.copyWith(
              statements: [...?state?.statements, statement]);
        case PipelineError(:final stage, :final error):
          if (stage == ProcessingStatus.transcribing) {
            // Fataler Fehler: kein PipelineDone folgt danach.
            state = state?.copyWith(error: error);
          } else {
            // Nicht-fatale Stufen-Fehler (Cleanup/Classify): die Pipeline
            // fällt auf Rohtext/ohne-Kategorie zurück — nicht stumm bleiben.
            vlog('[ActiveJob] Stufen-Fehler ($stage), fahre mit Fallback fort: $error');
          }
        case PipelineDone(:final recordingId):
          state = state?.copyWith(
              step: state!.totalSteps, recordingId: recordingId);
      }
    }, onError: (Object e) {
      state = state?.copyWith(error: e);
    });
  }

  /// Setzt einen Fehler nachträglich (z. B. wenn das Laden des fertigen
  /// Eintrags nach `PipelineDone` fehlschlägt).
  void setError(Object error) => state = state?.copyWith(error: error);

  /// Job abgeschlossen (gespeichert/verworfen) — Karte verschwindet aus
  /// Home/Journal, der fertige Eintrag zeigt sich fortan normal.
  void clear() {
    unawaited(_sub?.cancel());
    _sub = null;
    state = null;
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }
}

final activeJobProvider =
    StateNotifierProvider<ActiveJobController, ActiveJob?>((ref) {
  return ActiveJobController(ref);
});
