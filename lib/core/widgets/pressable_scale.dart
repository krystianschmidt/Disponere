import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/widgets.dart';

/// Drück-Feedback: das Kind schrumpft minimal, solange gedrückt wird (Tap wie
/// Langdruck), und federt beim Loslassen zurück.
///
/// Nutzt rohe Pointer-Events (`Listener`), damit das Feedback AUCH in
/// scrollbaren Listen SOFORT erscheint — `GestureDetector.onTapDown` würde dort
/// durch die Scroll-Unterscheidung verzögert (deshalb wirkte der Effekt in der
/// Journal-Liste schwächer als auf dem nicht-scrollenden Home). Beginnt der
/// Nutzer zu scrollen (Pointer bewegt sich über `kTouchSlop`), wird das
/// Feedback wieder gelöst. Die eigentliche Tap-/Langdruck-Erkennung bleibt beim
/// `GestureDetector` (korrekte Gesten-Arena mit dem Scrollable).
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
    this.enabled = true,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Ziel-Skalierung im gedrückten Zustand (Standard 0.97 = dezent).
  final double scale;
  final bool enabled;
  final HitTestBehavior behavior;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;
  Offset? _downPos;

  bool get _active =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _set(bool v) {
    if (_pressed != v && mounted) setState(() => _pressed = v);
  }

  @override
  void didUpdateWidget(PressableScale oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Wird mitten im Druck deaktiviert (z. B. Button wird disabled), verschwindet
    // der Listener — ein Pointer-Up käme nie an und die Skalierung bliebe hängen.
    // Kein setState nötig: didUpdateWidget läuft direkt vor dem build.
    if (!_active) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final content = AnimatedScale(
      scale: _pressed ? widget.scale : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: widget.child,
    );

    if (!_active) return content;

    return Listener(
      onPointerDown: (e) {
        _downPos = e.position;
        _set(true);
      },
      onPointerMove: (e) {
        if (_pressed &&
            _downPos != null &&
            (e.position - _downPos!).distance > kTouchSlop) {
          _set(false); // Scroll begonnen → Druck-Feedback lösen
        }
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: GestureDetector(
        behavior: widget.behavior,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                _set(false); // beim Auslösen zurückfedern („in die Auswahl poppen")
                widget.onLongPress!();
              },
        child: content,
      ),
    );
  }
}
