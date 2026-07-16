import 'dart:async';

import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';
import 'result_screen.dart';

/// Voller Ladeschirm (Transkribieren → Bereinigen → Sortieren →
/// Zusammenfassen). Der Fortschritt selbst lebt in [activeJobProvider] —
/// dieser Screen ist nur seine Anzeige und überlebt daher „Minimieren"
/// (Navigator.pop) unbeschadet: die Pipeline läuft im Hintergrund weiter.
///
/// Zwei Aufruf-Arten:
/// - Frisch gestartet: genau EINE Quelle ([audioPath] ODER [rawText])
///   angeben — startet einen neuen Job.
/// - Wiedereröffnet (Tipp auf die Job-Karte in Home/Journal): beide `null`,
///   zeigt nur den laufenden [activeJobProvider]-Zustand an.
class ProcessingScreen extends ConsumerStatefulWidget {
  const ProcessingScreen({
    super.key,
    this.audioPath,
    this.rawText,
    this.restrictCategoryId,
    this.restrictSubcategory,
  }) : assert(audioPath == null || rawText == null,
            'Nicht audioPath UND rawText zugleich angeben');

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
  bool _navigatedToResult = false;

  // Sobald der Nutzer minimiert hat, ist diese Screen-Instanz „tot": ihre
  // Route ist bereits am Zurückgehen (pop läuft, Element bleibt während der
  // Exit-Transition aber noch gemountet — ref.listen würde sonst WEITER
  // feuern und z. B. per pushReplacement auf eine bereits verlassene Route
  // navigieren, sobald der Job während der Transition fertig wird). Danach
  // reagiert dieser Screen auf keine Provider-Änderung mehr.
  bool _minimized = false;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat();
    if (widget.audioPath != null || widget.rawText != null) {
      // Controller-Referenz JETZT sichern (synchron, garantiert mounted) — der
      // eigentliche Start darf NICHT am mounted-Status dieses Screens hängen:
      // minimiert der Nutzer noch während des Anlauf-Delays (Navigator.pop
      // VOR dem `await` unten), darf die Aufnahme nicht lautlos verloren gehen
      // (das ist der ganze Sinn von „Minimieren" — der Job startet unabhängig
      // vom Screen). Ein `mounted`-Guard hier wäre ein Rückfall in die alte
      // Architektur, in der der Ladeprozess am Screen hing.
      final controller = ref.read(activeJobProvider.notifier);
      WidgetsBinding.instance.addPostFrameCallback((_) => _start(controller));
    }
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  Future<void> _start(ActiveJobController controller) async {
    // Seitenübergang erst flüssig auslaufen lassen, bevor die schwere
    // Transkription den Thread belastet — sonst ruckelt der Wechsel.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await controller.start(
      audioPath: widget.audioPath,
      rawText: widget.rawText,
      restrictCategoryId: widget.restrictCategoryId,
      restrictSubcategory: widget.restrictSubcategory,
    );
  }

  Future<void> _goToResult(ActiveJob job) async {
    final repo = ref.read(repositoryProvider);
    final recResult = await repo.getRecording(job.recordingId!);
    if (!mounted) return;
    if (recResult.isErr) {
      ref.read(activeJobProvider.notifier).setError(recResult.error);
      return;
    }
    final restrictCategory = job.restrictCategoryId == null
        ? null
        : job.categories.where((c) => c.id == job.restrictCategoryId).firstOrNull;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ResultScreen(
          recording: recResult.value,
          statements: job.statements,
          categories: job.categories,
          restrictCategory: restrictCategory,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ActiveJob?>(activeJobProvider, (prev, next) {
      if (_minimized) return;
      if (next == null) {
        // Job wurde von woanders verworfen/gespeichert (z. B. Discard aus dem
        // Ergebnis-Screen einer wiedereröffneten Karte) — Screen schließen.
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
        return;
      }
      if (!_navigatedToResult && next.done && next.error == null) {
        _navigatedToResult = true;
        unawaited(_goToResult(next));
      }
    });

    final job = ref.watch(activeJobProvider);

    if (job == null) {
      if (widget.audioPath == null && widget.rawText == null) {
        // Wiedereröffnet, aber kein Job (mehr) da — der Listener oben
        // schließt den Screen gleich (Job wurde inzwischen woanders beendet).
        return const SizedBox.shrink();
      }
      // Frischer Start: der Provider hat den Job im allerersten Frame noch
      // nicht gesetzt (Anlauf-Delay läuft noch) — sofort mit Schritt 0
      // zeigen, statt einen leeren Frame aufblitzen zu lassen.
      return _buildProcessing(
          context, step: 0, statements: const [], isText: widget.rawText != null);
    }

    if (job.error != null) {
      return _ProcessingError(
        error: job.error.toString(),
        // Nur clear() — der Listener oben schließt den Screen reaktiv über
        // den next==null-Zweig (ein zusätzliches Navigator.pop() hier würde
        // doppelt poppen, sobald der Listener ebenfalls reagiert).
        onBack: () => ref.read(activeJobProvider.notifier).clear(),
      );
    }

    return _buildProcessing(
        context, step: job.step, statements: job.statements, isText: job.isText);
  }

  Widget _buildProcessing(BuildContext context,
      {required int step, required List<Object> statements, required bool isText}) {
    final l10n = AppLocalizations.of(context)!;
    final steps = stepLabels(l10n, isText: isText);

    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MinimizeHeader(onMinimize: () {
                _minimized = true;
                Navigator.of(context).pop();
              }),
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _Spinner(controller: _spinCtrl),
                      const SizedBox(height: 40),
                      _StepList(currentStep: step, steps: steps),
                      const SizedBox(height: 40),
                      statements.isNotEmpty
                          ? Text(
                              l10n.statementsSorted(statements.length),
                              style: TextStyle(
                                  fontSize: 13, color: context.colors.accent),
                            )
                          : Text(
                              l10n.allLocalHint,
                              style: TextStyle(
                                  fontSize: 13, color: context.colors.textDim),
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

/// „Minimieren"-Kopfzeile: Kreis-Button (Chevron runter) + Label — schließt
/// nur diesen Screen, die Pipeline läuft in [activeJobProvider] weiter.
class _MinimizeHeader extends StatelessWidget {
  const _MinimizeHeader({required this.onMinimize});
  final VoidCallback onMinimize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          GestureDetector(
            key: const Key('minimizeButton'),
            onTap: onMinimize,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surface,
                border: Border.all(color: context.colors.border2),
              ),
              child: Icon(Icons.keyboard_arrow_down_rounded,
                  size: 20, color: context.colors.text2),
            ),
          ),
          const SizedBox(width: 10),
          Text(AppLocalizations.of(context)!.minimizeAction,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.colors.textMut)),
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
