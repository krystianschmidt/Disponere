import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'processing_screen.dart';

class RecordingScreen extends StatefulWidget {
  const RecordingScreen({super.key});

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  late final AnimationController _blinkCtrl;
  late final Animation<double> _blinkAnim;

  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

    _blinkCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
    _blinkAnim = Tween(begin: 1.0, end: 0.25).animate(_blinkCtrl);

    // simple elapsed timer via periodic Future
    _startTimer();
  }

  void _startTimer() async {
    while (mounted) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted) setState(() => _elapsedSeconds++);
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    _blinkCtrl.dispose();
    super.dispose();
  }

  String get _elapsed {
    final m = _elapsedSeconds ~/ 60;
    final s = _elapsedSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _stopRecording() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const ProcessingScreen()),
    );
  }

  void _cancelRecording() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            children: [
              _RecordingHeader(elapsed: _elapsed, blinkAnim: _blinkAnim),
              const SizedBox(height: 18),
              _LiveTranscriptArea(),
              const SizedBox(height: 16),
              _DetectedCategories(),
              const SizedBox(height: 18),
              _Waveform(controller: _waveCtrl),
              const SizedBox(height: 18),
              _RecordingControls(
                onCancel: _cancelRecording,
                onStop: _stopRecording,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingHeader extends StatelessWidget {
  const _RecordingHeader({required this.elapsed, required this.blinkAnim});
  final String elapsed;
  final Animation<double> blinkAnim;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          FadeTransition(
            opacity: blinkAnim,
            child: Container(
              width: 9, height: 9,
              decoration: const BoxDecoration(
                color: AppColors.coral, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 8),
          const Text('AUFNAHME',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600,
                  color: AppColors.textMut, letterSpacing: 0.5)),
          const Spacer(),
          Text(elapsed,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600,
                  color: AppColors.text2,
                  fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}

class _LiveTranscriptArea extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('LIVE-TRANSKRIPT',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600,
                      color: AppColors.textDim, letterSpacing: 0.5)),
              const SizedBox(width: 7),
              Container(width: 5, height: 5,
                  decoration: const BoxDecoration(
                    color: AppColors.offlineGreen, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              const Text('auf dem Gerät',
                  style: TextStyle(fontSize: 12, color: AppColors.textFaint)),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.inset,
                border: Border.all(color: AppColors.surface2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Text('Hört zu …',
                  style: TextStyle(
                      fontSize: 17, height: 1.7,
                      color: AppColors.textFaint,
                      fontStyle: FontStyle.italic)),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetectedCategories extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: const [
        Text('WIRD ERKANNT',
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600,
                color: AppColors.textDim, letterSpacing: 0.5)),
        SizedBox(height: 9),
        Text('Sortiert sich beim Stopp automatisch ein',
            style: TextStyle(fontSize: 14, color: AppColors.textFaint)),
      ],
    );
  }
}

class _Waveform extends StatelessWidget {
  const _Waveform({required this.controller});
  final AnimationController controller;

  static const _barCount = 36;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 34,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(_barCount, (i) {
              final phase = (i / _barCount) * 2 * math.pi;
              final raw = (math.sin(controller.value * 2 * math.pi + phase) + 1) / 2;
              final h = 4.0 + raw * 30;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Container(
                  width: 2.5,
                  height: h,
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}

class _RecordingControls extends StatelessWidget {
  const _RecordingControls({required this.onCancel, required this.onStop});
  final VoidCallback onCancel;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // cancel
        GestureDetector(
          onTap: onCancel,
          child: Container(
            width: 54, height: 54,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border2),
            ),
            child: const Icon(Icons.close_rounded, size: 22, color: AppColors.textMut),
          ),
        ),
        const SizedBox(width: 34),
        // stop
        GestureDetector(
          onTap: onStop,
          child: Container(
            width: 76, height: 76,
            decoration: const BoxDecoration(
              color: AppColors.coral,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(
                color: Color(0x80CF6A5C), blurRadius: 30, offset: Offset(0, 10))],
            ),
            child: Center(
              child: Container(
                width: 24, height: 24,
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 34),
        // pause placeholder
        Container(
          width: 54, height: 54,
          decoration: const BoxDecoration(shape: BoxShape.circle),
          child: const Icon(Icons.pause_rounded, size: 22, color: AppColors.textDim),
        ),
      ],
    );
  }
}
