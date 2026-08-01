import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_palette.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/theme_l10n.dart';
import '../../core/widgets/pressable_scale.dart';
import '../../l10n/app_localizations.dart';

/// Darstellung — Erscheinungsbild (6 Themes) + Akzentfarbe (6 Swatches).
/// 1:1 zum Design-Mockup (Stimme.dc.html, Screen „Darstellung"). Auto-Themes
/// (Stimmung/Ruhe/Tagesverlauf) sperren die Akzent-Auswahl mit Hinweis.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(themeSettingsProvider);
    final resolved = resolvePalette(settings.themeId, settings.accentId, DateTime.now());

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 28),
          children: [
            _BackHeader(label: l10n.settingsTitle, color: c.textMut),
            const SizedBox(height: 8),
            Text(l10n.sectionAppearance,
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: c.text)),
            const SizedBox(height: 2),
            Text(l10n.appearanceSubtitle,
                style: TextStyle(fontSize: 14, color: c.textMut)),
            const SizedBox(height: 18),

            // Theme-Kacheln (2 Spalten). childAspectRatio bewusst niedrig (=höhere
            // Zellen), damit Vorschau + Name + 2-zeilige Beschreibung sicher passen
            // (0.80 lief am schmalen Telefon knapp über — Test „appearance_test").
            // TODO(phase3): bei sehr großer Systemschrift ggf. auf mainAxisExtent /
            //   intrinsische Höhe umstellen.
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 13,
              crossAxisSpacing: 13,
              childAspectRatio: 0.70,
              children: [
                for (final t in kThemes)
                  _ThemeCard(
                    option: t,
                    selected: settings.themeId == t.id,
                    accent: c.accent,
                    labelColor: c.text,
                    subColor: c.textMut,
                    onTap: () => ref.read(themeSettingsProvider.notifier).setTheme(t.id),
                  ),
              ],
            ),

            const SizedBox(height: 28),
            Text(l10n.accentColorLabel,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.5, color: c.textDim)),
            const SizedBox(height: 12),
            Opacity(
              opacity: resolved.accentLocked ? 0.4 : 1,
              child: Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final a in kAccents)
                    _AccentSwatch(
                      option: a,
                      selected: !resolved.accentLocked && settings.accentId == a.id,
                      ringColor: c.accent,
                      onTap: resolved.accentLocked
                          ? null
                          : () => ref.read(themeSettingsProvider.notifier).setAccent(a.id),
                    ),
                ],
              ),
            ),
            if (resolved.accentLocked) ...[
              const SizedBox(height: 11),
              Text(
                settings.themeId == 'calm'
                    ? l10n.calmAccentHint
                    : l10n.autoAccentHint,
                style: TextStyle(fontSize: 12.5, height: 1.5, color: c.textDim),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({
    required this.option,
    required this.selected,
    required this.accent,
    required this.labelColor,
    required this.subColor,
    required this.onTap,
  });
  final ThemeOption option;
  final bool selected;
  final Color accent;
  final Color labelColor;
  final Color subColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          border: Border.all(color: selected ? accent : Colors.transparent, width: 2),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mini-Vorschau
            AspectRatio(
              aspectRatio: 1.15,
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(color: option.pOuter, borderRadius: BorderRadius.circular(14)),
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(width: 34, height: 7,
                            decoration: BoxDecoration(color: option.pTitle, borderRadius: BorderRadius.circular(4))),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: option.pCard,
                              border: Border.all(color: option.pBorder),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _previewRow(option.d1, option.bar, 1.0),
                                const SizedBox(height: 7),
                                _previewRow(option.d2, option.bar, 0.62),
                                const SizedBox(height: 7),
                                _previewRow(option.d3, option.bar, 0.82),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (option.auto)
                      Positioned(
                        top: 0, right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text('AUTO',
                              style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: accent)),
                        ),
                      ),
                    if (selected)
                      Positioned(
                        bottom: 0, right: 0,
                        child: Container(
                          width: 21, height: 21,
                          decoration: BoxDecoration(color: option.checkBg, shape: BoxShape.circle),
                          child: Icon(Icons.check_rounded, size: 13, color: option.checkFg),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(5, 9, 5, 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(themeDisplayName(AppLocalizations.of(context)!, option),
                      style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: labelColor)),
                  const SizedBox(height: 2),
                  Text(themeDisplayDesc(AppLocalizations.of(context)!, option),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, height: 1.35, color: subColor)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewRow(Color dot, Color bar, double barWidth) {
    return Row(
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Expanded(
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: barWidth,
            child: Container(height: 6, decoration: BoxDecoration(color: bar, borderRadius: BorderRadius.circular(3))),
          ),
        ),
      ],
    );
  }
}

class _AccentSwatch extends StatelessWidget {
  const _AccentSwatch({required this.option, required this.selected, required this.ringColor, required this.onTap});
  final AccentOption option;
  final bool selected;
  final Color ringColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      scale: 0.85,
      enabled: onTap != null,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: selected ? ringColor : Colors.transparent, width: 2),
        ),
        child: Container(
          width: 30, height: 30,
          decoration: BoxDecoration(color: option.color, shape: BoxShape.circle),
        ),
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
    return PressableScale(
      onTap: () => Navigator.of(context).pop(),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.chevron_left_rounded, size: 22, color: color),
          Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color)),
        ]),
      ),
    );
  }
}
