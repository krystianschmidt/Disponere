part of 'detail_screen.dart';

class _EditHint extends StatelessWidget {
  const _EditHint({required this.brushCat});
  final Category? brushCat;

  @override
  Widget build(BuildContext context) {
    final brush = brushCat;
    final color = brush != null ? Color(brush.colorValue) : context.colors.textDim;
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 2),
      child: Row(children: [
        Container(
            width: 6, height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Expanded(
          child: brush != null
              ? Text.rich(
                  TextSpan(
                    style: TextStyle(
                        fontSize: 11.5, height: 1.3, color: context.colors.textMut),
                    children: [
                      TextSpan(
                          text: AppLocalizations.of(context)!.brushHintPrefix),
                      TextSpan(
                          text: brush.name,
                          style: TextStyle(
                              color: color, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : Text(
                  AppLocalizations.of(context)!.editHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: context.colors.textMut)),
        ),
      ]),
    );
  }
}

/// Tag-Zeile im Bearbeiten-Modus (Mockup): Tag antippen = Pinsel an/aus
/// (pulsierender Rand), × entfernt den Tag, gestrichelter „+ Kategorie"-Chip
/// fügt eine noch nicht verwendete Kategorie hinzu.
class _EditTagsRow extends StatelessWidget {
  const _EditTagsRow({
    required this.tagIds,
    required this.catFor,
    required this.brushCatId,
    required this.pulse,
    required this.onTapTag,
    required this.onRemoveTag,
    required this.onAddTag,
  });
  final List<String> tagIds;
  final Category? Function(String?) catFor;
  final String? brushCatId;
  final Animation<double> pulse;
  final ValueChanged<String> onTapTag;
  final ValueChanged<String> onRemoveTag;
  final VoidCallback onAddTag;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final id in tagIds)
          if (catFor(id) case final cat?)
            AnimatedBuilder(
              animation: pulse,
              builder: (context, _) {
                final color = Color(cat.colorValue);
                final marking = id == brushCatId;
                final t = Curves.easeInOut.transform(pulse.value);
                return Container(
                  padding: const EdgeInsets.fromLTRB(11, 7, 9, 7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    border: Border.all(
                        color: marking
                            ? color.withValues(alpha: 0.5 + 0.5 * t)
                            : color.withValues(alpha: 0.25)),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: marking
                        ? [BoxShadow(color: color.withValues(alpha: 0.25 * t), blurRadius: 9)]
                        : null,
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onTapTag(id),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                            width: 8, height: 8,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                        const SizedBox(width: 7),
                        Text(cat.name,
                            style: TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600, color: color)),
                      ]),
                    ),
                    const SizedBox(width: 6),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onRemoveTag(id),
                      child: Icon(Icons.close_rounded,
                          key: ValueKey('remove-tag-$id'),
                          size: 14, color: color.withValues(alpha: 0.7)),
                    ),
                  ]),
                );
              },
            ),
        GestureDetector(
          onTap: onAddTag,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(color: context.colors.border3),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.add_rounded, size: 14, color: context.colors.textMut),
              const SizedBox(width: 5),
              Text(AppLocalizations.of(context)!.categoryChipLabel,
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w500, color: context.colors.textMut)),
            ]),
          ),
        ),
      ],
    );
  }
}

/// Bereinigt-Bereich im BEARBEITEN-Modus (Mockup):
///   Pinsel aktiv → Wort-Markierung: jedes Wort antippbar, Wischen malt/löscht
///     zusammenhängend (Stroke). Pinsel-Wörter farbig+fett mit rund gepulstem
///     Hintergrund (Mockup: scMarkPulse, borderRadius 5px), andere Kategorien
///     in ihrer Farbe, freie Wörter dezent unterstrichen.
///   Kein Pinsel → Fließtext direkt editierbar; die Kategorie-Farben bleiben
///     dabei SICHTBAR ([_MarkedTextController] färbt die markierten Wörter im
///     TextField — Pendant zum contentEditable-mit-Farben des Mockups).
class _EditCleanArea extends StatefulWidget {
  const _EditCleanArea({
    required this.draftText,
    required this.brushCatId,
    required this.catFor,
    required this.isMarked,
    required this.wordColorOf,
    required this.onSetWord,
    required this.onTextChanged,
    required this.pulse,
  });
  final String draftText;
  final String? brushCatId;
  final Category? Function(String?) catFor;
  final bool Function(int wordIndex) isMarked;
  final Color? Function(int wordIndex) wordColorOf;
  final void Function(int wordIndex, {required bool add}) onSetWord;
  final ValueChanged<String> onTextChanged;
  final Animation<double> pulse;

