import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/pipeline/pipeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'result_screen.dart';

// TODO(perf): Verarbeitung in den Hintergrund verschiebbar machen — der Nutzer
//   soll den Ladescreen wegtippen und die App weiter nutzen können, während
//   Transkription/Cleanup/Klassifikation weiterlaufen (Notification/Badge bei
//   Fertigstellung). Zusätzlich Transkription in ein Isolate (läuft aktuell auf
//   dem Main-Isolate → UI blockiert). Zeiten je Stufe stehen jetzt im Log
//   ([Pipeline] Zeit(ms): …) — damit lässt sich die Regression eingrenzen.
class ProcessingScreen extends ConsumerStatefulWidget {
  /// Genau EINE Quelle: [audioPath] (Aufnahme → Stufe 1 STT) ODER [rawText]
  /// (getippte Notiz → direkt Stufe 2, Pipeline `runFromText`).
  const ProcessingScreen({
    super.key,
    this.audioPath,
    this.rawText,
    this.restrictCategoryId,
    this.restrictSubcategory,
  }) : assert((audioPath != null) != (rawText != null),
            'Entweder audioPath ODER rawText angeben');

  final String? audioPath;
  final String? rawText;

  /// Optional: nur diese Kategorie berücksichtigen („Auf Kategorie beschränken").
  final String? restrictCategoryId;

  /// Optionale Unterkategorie der Beschränkung — auf die zugeordneten Statements.
  final String? restrictSubcategory;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;

  // currentStep semantics wie im Original:
  // 0 = erster Schritt aktiv (via hack im _StepList),
  // i = Schritt i-1 fertig / Schritt i läuft, _steps.length = alles fertig.
  // Bei Text-Eingabe entfällt „Transkribieren" (Pipeline startet bei Stufe 2).
  int _step = 0;
  final List<Statement> _statements = [];
  List<Category> _categories = [];
  Object? _error;

  late final bool _isText = widget.rawText != null;
  // Getter statt Feld: braucht den BuildContext für die Lokalisierung.
  List<String> get _steps {
    final l10n = AppLocalizations.of(context)!;
    return [
      if (!_isText) l10n.stepTranscribe,
      l10n.stepClean, l10n.stepClassify, l10n.stepSummarize,
    ];
  }

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    try {
      // Seitenübergang erst flüssig auslaufen lassen, bevor die schwere
      // Transkription den Thread belastet — sonst ruckelt der Wechsel.
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;

      final repo = ref.read(repositoryProvider);
      final userId = ref.read(currentUserIdProvider);
      final catsResult = await repo.getCategories(userId: userId);
      if (!mounted) return;
      if (catsResult.isErr) throw catsResult.error;
      _categories = catsResult.value;

      final pipeline = ref.read(pipelineProvider);
      // Verarbeitungssprache = aktuelle Einstellung (wird am Recording
      // persistiert; rückwirkende Schritte nutzen recording.language).
      final language = ref.read(languageProvider);
      final stream = _isText
          ? pipeline.runFromText(
              rawText: widget.rawText!,
              userId: userId,
              categories: _categories,
              restrictCategoryId: widget.restrictCategoryId,
              restrictSubcategory: widget.restrictSubcategory,
              language: language,
            )
          : pipeline.run(
              audioPath: widget.audioPath!,
              userId: userId,
              categories: _categories,
              restrictCategoryId: widget.restrictCategoryId,
              restrictSubcategory: widget.restrictSubcategory,
              language: language,
            );

      // Bei Text-Eingabe ist „Transkribieren" nicht in der Liste → Stufen-Index
      // um 1 nach vorn schieben.
      final off = _isText ? 1 : 0;
      await for (final event in stream) {
        if (!mounted) return;
        switch (event) {
          case PipelineStage(:final stage):
            setState(() {
              _step = switch (stage) {
                ProcessingStatus.transcribing => 0,
                ProcessingStatus.cleaning => 1 - off,
                ProcessingStatus.classifying => 2 - off,
                ProcessingStatus.summarizing => 3 - off,
                _ => _step,
              };
            });
          case PipelineStatementReady(:final statement):
            setState(() => _statements.add(statement));
          case PipelineError(:final stage, :final error):
            // Transkriptions-Fehler: kein PipelineDone folgt → fatal
            if (stage == ProcessingStatus.transcribing) {
              setState(() => _error = error);
              return;
            }
            // Nicht-fatale Stufen-Fehler (Cleanup/Classify): die Pipeline fällt
            // auf Rohtext/ohne-Kategorie zurück — hier NICHT stumm bleiben
            // (Kontrakt: Fehler laut), mindestens fürs Geräte-Debugging loggen.
            vlog('[Processing] Stufen-Fehler ($stage), fahre mit Fallback fort: $error');
          case PipelineDone(:final recordingId):
            setState(() => _step = _steps.length);
            await _navigateToResult(recordingId);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _navigateToResult(String recordingId) async {
    final repo = ref.read(repositoryProvider);
    final recResult = await repo.getRecording(recordingId);
    if (!mounted) return;
    if (recResult.isErr) {
      setState(() => _error = recResult.error);
      return;
    }
    final restrictCategory = widget.restrictCategoryId == null
        ? null
        : _categories.where((c) => c.id == widget.restrictCategoryId).firstOrNull;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          recording: recResult.value,
          statements: _statements,
          categories: _categories,
          restrictCategory: restrictCategory,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return _ProcessingError(
        error: _error.toString(),
        onBack: () => Navigator.of(context).pop(),
      );
    }
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Spinner(controller: _spinCtrl),
            const SizedBox(height: 40),
            _StepList(currentStep: _step, steps: _steps),
            const SizedBox(height: 40),
            _statements.isNotEmpty
                ? Text(
                    AppLocalizations.of(context)!
                        .statementsSorted(_statements.length),
                    style: TextStyle(
                        fontSize: 13, color: context.colors.accent),
                  )
                : Text(
                    AppLocalizations.of(context)!.allLocalHint,
                    style: TextStyle(fontSize: 13, color: context.colors.textDim),
                  ),
          ],
        ),
      ),
    );
  }
}

