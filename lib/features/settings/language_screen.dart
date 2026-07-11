import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/lang/language_controller.dart';
import '../../core/theme/app_palette.dart';
import '../../l10n/app_localizations.dart';

/// Sprache — EINE Auswahl steuert App-UI (ARB/gen_l10n) und die Verarbeitung
/// neuer Aufnahmen (Whisper-Flag, Prompts, Füllwörter …). Muster analog
/// [AppearanceScreen]: liest den Provider, Antippen setzt sofort + persistiert.
/// Sprachnamen sind Endonyme (jede Sprache in sich selbst) — bewusst
/// unübersetzt, damit jeder Sprecher seine Sprache findet.
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(languageProvider);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 28),
          children: [
            _BackHeader(label: l10n.settingsTitle, color: c.textMut),
            const SizedBox(height: 8),
            Text(l10n.languageScreenTitle,
                style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.3,
                    color: c.text)),
            const SizedBox(height: 2),
            Text(l10n.languageScreenHint,
                style: TextStyle(fontSize: 14, height: 1.5, color: c.textMut)),
            const SizedBox(height: 18),
            for (final code in kSupportedLanguages) ...[
              _LanguageRow(
                code: code,
                name: kLanguageNames[code] ?? code,
                selected: current == code,
                onTap: () =>
                    ref.read(languageProvider.notifier).setLanguage(code),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 8),
            // v1-Grenze ehrlich benennen (Design-Fidelity-Regel): Auto-Aufgaben
            // sind Regex-basiert und vorerst deutsch-only.
            Text(l10n.languageTasksGermanOnly,
                style: TextStyle(fontSize: 12.5, height: 1.5, color: c.textDim)),
          ],
        ),
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({
    required this.code,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String code;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: c.surface,
          border: Border.all(
              color: selected ? c.accent : c.border,
              width: selected ? 1.6 : 1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Expanded(
            child: Text(name,
                style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: c.text)),
          ),
          Text(code.toUpperCase(),
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                  color: c.textFaint)),
          const SizedBox(width: 10),
          Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 20,
            color: selected ? c.accent : c.textFaint,
          ),
        ]),
      ),
    );
  }
}

class _BackHeader extends StatelessWidget {
  const _BackHeader({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.chevron_left_rounded, size: 22, color: color),
          Text(label,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w500, color: color)),
        ]),
      ),
    );
  }
}