  @override
  State<_EditCleanArea> createState() => _EditCleanAreaState();
}

class _EditCleanAreaState extends State<_EditCleanArea> {
  late final _MarkedTextController _controller = _MarkedTextController(
    text: widget.draftText,
    wordColorOf: (i) => widget.wordColorOf(i),
  );

  // Wisch-Stroke: beim Runterdrücken entscheidet das erste Wort, ob der Strich
  // hinzufügt oder entfernt; jedes überstrichene Wort wird genau einmal gesetzt.
  bool? _strokeAdd;
  final Set<int> _strokeDone = {};

  @override
  void didUpdateWidget(covariant _EditCleanArea old) {
    super.didUpdateWidget(old);
    // Nach Pinsel-Phase zurück ins Textfeld: Draft-Text übernehmen.
    if (old.brushCatId != null && widget.brushCatId == null &&
        _controller.text != widget.draftText) {
      _controller.text = widget.draftText;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.brushCatId == null) {
      return TextField(
        controller: _controller,
        maxLines: null,
        onChanged: widget.onTextChanged,
        style: TextStyle(fontSize: 17, height: 1.72, color: context.colors.textSoft),
        decoration: InputDecoration(
          filled: true,
          fillColor: context.colors.inset,
          contentPadding: const EdgeInsets.all(14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: context.colors.border3),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: context.colors.border3),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: context.colors.border2),
          ),
        ),
      );
    }

    // ── Wort-Markieren mit Pinsel ──
    final text = widget.draftText;
    final words = wordSpans(text);
    final brushCat = widget.catFor(widget.brushCatId);
    final brushColor =
        brushCat != null ? Color(brushCat.colorValue) : context.colors.textDim;

    final base = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontSize: 17, height: 1.85, color: context.colors.textSoft));
    final spans = <TextSpan>[];
    // Pinsel-Markierung: JEDES markierte Wort als eigener Zeichen-Bereich (nicht
    // als zusammenhängender Lauf) — der Painter malt pro Wort ein rund gepulstes
    // Rechteck hinter den Text. So bleiben die LEERZEICHEN zwischen markierten
    // Wörtern uneingefärbt (Mockup: Markierung pro Wort-Span; Geräte-Befund
    // 2026-07-07). TextStyle.backgroundColor scheidet aus (keine runden Ecken).
    final brushRanges = <({int start, int end})>[];
    var pos = 0;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.start > pos) spans.add(TextSpan(text: text.substring(pos, w.start)));
      final marked = widget.isMarked(i);
      if (marked) brushRanges.add((start: w.start, end: w.end));
      final other = marked ? null : widget.wordColorOf(i);
      spans.add(TextSpan(
        text: text.substring(w.start, w.end),
        style: marked
            ? TextStyle(color: brushColor, fontWeight: FontWeight.w600)
            : other != null
                ? TextStyle(color: other, fontWeight: FontWeight.w600)
                : TextStyle(
                    decoration: TextDecoration.underline,
                    decorationStyle: TextDecorationStyle.dotted,
                    decorationColor: context.colors.textDim.withValues(alpha: 0.5)),
      ));
      pos = w.end;
    }
    if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));
    final root = TextSpan(style: base, children: spans);

    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);

    return LayoutBuilder(builder: (context, constraints) {
      // Painter mit IDENTISCHEM Layout für die Pointer→Wort-Zuordnung.
      final tp = TextPainter(text: root, textDirection: dir, textScaler: scaler)
        ..layout(maxWidth: constraints.maxWidth);

      int? wordAt(Offset local) {
        final off = tp.getPositionForOffset(local).offset;
        for (var i = 0; i < words.length; i++) {
          if (off >= words[i].start && off < words[i].end) return i;
        }
        return null;
      }

      void applyStroke(Offset local) {
        final i = wordAt(local);
        if (i == null || _strokeDone.contains(i)) return;
        _strokeAdd ??= !widget.isMarked(i);
        _strokeDone.add(i);
        widget.onSetWord(i, add: _strokeAdd!);
      }

      final richText = RichText(
          key: const ValueKey('word-mark-text'),
          text: root,
          textScaler: scaler,
          textDirection: dir);

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanDown: (d) {
          _strokeAdd = null;
          _strokeDone.clear();
          applyStroke(d.localPosition);
        },
        onPanUpdate: (d) => applyStroke(d.localPosition),
        onPanEnd: (_) {
          _strokeAdd = null;
          _strokeDone.clear();
        },
        onPanCancel: () {
          _strokeAdd = null;
          _strokeDone.clear();
        },
        child: brushRanges.isEmpty
            ? richText
            : AnimatedBuilder(
                animation: widget.pulse,
                builder: (context, child) {
                  // Mockup scMarkPulse: Hintergrund pulsiert ~15 % ↔ 30 %.
                  final t = Curves.easeInOut.transform(widget.pulse.value);
                  return CustomPaint(
                    painter: _HighlightPainter(
                      span: root,
                      ranges: [
                        for (final r in brushRanges)
                          (start: r.start, end: r.end, color: brushColor),
                      ],
                      opacity: 0.15 + 0.15 * t,
                      scaler: scaler,
                      textDirection: dir,
                      // Pro-Wort-Pill: nur minimal über den Wort-Kasten hinaus
                      // (padX klein), damit die Leerzeichen dazwischen frei
                      // bleiben; padY leicht negativ gegen Zeilen-Berührung.
                      padX: 1.0,
                      padY: -1.0,
                      radius: 3,
                    ),
                    child: child,
                  );
                },
                child: richText,
              ),
      );
    });
  }
}

