import 'dart:math' as math;
import 'package:disponere/core/theme/app_palette.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';

/// Geführte Einführung (Design-Mockup: Onboarding) — 5 ANIMIERTE Schritte:
/// Sprechen (Puls + Wellenform) → Bereinigen (durchgestrichene Füllwörter →
/// klarer Satz) → Einsortieren (aufpoppende Kategorie-Tags) → Aufgaben
/// (Aufgabenkarte) → Privat (pulsierendes Schloss). [onDone] bei „Fertig"/
/// „Überspringen" (Aufrufer entscheidet: Shell/zurück + „gesehen"-Flag) → testbar.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

// 5 Schritte; Titel/Texte kommen lokalisiert aus den ARB-Dateien (Getter im State).
const _stepCount = 5;

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _pulse; // langsame Puls-Ringe / Schloss
  late final AnimationController _wave; // Wellenform
  int _step = 0;

  bool get _isLast => _step == _stepCount - 1;

  List<String> get _titles {
    final l10n = AppLocalizations.of(context)!;
    return [l10n.obTitle1, l10n.obTitle2, l10n.obTitle3, l10n.obTitle4, l10n.obTitle5];
  }

  List<String> get _texts {
    final l10n = AppLocalizations.of(context)!;
    return [l10n.obText1, l10n.obText2, l10n.obText3, l10n.obText4, l10n.obText5];
  }

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat();
    _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    _wave.dispose();
    super.dispose();
  }

  void _next() {
    if (_isLast) {
      widget.onDone();
    } else {
      setState(() => _step++);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 6, 28, 30),
          child: Column(
            children: [
              SizedBox(
                height: 38,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _isLast
                      ? const SizedBox.shrink()
                      : GestureDetector(
                          onTap: widget.onDone,
                          behavior: HitTestBehavior.opaque,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                            child: Text(AppLocalizations.of(context)!.skipLabel,
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.colors.textDim)),
                          ),
                        ),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  switchInCurve: Curves.easeOut,
                  transitionBuilder: (child, anim) => FadeTransition(opacity: anim, child: child),
                  child: SingleChildScrollView(
                    key: ValueKey(_step),
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 24),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 190),
                        child: Center(child: _stepVisual(_step)),
                      ),
                      const SizedBox(height: 30),
                      Text(_titles[_step],
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600,
                              letterSpacing: -0.4, color: context.colors.text)),
                      const SizedBox(height: 11),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(_texts[_step],
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 15.5, height: 1.55, color: context.colors.textMut)),
                      ),
                    ],
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < _stepCount; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _step ? 22 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _step ? context.colors.accent : context.colors.border3,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              GestureDetector(
                onTap: _next,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(color: context.colors.text, borderRadius: BorderRadius.circular(16)),
                  child: Text(
                      _isLast
                          ? AppLocalizations.of(context)!.letsGoLabel
                          : AppLocalizations.of(context)!.nextLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: context.colors.bg)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepVisual(int step) => switch (step) {
        0 => _SpeakViz(pulse: _pulse, wave: _wave),
        1 => const _CleanViz(),
        2 => const _SortViz(),
        3 => const _TaskViz(),
        _ => _PrivateViz(pulse: _pulse),
      };
}

// ── Schritt 1: Sprechen — Puls-Ringe um Mic + Wellenform ──────────────────────
class _SpeakViz extends StatelessWidget {
  const _SpeakViz({required this.pulse, required this.wave});
  final Animation<double> pulse;
  final Animation<double> wave;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 130, height: 130,
          child: AnimatedBuilder(
            animation: pulse,
            builder: (context, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  for (final phase in [0.0, 0.5])
                    _ring(context, (pulse.value + phase) % 1.0),
                  child!,
                ],
              );
            },
            child: Container(
              width: 108, height: 108,
              decoration: BoxDecoration(
                color: context.colors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.border3, width: 1.5),
              ),
              child: Icon(Icons.mic_rounded, size: 44, color: context.colors.accent),
            ),
          ),
        ),
        const SizedBox(height: 20),
        AnimatedBuilder(
          animation: wave,
          builder: (context, _) {
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (var i = 0; i < 5; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Container(
                      width: 4,
                      height: 8 + 22 * ((math.sin(wave.value * 2 * math.pi + i * 0.7) + 1) / 2),
                      decoration: BoxDecoration(
                        color: context.colors.accent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _ring(BuildContext context, double t) => Opacity(
        opacity: (0.4 * (1 - t)).clamp(0.0, 0.4),
        child: Transform.scale(
          scale: 1 + t * 1.0,
          child: Container(
            width: 108, height: 108,
            decoration: BoxDecoration(color: context.colors.accent, shape: BoxShape.circle),
          ),
        ),
      );
}

// ── Schritt 2: Bereinigen — Füllwörter durchgestrichen → klarer Satz ──────────
class _CleanViz extends StatelessWidget {
  const _CleanViz();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 15, height: 1.8, color: context.colors.textDim),
              children: [
                TextSpan(text: '${AppLocalizations.of(context)!.obCleanFillerA} ', style: TextStyle(decoration: TextDecoration.lineThrough, color: context.colors.textFaint)),
                TextSpan(text: '${AppLocalizations.of(context)!.obCleanKeepA} '),
                TextSpan(text: '${AppLocalizations.of(context)!.obCleanFillerB} ', style: TextStyle(decoration: TextDecoration.lineThrough, color: context.colors.textFaint)),
                TextSpan(text: '${AppLocalizations.of(context)!.obCleanKeepB} '),
                TextSpan(text: AppLocalizations.of(context)!.obCleanFillerA, style: TextStyle(decoration: TextDecoration.lineThrough, color: context.colors.textFaint)),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Icon(Icons.arrow_downward_rounded, size: 22, color: context.colors.textFaint),
          const SizedBox(height: 14),
          _rise(
            Text(AppLocalizations.of(context)!.obCleanResult,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, height: 1.5, fontWeight: FontWeight.w500, color: context.colors.textSoft)),
          ),
        ],
      ),
    );
  }
}

