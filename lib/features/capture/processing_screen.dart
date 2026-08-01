import 'dart:async';
import 'dart:io';

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'result_screen.dart';

/// Voller Ladeschirm (Transkribieren → Bereinigen → Sortieren →
/// Zusammenfassen). Der Fortschritt selbst lebt in [activeJobProvider] —
/// dieser Screen ist nur die Anzeige EINES Jobs und überlebt daher
/// „Minimieren" (Navigator.pop) unbeschadet: die Pipeline läuft im
/// Hintergrund weiter, weitere Aufnahmen reihen sich als Queue dahinter.
///
/// Zwei Aufruf-Arten:
/// - Frisch gestartet: genau EINE Quelle ([audioPath] ODER [rawText])
///   angeben — reiht einen neuen Job ein und zeigt ihn.
/// - Wiedereröffnet (Tipp auf eine Job-Karte in Home/Journal): [jobId]
///   angeben — zeigt genau diesen Job.
class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({
    super.key,
    this.audioPath,
    this.rawText,
    this.language,
    this.restrictCategoryId,
    this.restrictSubcategory,
    this.jobId,
  }) : assert(
         audioPath == null || rawText == null,
         'Nicht audioPath UND rawText zugleich angeben',
       );

  final String? audioPath;
  final String? rawText;

  /// Verarbeitungssprache DIESER Aufnahme/Notiz — vom Aufrufer (Recording-/
  /// TypingScreen) beim Start eingefangen, NICHT hier live nachgelesen (sonst
  /// würde ein späterer Sprachwechsel, während der Job minimiert/in der Queue
  /// wartet, die Verarbeitung dieses Jobs verändern). Fällt auf die aktuelle
  /// App-Sprache zurück, falls kein Aufrufer sie mitgibt (Tests/Altfälle).
  final String? language;

  /// Optional: nur diese Kategorie berücksichtigen („Auf Kategorie beschränken").
  final String? restrictCategoryId;

  /// Optionale Unterkategorie der Beschränkung — auf die zugeordneten Statements.
  final String? restrictSubcategory;

  /// Wiedereröffnung: die anzuzeigende Job-ID (statt einen neuen zu starten).
  final String? jobId;

  @override
  ConsumerState<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends ConsumerState<ProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  bool _navigatedToResult = false;

  /// Der Job, den dieser Screen anzeigt. Bei frischem Start wird er in
  /// [initState] synchron eingereiht (garantiert vorhanden — kein Datenverlust,
  /// egal wie schnell minimiert wird); bei Wiedereröffnung = [widget.jobId].
  String? _jobId;

  // Sobald der Nutzer minimiert hat, ist diese Screen-Instanz „tot": ihre
  // Route ist bereits am Zurückgehen (pop läuft, Element bleibt während der
  // Exit-Transition aber noch gemountet — ref.listen würde sonst WEITER
  // feuern und z. B. per pushReplacement auf eine bereits verlassene Route
  // navigieren, sobald der Job während der Transition fertig wird). Danach
  // reagiert dieser Screen auf keine Provider-Änderung mehr.
  bool _minimized = false;
  bool _enqueueing = false;
  bool _inputTransferred = false;
  Object? _anchorError;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
    if (widget.jobId != null) {
      _jobId = widget.jobId;
      _inputTransferred = true;
    } else if (widget.audioPath != null || widget.rawText != null) {
      // Einreihen erst NACH dem Frame (Riverpod verbietet Provider-Änderungen
      // während das Widget baut). Der Callback feuert noch im selben Frame —
      // also bevor der Nutzer minimieren kann — und die Controller-Referenz ist
      // synchron gesichert, sodass das Einreihen NICHT am mounted-Status hängt:
      // die Aufnahme geht auch dann nicht verloren, wenn sofort minimiert wird.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_enqueueFresh());
      });
    }
  }

  Future<void> _enqueueFresh() async {
    if (_enqueueing || _inputTransferred) return;
    if (mounted) {
      setState(() {
        _enqueueing = true;
        _anchorError = null;
      });
    } else {
      _enqueueing = true;
    }
    final result = await ref
        .read(activeJobProvider.notifier)
        .enqueue(
          audioPath: widget.audioPath,
          rawText: widget.rawText,
          language: widget.language ?? ref.read(languageProvider),
          restrictCategoryId: widget.restrictCategoryId,
          restrictSubcategory: widget.restrictSubcategory,
        );
    _enqueueing = false;
    if (result.isOk) {
      // Ab diesem Moment besitzt der Active Job den Eingang; auch wenn der
      // Screen während des awaits abgebaut wurde, darf dispose ihn nicht löschen.
      _inputTransferred = true;
      _jobId = result.value;
      if (mounted) setState(() {});
      return;
    }
    if (mounted) {
      setState(() => _anchorError = result.error);
    } else {
      // dispose hat die WAV während des noch offenen Writes bewusst nicht
      // gelöscht. Nach dem Err bleibt kein künftiger Besitzer mehr übrig.
      _deleteOwnedAudio();
    }
  }

  /// Frischer Start, bei dem das Einreihen (post-frame) noch aussteht?
  bool get _pendingFreshStart =>
      _jobId == null &&
      widget.jobId == null &&
      (widget.audioPath != null || widget.rawText != null);

  @override
  void dispose() {
    // Während enqueue() auf den Anchor-Write wartet, ist der Ausgang noch
    // unbekannt: Bei Ok übernimmt der Job, bei Err räumt _enqueueFresh auf.
    // Vorzeitiges Löschen hier ließe einen erfolgreichen Job ohne WAV starten.
    if (!_inputTransferred && !_enqueueing) _deleteOwnedAudio();
    _spinCtrl.dispose();
    super.dispose();
  }

  void _deleteOwnedAudio() {
    if (_inputTransferred || widget.audioPath == null) return;
    try {
      final file = File(widget.audioPath!);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {
      /* best-effort; Bootstrap-Orphan-Cleanup bleibt Fallback */
    }
  }

  ActiveJob? _job(List<ActiveJob> jobs) {
    for (final j in jobs) {
      if (j.id == _jobId) return j;
    }
    return null;
  }

  Future<void> _goToResult(ActiveJob job) async {
    final repo = ref.read(repositoryProvider);
    final recResult = await repo.getRecording(job.recordingId!);
    if (!mounted) return;
    if (recResult.isErr) {
      // Der nächste erfolgreiche `done`-Übergang nach controllerseitigem Retry
      // darf genau einen neuen Ergebnis-Read auslösen.
      _navigatedToResult = false;
      ref.read(activeJobProvider.notifier).setError(job.id, recResult.error);
      return;
    }
    final restrictCategory = job.restrictCategoryId == null
        ? null
        : job.categories
              .where((c) => c.id == job.restrictCategoryId)
              .firstOrNull;
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => ResultScreen(
            jobId: job.id,
            recording: recResult.value,
            statements: job.statements,
            categories: job.categories,
            restrictCategory: restrictCategory,
          ),
        ),
      ),
    );
  }

  // Abbrechen (Nutzer): kurze Rückfrage (die Verarbeitung + das Rohtranskript
  // gehen verloren), dann den Job WIRKLICH abbrechen (Pipeline stoppen +
  // Teil-Eintrag löschen) und den Ladeschirm schließen.
  Future<void> _confirmCancel(String id) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text(l10n.discardRecordingTitle),
        content: Text(l10n.discardRecordingBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              l10n.keepEditing,
              style: TextStyle(color: context.colors.text2),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.discard, style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // Screen darf nicht mehr auf Provider-Änderungen reagieren (der cancel
    // entfernt den Job → der Listener würde sonst zusätzlich poppen).
    _minimized = true;
    unawaited(ref.read(activeJobProvider.notifier).cancel(id));
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
  }

  Future<void> _retryJob(String id) async {
    // Der Controller besitzt die Retry-Zustandsmaschine und stellt bei einem
    // Read-Fehler selbst den sichtbaren Fehlerzustand wieder her.
    await ref.read(activeJobProvider.notifier).retry(id);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<List<ActiveJob>>(activeJobProvider, (prev, next) {
      if (_minimized) return;
      // Frischer Start: bis das (post-frame) eingereihte Job-ID übernommen ist,
      // hat dieser Screen noch keinen Job adoptiert — nicht reagieren (sonst
      // würde die enqueue-Benachrichtigung, die noch VOR `setState(_jobId=…)`
      // synchron feuert, den Screen fälschlich als „Job weg" schließen).
      if (_jobId == null) return;
      final job = _job(next);
      if (job == null) {
        // Job wurde von woanders verworfen/gespeichert (z. B. Discard aus dem
        // Ergebnis-Screen einer wiedereröffneten Karte) — Screen schließen.
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        return;
      }
      if (!_navigatedToResult &&
          job.status == JobStatus.done &&
          job.error == null) {
        _navigatedToResult = true;
        unawaited(_goToResult(job));
      }
    });

    final job = _job(ref.watch(activeJobProvider));

    if (_anchorError != null) {
      return _ProcessingError(
        error: _anchorError.toString(),
        onBack: () => Navigator.of(context).pop(),
        onRetry: () => unawaited(_enqueueFresh()),
      );
    }

    if (job == null) {
      if (_pendingFreshStart) {
        return _buildAnchoring(context);
      }
      // Wiedereröffnet, aber kein Job (mehr) da — der Listener oben schließt
      // den Screen gleich (Job wurde inzwischen woanders beendet).
      return const SizedBox.shrink();
    }

    if (job.status == JobStatus.error) {
      return _ProcessingError(
        error: job.error.toString(),
        // Zurück minimiert den Fehler nur: die Karte und ihr Recovery-Anker
        // bleiben sichtbar und können erneut geöffnet werden.
        onBack: () {
          _minimized = true;
          Navigator.of(context).pop();
        },
        onRetry: () => unawaited(_retryJob(job.id)),
      );
    }

    return _buildProcessing(context, job);
  }

  Widget _buildAnchoring(BuildContext context) => Scaffold(
    backgroundColor: context.colors.bg,
    body: SafeArea(
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Spinner(controller: _spinCtrl),
            const SizedBox(height: 28),
            Text(
              widget.rawText != null
                  ? AppLocalizations.of(context)!.stepClean
                  : AppLocalizations.of(context)!.stepTranscribe,
              style: TextStyle(color: context.colors.text2),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildProcessing(BuildContext context, ActiveJob job) {
    final l10n = AppLocalizations.of(context)!;
    final steps = stepLabels(l10n, isText: job.isText);
    final waiting =
        job.status == JobStatus.queued || job.status == JobStatus.retrying;

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MinimizeHeader(
                onMinimize: () {
                  _minimized = true;
                  Navigator.of(context).pop();
                },
                onCancel: () => _confirmCancel(job.id),
              ),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Spinner(controller: _spinCtrl),
                      const SizedBox(height: 40),
                      _StepList(currentStep: job.step, steps: steps),
                      const SizedBox(height: 40),
                      Text(
                        waiting
                            ? l10n.jobQueuedSubtitle
                            : job.statements.isNotEmpty
                            ? l10n.statementsSorted(job.statements.length)
                            : l10n.allLocalHint,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: !waiting && job.statements.isNotEmpty
                              ? context.colors.accent
                              : context.colors.textDim,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sub-Widgets ───────────────────────────────────────────────────────────────

/// „Minimieren"-Kopfzeile: links Kreis-Button (Chevron runter) + Label —
/// schließt nur diesen Screen, die Pipeline läuft in [activeJobProvider] weiter.
/// Rechts „Abbrechen" — stoppt die Verarbeitung wirklich (mit Rückfrage). Beide
/// Steuerungen sitzen bewusst hier zusammen (nicht auf der Job-Karte in der
/// Liste — das wäre überladen).
class _MinimizeHeader extends StatelessWidget {
  const _MinimizeHeader({required this.onMinimize, required this.onCancel});
  final VoidCallback onMinimize;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          PressableScale(
            key: const Key('minimizeButton'),
            scale: 0.9,
            onTap: onMinimize,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surface,
                border: Border.all(color: context.colors.border2),
              ),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: context.colors.text2,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            AppLocalizations.of(context)!.minimizeAction,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textMut,
            ),
          ),
          const Spacer(),
          PressableScale(
            key: const Key('cancelJobButton'),
            scale: 0.94,
            onTap: onCancel,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: context.colors.surface,
                border: Border.all(color: context.colors.border2),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                AppLocalizations.of(context)!.cancel,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.coral,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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
          final active = i == currentStep - 1 || (currentStep == 0 && i == 0);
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
                    child: Text(
                      steps[i],
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: done
                            ? AppColors.offlineGreen
                            : context.colors.text2,
                      ),
                    ),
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
  const _ProcessingError({
    required this.error,
    required this.onBack,
    this.onRetry,
  });
  final String error;
  final VoidCallback onBack;
  final VoidCallback? onRetry;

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
              Icon(
                Icons.error_outline_rounded,
                size: 48,
                color: AppColors.coral,
              ),
              const SizedBox(height: 20),
              Text(
                AppLocalizations.of(context)!.processingFailed,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: context.colors.text,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: context.colors.textMut,
                ),
              ),
              const SizedBox(height: 32),
              if (onRetry != null) ...[
                GestureDetector(
                  onTap: onRetry,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    decoration: BoxDecoration(
                      color: context.colors.accent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      AppLocalizations.of(context)!.retryLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: context.colors.bg,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              GestureDetector(
                onTap: onBack,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  decoration: BoxDecoration(
                    border: Border.all(color: context.colors.border3),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.backLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: context.colors.text,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