/// TextEditingController, der die Kategorie-Farben BEIM EDITIEREN sichtbar hält:
/// [buildTextSpan] färbt markierte Wörter (Farbe + fett) — das Flutter-Pendant
/// zum contentEditable-mit-Farben des Mockups. [wordColorOf] liest live die
/// Draft-Marks (die der Screen bei jeder Textänderung per remapWordMarks auf
/// den neuen Text überträgt), dadurch bleiben Indizes und Text synchron.
class _MarkedTextController extends TextEditingController {
  _MarkedTextController({super.text, required this.wordColorOf});
  final Color? Function(int wordIndex) wordColorOf;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final t = value.text;
    final words = wordSpans(t);
    final spans = <TextSpan>[];
    var pos = 0;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.start > pos) spans.add(TextSpan(text: t.substring(pos, w.start)));
      final color = wordColorOf(i);
      spans.add(TextSpan(
        text: t.substring(w.start, w.end),
        style: color != null
            ? TextStyle(color: color, fontWeight: FontWeight.w600)
            : null,
      ));
      pos = w.end;
    }
    if (pos < t.length) spans.add(TextSpan(text: t.substring(pos)));
    return TextSpan(style: style, children: spans);
  }
}

/// Zusammenfassungs-Tab im BEARBEITEN-Modus: die (ggf. neu generierte)
/// Draft-Bullets + der Regenerieren-Button. Der Button lebt bewusst HIER (im
/// Kontext der Zusammenfassung), nicht dauerhaft unter den Tags. Kopfzeile mit
/// Titel links + dezenter Aktion rechts; darunter die Bullets bzw. ein Hinweis,
/// dass nach Textänderungen neu generiert werden kann.
class _EditSummaryView extends StatelessWidget {
  const _EditSummaryView({
    required this.summary,
    required this.catFor,
    required this.busy,
    required this.onRegenerate,
  });
  final List<SummaryBullet> summary;
  final Category? Function(String?) catFor;
  final bool busy;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(AppLocalizations.of(context)!.bulletsLabel,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w700,
                    letterSpacing: 0.3, color: context.colors.textDim2)),
            const Spacer(),
            _RegenAction(busy: busy, onTap: onRegenerate),
          ],
        ),
        const SizedBox(height: 14),
        if (summary.isEmpty)
          Text(
            AppLocalizations.of(context)!.regenEmptyHint,
            style: TextStyle(fontSize: 14, height: 1.5, color: context.colors.textMut),
          )
        else
          _SummaryView(summary: summary, catFor: catFor),
      ],
    );
  }
}

