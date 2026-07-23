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
    required this.taskMode,
    required this.onTapTag,
    required this.onRemoveTag,
    required this.onAddTag,
    required this.onAddTask,
  });
  final List<String> tagIds;
  final Category? Function(String?) catFor;
  final String? brushCatId;
  final Animation<double> pulse;

  /// Aufgaben-Modus aktiv → „+ Aufgabe"-Chip hervorgehoben.
  final bool taskMode;
  final ValueChanged<String> onTapTag;
  final ValueChanged<String> onRemoveTag;
  final VoidCallback onAddTag;
  final VoidCallback onAddTask;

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
        // „+ Aufgabe": öffnet den Aufgaben-Modus (Kategorie-Menü). Aktiv
        // hervorgehoben, damit klar ist, dass man gerade Aufgaben markiert.
        GestureDetector(
          onTap: onAddTask,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: taskMode
                  ? context.colors.accent.withValues(alpha: 0.14)
                  : null,
              border: Border.all(
                  color: taskMode
                      ? context.colors.accent.withValues(alpha: 0.55)
                      : context.colors.border3),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(taskMode ? Icons.check_circle_outline_rounded : Icons.add_rounded,
                  size: 14,
                  color: taskMode ? context.colors.accent : context.colors.textMut),
              const SizedBox(width: 5),
              Text(AppLocalizations.of(context)!.taskChipLabel,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: taskMode ? context.colors.accent : context.colors.textMut)),
            ]),
          ),
        ),
      ],
    );
  }
}