// ── Schritt 3: Einsortieren — farbiger Satz + aufpoppende Tags ────────────────
class _SortViz extends StatelessWidget {
  const _SortViz();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 16, height: 1.65, color: context.colors.textSoft),
              children: [
                TextSpan(text: AppLocalizations.of(context)!.obSortA),
                TextSpan(text: AppLocalizations.of(context)!.obSortB, style: TextStyle(color: Color(AppColors.catMentalHealth.toARGB32()), fontWeight: FontWeight.w600)),
                TextSpan(text: AppLocalizations.of(context)!.obSortC),
                TextSpan(text: AppLocalizations.of(context)!.obSortD, style: TextStyle(color: Color(AppColors.catWork.toARGB32()), fontWeight: FontWeight.w600)),
                TextSpan(text: AppLocalizations.of(context)!.obSortE),
              ],
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 9,
            runSpacing: 8,
            children: [
              _pop(0, _Tag(color: AppColors.catMentalHealth, label: AppLocalizations.of(context)!.obTagFeelings)),
              _pop(180, _Tag(color: AppColors.catWork, label: AppLocalizations.of(context)!.obTagWork)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Schritt 4: Aufgaben — Aufgabenkarte ───────────────────────────────────────
class _TaskViz extends StatelessWidget {
  const _TaskViz();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 250,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(AppLocalizations.of(context)!.obTaskSentence,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, height: 1.65, color: context.colors.textSoft)),
          const SizedBox(height: 18),
          _rise(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
              decoration: BoxDecoration(
                color: context.colors.surface,
                border: Border.all(color: context.colors.border),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(children: [
                Container(
                  width: 22, height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Color(AppColors.catWork.toARGB32()), width: 2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(AppLocalizations.of(context)!.obTaskItem,
                      style: TextStyle(fontSize: 15, color: context.colors.textSoft)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.catWork.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(AppLocalizations.of(context)!.obTaskBadge,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.catWork)),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Schritt 5: Privat — pulsierendes Schloss ──────────────────────────────────
class _PrivateViz extends StatelessWidget {
  const _PrivateViz({required this.pulse});
  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130, height: 130,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (context, child) {
          return Stack(alignment: Alignment.center, children: [
            Opacity(
              opacity: (0.3 * (1 - pulse.value)).clamp(0.0, 0.3),
              child: Transform.scale(
                scale: 1 + pulse.value * 0.9,
                child: Container(
                  width: 118, height: 118,
                  decoration: BoxDecoration(
                    color: AppColors.offlineGreen,
                    borderRadius: BorderRadius.circular(34),
                  ),
                ),
              ),
            ),
            child!,
          ]);
        },
        child: Container(
          width: 112, height: 112,
          decoration: BoxDecoration(
            color: context.colors.greenSurf,
            border: Border.all(color: context.colors.greenBorder),
            borderRadius: BorderRadius.circular(32),
          ),
          child: Icon(Icons.lock_rounded, size: 48, color: AppColors.offlineGreen),
        ),
      ),
    );
  }
}

// ── Kleinteile ────────────────────────────────────────────────────────────────

class _Tag extends StatelessWidget {
  const _Tag({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

// Einmaliger Einblend-/Aufsteig-Effekt beim Schrittwechsel.
Widget _rise(Widget child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOut,
      builder: (context, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, (1 - t) * 12), child: c),
      ),
      child: child,
    );

// Aufpoppen (Scale-Bounce) mit optionaler Verzögerung (ms).
Widget _pop(int delayMs, Widget child) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 400 + delayMs),
      curve: delayMs == 0 ? Curves.elasticOut : Interval(delayMs / (400 + delayMs), 1, curve: Curves.elasticOut),
      builder: (context, t, c) => Transform.scale(scale: t.clamp(0.0, 1.0), child: Opacity(opacity: t.clamp(0.0, 1.0), child: c)),
      child: child,
    );
