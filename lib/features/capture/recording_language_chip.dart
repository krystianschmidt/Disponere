import 'package:flutter/material.dart';

import '../../core/lang/language_controller.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/widgets/pressable_scale.dart';

/// Temporäre Aufnahmesprache (Design-Handoff „Option 1b"): ein kleiner Sprach-Chip
/// im Kopf der Aufnahme-/Tipp-Screens, der die ERKENNUNGS-Sprache **nur für diese
/// eine** Aufnahme/Notiz umstellt — ohne die App-Sprache (Einstellungen → Sprache)
/// anzufassen. Der Chip zeigt den aktuellen Sprachcode (z. B. „EN"); ein Tap
/// öffnet ein Popover mit allen unterstützten Sprachen, die aktive ist markiert.
///
/// Transient: der übergebene [language] lebt im State des jeweiligen Screens
/// (RecordingScreen/TypingScreen) und wird beim Start des Vorgangs aus der
/// App-Sprache initialisiert. Der Chip persistiert NICHTS — er meldet die Wahl
/// nur über [onChanged] zurück; der Screen reicht sie an die Pipeline weiter.
class RecordingLanguageChip extends StatefulWidget {
  const RecordingLanguageChip({
    super.key,
    required this.language,
    required this.scopeLabel,
    required this.onChanged,
    this.onOpened,
    this.alignEnd = false,
    this.enabled = true,
  });

  /// Aktuell für diesen Vorgang gewählte Sprache (ISO-639-1).
  final String language;

  /// Kopfzeile des Popovers, z. B. „Nur diese Aufnahme" / „Nur diese Notiz" —
  /// vom Screen lokalisiert übergeben, weil sie kontextabhängig ist.
  final String scopeLabel;

  /// Gewählte Sprache (nur bei tatsächlicher Änderung — gleiche Wahl feuert nicht).
  final ValueChanged<String> onChanged;

  /// Wird beim ÖFFNEN des Popovers aufgerufen — der Aufnahme-Screen pausiert
  /// darüber die laufende Aufnahme (Vorgabe: beim Sprachwählen pausieren, der
  /// Nutzer setzt danach selbst fort). Beim Tippen ungenutzt.
  final VoidCallback? onOpened;

  /// Popover am rechten Chip-Rand ausrichten (Tipp-Header: Chip sitzt rechts,
  /// ein links-ausgerichtetes 190-px-Popover würde sonst über den Rand laufen).
  final bool alignEnd;

  /// Nur solange aktiv, wie ein Umschalten sinnvoll ist (z. B. nicht während des
  /// Aufnahme-Starts/Stopps). Gedimmt + kein Tap, wenn false.
  final bool enabled;

  @override
  State<RecordingLanguageChip> createState() => _RecordingLanguageChipState();
}

class _RecordingLanguageChipState extends State<RecordingLanguageChip> {
  final _portal = OverlayPortalController();
  final _link = LayerLink();

  void _toggle() {
    if (!widget.enabled) return;
    if (_portal.isShowing) {
      _portal.hide();
    } else {
      widget.onOpened?.call();
      _portal.show();
    }
  }

  void _select(String code) {
    _portal.hide();
    if (code != widget.language) widget.onChanged(code);
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: _buildOverlay,
        child: _chip(context),
      ),
    );
  }

  Widget _chip(BuildContext context) {
    final c = context.colors;
    return PressableScale(
      scale: 0.94,
      enabled: widget.enabled,
      onTap: widget.enabled ? _toggle : null,
      child: Opacity(
        opacity: widget.enabled ? 1.0 : 0.4,
        child: Container(
          padding: const EdgeInsets.fromLTRB(9, 4, 9, 4),
          decoration: BoxDecoration(
            color: c.greenSurf,
            border: Border.all(color: c.greenBorder),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.language, size: 13, color: AppColors.offlineGreen),
            const SizedBox(width: 6),
            Text(widget.language.toUpperCase(),
                style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
                    color: AppColors.offlineGreen)),
          ]),
        ),
      ),
    );
  }

  Widget _buildOverlay(BuildContext context) {
    // Vollflächige Barriere: ein Tap AUSSERHALB des Popovers schließt es. Das
    // Popover selbst ist über den LayerLink am Chip verankert.
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: _portal.hide,
          ),
        ),
        CompositedTransformFollower(
          link: _link,
          showWhenUnlinked: false,
          targetAnchor:
              widget.alignEnd ? Alignment.bottomRight : Alignment.bottomLeft,
          followerAnchor:
              widget.alignEnd ? Alignment.topRight : Alignment.topLeft,
          offset: const Offset(0, 8),
          child: _popover(context),
        ),
      ],
    );
  }

  Widget _popover(BuildContext context) {
    final c = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 190,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: c.inset,
          border: Border.all(color: c.border2),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
                color: Color(0x99000000),
                blurRadius: 50,
                spreadRadius: -12,
                offset: Offset(0, 20)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
              child: Text(widget.scopeLabel.toUpperCase(),
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: c.textDim)),
            ),
            for (final code in kSupportedLanguages)
              _LangRow(
                name: kLanguageNames[code] ?? code,
                selected: code == widget.language,
                onTap: () => _select(code),
              ),
          ],
        ),
      ),
    );
  }
}

class _LangRow extends StatelessWidget {
  const _LangRow({
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PressableScale(
      scale: 0.97,
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? c.greenSurf : null,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Row(children: [
          Expanded(
            child: Text(name,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
                    color: selected ? AppColors.offlineGreen : c.text2)),
          ),
          if (selected)
            Icon(Icons.check_rounded, size: 15, color: AppColors.offlineGreen),
        ]),
      ),
    );
  }
}
