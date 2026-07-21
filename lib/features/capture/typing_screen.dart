import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:disponere/core/lang/language_controller.dart';
import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:disponere/l10n/app_localizations.dart';

import '../../domain/models/category.dart';
import 'processing_screen.dart';
import 'recording_language_chip.dart';

/// Tipp-Eingabe (Home-Fan „Tippen"): der getippte Text ist ein fertiges
/// Roh-Transkript und läuft durch die Pipeline ab Stufe 2 (Cleanup →
/// Klassifikation → Zusammenfassung) — ohne STT, sonst identisch zur Aufnahme.
class TypingScreen extends ConsumerStatefulWidget {
  const TypingScreen({super.key, this.restrictCategory, this.restrictSubcategory});

  /// Optional: Eintrag auf diese Kategorie beschränken (wie bei der Aufnahme).
  final Category? restrictCategory;

  /// Optionale Unterkategorie der Beschränkung.
  final String? restrictSubcategory;

  @override
  ConsumerState<TypingScreen> createState() => _TypingScreenState();
}

class _TypingScreenState extends ConsumerState<TypingScreen> {
  final _controller = TextEditingController();
  // Verarbeitungssprache dieser Notiz — beim Öffnen aus der App-Sprache
  // initialisiert, aber über den Sprach-Chip temporär umstellbar (nur für diese
  // Notiz). Daher mutable, nicht final.
  late String _language;

  @override
  void initState() {
    super.initState();
    // Verarbeitungssprache dieser Notiz — einmal beim Öffnen gelesen (wie bei
    // der Aufnahme), damit ein späterer Sprachwechsel diese Notiz nicht mehr
    // verändert, falls sie minimiert/in der Queue verarbeitet wird.
    _language = ref.read(languageProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _hasText => _controller.text.trim().isNotEmpty;

  void _submit() {
    if (!_hasText) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ProcessingScreen(
          rawText: _controller.text,
          language: _language,
          restrictCategoryId: widget.restrictCategory?.id,
          restrictSubcategory: widget.restrictSubcategory,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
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
                        children: [
                          Icon(Icons.chevron_left_rounded, size: 22, color: context.colors.textMut),
                          Text(AppLocalizations.of(context)!.cancel,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500,
                                  color: context.colors.textMut)),
                        ],
                      ),
                    ),
                    const Spacer(),
                    RecordingLanguageChip(
                      language: _language,
                      scopeLabel:
                          AppLocalizations.of(context)!.recordingLangScopeNote,
                      alignEnd: true,
                      onChanged: (code) => setState(() => _language = code),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        border: Border.all(color: context.colors.border2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.keyboard_rounded, size: 14, color: context.colors.textMut),
                          SizedBox(width: 6),
                          Text(AppLocalizations.of(context)!.typeAction,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                                  color: context.colors.textMut)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(AppLocalizations.of(context)!.typingTitle,
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w600,
                      letterSpacing: -0.3, color: context.colors.text)),
              const SizedBox(height: 16),
              Expanded(
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  style: TextStyle(fontSize: 17, height: 1.6, color: context.colors.text),
                  decoration: InputDecoration(
                    hintText: AppLocalizations.of(context)!.typingHint,
                    hintStyle: TextStyle(
                        fontSize: 17, height: 1.6, color: context.colors.textFaint),
                    filled: true,
                    fillColor: context.colors.inset,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: context.colors.surface2),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: context.colors.surface2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: context.colors.border3),
                    ),
                    contentPadding: const EdgeInsets.all(18),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 15, color: context.colors.textDim),
                  SizedBox(width: 6),
                  Text(AppLocalizations.of(context)!.typingSortHint,
                      style: TextStyle(fontSize: 13, color: context.colors.textDim)),
                ],
              ),
              const SizedBox(height: 14),
              PressableScale(
                enabled: _hasText,
                onTap: _hasText ? _submit : null,
                child: AnimatedOpacity(
                  opacity: _hasText ? 1.0 : 0.4,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: context.colors.text,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Text(AppLocalizations.of(context)!.sortAndSave,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600,
                            // c.text-Button → Label c.bg (onAccent war dunkel/dunkel).
                            color: context.colors.bg)),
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
