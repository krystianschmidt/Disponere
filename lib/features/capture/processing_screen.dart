import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'result_screen.dart';

class ProcessingScreen extends StatefulWidget {
  const ProcessingScreen({super.key});

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;
  int _step = 0; // 0=transcribing, 1=cleaning, 2=classifying

  static const _steps = [
    'Transkribieren',
    'Bereinigen',
    'Sortieren',
  ];

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
    _runSteps();
  }

  void _runSteps() async {
    for (var i = 0; i < _steps.length; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!mounted) return;
      setState(() => _step = i + 1);
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const ResultScreen()),
    );
  }

  @override
  void dispose() {
    _spinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _Spinner(controller: _spinCtrl),
            const SizedBox(height: 40),
            _StepList(currentStep: _step, steps: _steps),
            const SizedBox(height: 40),
            const Text('Alles geschieht lokal auf deinem Gerät',
                style: TextStyle(fontSize: 13, color: AppColors.textDim)),
          ],
        ),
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
          width: 64, height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.border, width: 2),
          ),
          child: CustomPaint(painter: _ArcPainter()),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromLTWH(0, 0, size.width, size.height),
      -0.5, 1.5, false, paint,
    );
  }

  @override
  bool shouldRepaint(CustomPainter old) => false;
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
                    width: 24, height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: done ? AppColors.offlineGreen : AppColors.border3,
                        width: 1.5,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        done ? '✓' : '${i + 1}',
                        style: TextStyle(
                          fontSize: 13,
                          color: done ? AppColors.offlineGreen : AppColors.textDim,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Text(steps[i],
                      style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w500,
                        color: done ? AppColors.offlineGreen : AppColors.text2,
                      )),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
