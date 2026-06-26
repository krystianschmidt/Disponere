import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'processing_screen.dart';

class TypingScreen extends StatefulWidget {
  const TypingScreen({super.key});

  @override
  State<TypingScreen> createState() => _TypingScreenState();
}

class _TypingScreenState extends State<TypingScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasText => _controller.text.trim().isNotEmpty;

  void _submit() {
    if (!_hasText) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const ProcessingScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // header
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      child: Row(
                        children: const [
                          Icon(Icons.chevron_left_rounded, size: 22, color: AppColors.textMut),
                          Text('Abbrechen',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                                  color: AppColors.textMut)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        border: Border.all(color: AppColors.border2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        children: const [
                          Icon(Icons.keyboard_rounded, size: 14, color: AppColors.textMut),
                          SizedBox(width: 6),
                          Text('Tippen',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                                  color: AppColors.textMut)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              const Text('Was möchtest du festhalten?',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w600,
                      letterSpacing: -0.3, color: AppColors.text)),
              const SizedBox(height: 16),
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: const TextStyle(fontSize: 17, height: 1.6, color: AppColors.text),
                  decoration: InputDecoration(
                    hintText: 'Tippe deine Notiz … sie wird automatisch bereinigt und einsortiert.',
                    hintStyle: const TextStyle(
                        fontSize: 17, height: 1.6, color: AppColors.textFaint),
                    filled: true,
                    fillColor: AppColors.inset,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: AppColors.surface2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: AppColors.surface2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: AppColors.border3),
                    ),
                    contentPadding: const EdgeInsets.all(18),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: const [
                  Icon(Icons.schedule_rounded, size: 15, color: AppColors.textDim),
                  SizedBox(width: 6),
                  Text('Wird beim Speichern auf dem Gerät sortiert',
                      style: TextStyle(fontSize: 13, color: AppColors.textDim)),
                ],
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _hasText ? _submit : null,
                child: AnimatedOpacity(
                  opacity: _hasText ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: AppColors.text,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Text('Sortieren & speichern',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                            color: AppColors.onAccent)),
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