/// Hinweiszeile im Aufgaben-Auswahl-Modus: „Text markieren für Aufgabe in
/// [Kategorie]" mit antippbarer Kategorie (wechselt die Kategorie der nächsten
/// Aufgabe). Entfernt wird eine Aufgabe nicht hier, sondern im normalen Textfeld
/// per Langdruck (System-Auswahlmenü „Aufgabe entfernen").
class _TaskEditHint extends StatelessWidget {
  const _TaskEditHint({required this.cat, required this.onChangeCat});
  final Category? cat;
  final VoidCallback onChangeCat;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = cat != null ? Color(cat!.colorValue) : c.textMut;
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.only(left: 2, top: 2),
      child: Row(children: [
        Flexible(
          child: Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 11.5, height: 1.3, color: c.textMut),
              children: [TextSpan(text: l10n.taskBrushHintPrefix)],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 6),
        // Kategorie der neuen Aufgabe (antippbar zum Wechseln).
        GestureDetector(
          onTap: onChangeCat,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.fromLTRB(8, 3, 7, 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              border: Border.all(color: color.withValues(alpha: 0.35)),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 6, height: 6,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(cat?.name ?? l10n.withoutCategory,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
              const SizedBox(width: 3),
              Icon(Icons.expand_more_rounded, size: 13, color: color),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Bereinigt-Bereich im BEARBEITEN-Modus (Mockup):
///   Pinsel aktiv → Wort-Markierung: jedes Wort antippbar, Wischen malt/löscht
///     zusammenhängend (Stroke). Pinsel-Wörter farbig+fett mit rund gepulstem
///     Hintergrund (Mockup: scMarkPulse, borderRadius 5px), andere Kategorien
///     in ihrer Farbe, freie Wörter dezent unterstrichen.
///   Kein Pinsel → Fließtext direkt editierbar; die Kategorie-Farben UND die
///     Aufgaben-Unterstreichungen bleiben dabei SICHTBAR ([_MarkedTextController]
///     färbt markierte Wörter + unterstreicht Aufgaben-Bereiche im TextField).
///     Langes Drücken auf eine unterstrichene Aufgabe zeigt im System-Auswahl-
///     menü „Aufgabe entfernen" (kurzes Tippen = Cursor setzen/Text bearbeiten).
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
    this.taskSpans = const [],
    required this.onRemoveTask,
  });
  final String draftText;
  final String? brushCatId;
  final Category? Function(String?) catFor;
  final bool Function(int wordIndex) isMarked;
  final Color? Function(int wordIndex) wordColorOf;
  final void Function(int wordIndex, {required bool add}) onSetWord;
  final ValueChanged<String> onTextChanged;
  final Animation<double> pulse;

  /// Aufgaben-Marker im Text (Unterstreichung + „Aufgabe entfernen" im
  /// System-Auswahlmenü). Nur im normalen Textfeld (ohne Pinsel) relevant.
  final List<_EditTaskSpan> taskSpans;
  final ValueChanged<String> onRemoveTask;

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

  // Aufgabe, deren Bereich die aktuelle Auswahl/Cursor berührt (fürs
  // „Aufgabe entfernen" im System-Auswahlmenü) — Schlüssel oder null.
  String? _taskKeyForSelection(TextSelection sel) {
    if (!sel.isValid) return null;
    final lo = sel.start, hi = sel.end;
    for (final s in widget.taskSpans) {
      if (lo == hi) {
        if (s.start <= lo && lo < s.end) return s.key; // Cursor in der Spanne
      } else if (s.start < hi && s.end > lo) {
        return s.key; // Auswahl überlappt die Spanne
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.brushCatId == null) {
      // Aufgaben-Unterstreichungen im Textfeld sichtbar halten (bestehende +
      // schon gesetzte neue) — der Controller liest sie live beim Bauen.
      _controller.taskSpans = widget.taskSpans;
      return TextField(
        controller: _controller,
        maxLines: null,
        onChanged: widget.onTextChanged,
        style: TextStyle(fontSize: 17, height: 1.72, color: context.colors.textSoft),
        // System-Auswahlmenü (langes Drücken) + „Aufgabe entfernen", wenn die
        // Auswahl eine unterstrichene Aufgabe berührt. Kurzes Tippen = Cursor
        // setzen (Text bearbeiten) — unverändert.
        contextMenuBuilder: (context, editableState) {
          final items = [...editableState.contextMenuButtonItems];
          final key =
              _taskKeyForSelection(editableState.textEditingValue.selection);
          if (key != null) {
            items.insert(
              0,
              ContextMenuButtonItem(
                onPressed: () {
                  editableState.hideToolbar();
                  widget.onRemoveTask(key);
                },
                label: AppLocalizations.of(context)!.removeTaskAction,
              ),
            );
          }
          return AdaptiveTextSelectionToolbar.buttonItems(
            anchors: editableState.contextMenuAnchors,
            buttonItems: items,
          );
        },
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

/// Aufgaben-AUSWAHL im Bearbeiten-Modus (nur beim Hinzufügen aktiv): der
/// bereinigte Text mit Kategorie-Farben + Aufgaben-Unterstreichungen. Über den
/// Text ziehen wählt EINEN zusammenhängenden Bereich (unterstrichen +
/// Kategoriefarbe + Puls); die Sprechblase darüber zeigt NUR ✓ (den Text sieht
/// man ja markiert). ✓ setzt die Aufgabe. Bestehende Aufgaben werden nur
/// angezeigt (Entfernen läuft im normalen Textfeld über das System-Auswahlmenü).
class _EditTaskArea extends StatefulWidget {
  const _EditTaskArea({
    required this.draftText,
    required this.taskSpans,
    required this.wordColorOf,
    required this.activeTaskId,
    required this.pulse,
    required this.onSelectRange,
    required this.onConfirm,
  });
  final String draftText;
  final List<_EditTaskSpan> taskSpans;
  final Color? Function(int wordIndex) wordColorOf;
  final String? activeTaskId;
  final Animation<double> pulse;

  /// Zusammenhängenden Wort-Bereich [von..bis] auswählen (Ziehen/Antippen).
  final void Function(int fromWord, int toWord) onSelectRange;
  final VoidCallback onConfirm;

  @override
  State<_EditTaskArea> createState() => _EditTaskAreaState();
}

class _EditTaskAreaState extends State<_EditTaskArea> {
  int? _anchorWord; // Startwort des aktuellen Ziehens

  @override
  Widget build(BuildContext context) {
    final text = widget.draftText;
    final n = text.length;
    final words = wordSpans(text);

    final catColor = List<Color?>.filled(n, null);
    for (var i = 0; i < words.length; i++) {
      final col = widget.wordColorOf(i);
      if (col == null) continue;
      for (var c = words[i].start; c < words[i].end && c < n; c++) {
        catColor[c] = col;
      }
    }
    final underColor = List<Color?>.filled(n, null);
    final activeRanges = <({int start, int end, Color color})>[];
    for (final s in widget.taskSpans) {
      for (var c = s.start; c < s.end && c < n; c++) {
        underColor[c] = s.color;
      }
      if (s.active) activeRanges.add((start: s.start, end: s.end, color: s.color));
    }

    final base = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontSize: 17, height: 1.85, color: context.colors.textSoft));
    final spans = <TextSpan>[];
    var i = 0;
    while (i < n) {
      final cc = catColor[i];
      final uc = underColor[i];
      var j = i + 1;
      while (j < n && catColor[j] == cc && underColor[j] == uc) {
        j++;
      }
      final color = cc ?? uc;
      spans.add(TextSpan(
        text: text.substring(i, j),
        style: TextStyle(
          color: color,
          fontWeight: color != null ? FontWeight.w600 : null,
          decoration: uc != null ? TextDecoration.underline : null,
          decorationColor: uc?.withValues(alpha: 0.85),
          decorationThickness: uc != null ? 2.0 : null,
        ),
      ));
      i = j;
    }
    if (n == 0) spans.add(const TextSpan(text: ''));
    final root = TextSpan(style: base, children: spans);

    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);

    return LayoutBuilder(builder: (context, constraints) {
      final tp = TextPainter(text: root, textDirection: dir, textScaler: scaler)
        ..layout(maxWidth: constraints.maxWidth);

      int? wordAt(Offset local) {
        final off = tp.getPositionForOffset(local).offset;
        for (var k = 0; k < words.length; k++) {
          if (off >= words[k].start && off < words[k].end) return k;
        }
        // Nächstliegendes Wort, falls zwischen Wörtern/Zeilen getroffen.
        for (var k = words.length - 1; k >= 0; k--) {
          if (words[k].start <= off) return k;
        }
        return words.isEmpty ? null : 0;
      }

      Rect? activeRect() {
        for (final s in widget.taskSpans) {
          if (!s.active) continue;
          final boxes = tp.getBoxesForSelection(
              TextSelection(baseOffset: s.start, extentOffset: s.end));
          if (boxes.isNotEmpty) return boxes.first.toRect();
        }
        return null;
      }

      final richText = RichText(
          key: const ValueKey('task-select-text'),
          text: root,
          textScaler: scaler,
          textDirection: dir);

      final gesture = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final w = wordAt(d.localPosition);
          if (w != null) widget.onSelectRange(w, w); // ein Wort auswählen
        },
        onPanDown: (d) => _anchorWord = wordAt(d.localPosition),
        onPanStart: (d) {
          final w = wordAt(d.localPosition);
          _anchorWord ??= w;
          if (_anchorWord != null && w != null) {
            widget.onSelectRange(_anchorWord!, w);
          }
        },
        onPanUpdate: (d) {
          final w = wordAt(d.localPosition);
          if (_anchorWord != null && w != null) {
            widget.onSelectRange(_anchorWord!, w);
          }
        },
        onPanEnd: (_) => _anchorWord = null,
        onPanCancel: () => _anchorWord = null,
        child: activeRanges.isEmpty
            ? richText
            : AnimatedBuilder(
                animation: widget.pulse,
                builder: (context, child) {
                  final t = Curves.easeInOut.transform(widget.pulse.value);
                  return CustomPaint(
                    painter: _HighlightPainter(
                      span: root,
                      ranges: activeRanges,
                      opacity: 0.14 + 0.16 * t,
                      scaler: scaler,
                      textDirection: dir,
                      radius: 4,
                    ),
                    child: child,
                  );
                },
                child: richText,
              ),
      );

      // ✓-Sprechblase über der aktiven Auswahl (nur der Haken — den Text sieht
      // man ja markiert).
      final rect = widget.activeTaskId == null ? null : activeRect();
      return Stack(
        clipBehavior: Clip.none,
        children: [
          gesture,
          if (rect != null)
            Positioned(
              top: rect.top - 46 >= 0 ? rect.top - 46 : rect.bottom + 8,
              left: (rect.center.dx - 22)
                  .clamp(0.0, (constraints.maxWidth - 44).clamp(0.0, double.infinity)),
              child: _TaskConfirmBubble(onConfirm: widget.onConfirm),
            ),
        ],
      );
    });
  }
}

/// Sprechblase über der aktiven Auswahl: nur ✓ (Aufgabe setzen).
class _TaskConfirmBubble extends StatelessWidget {
  const _TaskConfirmBubble({required this.onConfirm});
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: onConfirm,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c.inset,
            border: Border.all(color: c.border2),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x99000000),
                  blurRadius: 40,
                  spreadRadius: -12,
                  offset: Offset(0, 16)),
            ],
          ),
          child: Container(
            width: 34, height: 34,
            decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 20, color: c.onAccent),
          ),
        ),
      ),
    );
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

  /// Aufgaben-Bereiche (Char) → dezente Unterstreichung im Textfeld. Wird vom
  /// State vor jedem Bauen live gesetzt.
  List<_EditTaskSpan> taskSpans = const [];

  Color? _taskColorAt(int start, int end) {
    for (final s in taskSpans) {
      if (s.start < end && s.end > start) return s.color;
    }
    return null;
  }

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
      final under = _taskColorAt(w.start, w.end);
      spans.add(TextSpan(
        text: t.substring(w.start, w.end),
        style: TextStyle(
          color: color,
          fontWeight: color != null ? FontWeight.w600 : null,
          decoration: under != null ? TextDecoration.underline : null,
          decorationColor: under?.withValues(alpha: 0.85),
          decorationThickness: under != null ? 2.0 : null,
        ),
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