/// Dezente „↻ Neu generieren"-Aktion rechts in der Zusammenfassungs-Kopfzeile.
/// Während des LLM-Laufs Spinner + „Wird generiert …".
class _RegenAction extends StatelessWidget {
  const _RegenAction({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border.all(color: context.colors.border),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          busy
              ? SizedBox(
                  width: 13, height: 13,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: context.colors.accent))
              : Icon(Icons.refresh_rounded, size: 14, color: context.colors.text2),
          const SizedBox(width: 6),
          Text(
              busy
                  ? AppLocalizations.of(context)!.generatingLabel
                  : AppLocalizations.of(context)!.regenerateLabel,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w600,
                  color: busy ? context.colors.textMut : context.colors.text2)),
        ]),
      ),
    );
  }
}

// Kategorie-Picker (Bottom-Sheet) — farbige Pills. Liefert die gewählte
// [Category] (null = weggewischt). Genutzt vom „+ Kategorie"-Chip.
class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({
    required this.title,
    required this.subtitle,
    required this.categories,
  });
  final String title;
  final String subtitle;
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38, height: 4,
                decoration: BoxDecoration(color: context.colors.border3, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(title,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: context.colors.text)),
            const SizedBox(height: 3),
            Text(subtitle,
                maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, color: context.colors.textMut, fontStyle: FontStyle.italic)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final c in categories)
                  _CatChip(
                    category: c,
                    onTap: () => Navigator.of(context).pop(c),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip({required this.category, required this.onTap});
  final Category category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(category.name, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
        ]),
      ),
    );
  }
}

// Unterkategorie-Picker (Bottom-Sheet, Mockup Schritt 2) — Pills der
// Unterkategorien + „Ohne Unterkategorie". Pop: Name oder null (= ohne).
class _SubcategoryPicker extends StatelessWidget {
  const _SubcategoryPicker({required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = Color(category.colorValue);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38, height: 4,
                decoration: BoxDecoration(color: c.border3, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(AppLocalizations.of(context)!.subcategoryOf(category.name),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: c.text)),
            const SizedBox(height: 3),
            Text(AppLocalizations.of(context)!.pickSubcategoryHint,
                style: TextStyle(fontSize: 14, color: c.textMut)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 9,
              runSpacing: 9,
              children: [
                for (final s in category.subcategories)
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(s),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        border: Border.all(color: color.withValues(alpha: 0.35)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text('›', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                        const SizedBox(width: 6),
                        Text(s, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color)),
                      ]),
                    ),
                  ),
                // „Ohne Unterkategorie" → null.
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(15, 9, 15, 9),
                    decoration: BoxDecoration(
                      border: Border.all(color: c.border3),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(AppLocalizations.of(context)!.withoutSubcategory,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.textMut)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Category tags (distinct) ──────────────────────────────────────────────────
// TODO(phase2): Tags als „Ober › Unter" zeigen, sobald Statements eine
//   Unterkategorie tragen (Mockup: „Arbeit › Hauptjob"). Aktuell nur Oberkategorie.