// ── Sub-Widgets ───────────────────────────────────────────────────────────────

class _Spinner extends StatelessWidget {
  const _Spinner({required this.controller});
  final AnimationController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Transform.rotate(
        angle: controller.value * 2 * 3.14159,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: context.colors.border, width: 2),
          ),
          child: CustomPaint(painter: _ArcPainter(context.colors.accent)),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromLTWH(0, 0, size.width, size.height),
      -0.5,
      1.5,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}

class _StepList extends StatelessWidget {
  const _StepList({required this.currentStep, required this.steps});
  final int currentStep;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      child: Column(
        children: List.generate(steps.length, (i) {
          final done = i < currentStep;
          final active =
              i == currentStep - 1 || (currentStep == 0 && i == 0);
          final opacity = done || active ? 1.0 : 0.35;

          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Opacity(
              opacity: opacity,
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: done
                            ? AppColors.offlineGreen
                            : context.colors.border3,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        done ? '✓' : '${i + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          color: done
                              ? AppColors.offlineGreen
                              : context.colors.textDim,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  // Expanded: langer Schrittname („Zusammenfassen") darf die
                  // 260-px-Liste nicht sprengen (Test-Font ist breiter).
                  Expanded(
                    child: Text(steps[i],
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color:
                              done ? AppColors.offlineGreen : context.colors.text2,
                        )),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _ProcessingError extends StatelessWidget {
  const _ProcessingError({required this.error, required this.onBack});
  final String error;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline_rounded,
                  size: 48, color: AppColors.coral),
              const SizedBox(height: 20),
              Text(AppLocalizations.of(context)!.processingFailed,
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: context.colors.text)),
              const SizedBox(height: 12),
              Text(error,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: context.colors.textMut)),
              const SizedBox(height: 32),
              GestureDetector(
                onTap: onBack,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    border: Border.all(color: context.colors.border3),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(AppLocalizations.of(context)!.backLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.colors.text)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
