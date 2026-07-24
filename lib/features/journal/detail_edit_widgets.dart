part of 'detail_screen.dart';

/// Hinweiszeile im Bearbeiten-Modus — sitzt an derselben Stelle wie die
/// „Fließtext / Markdown"-Zeile der Ansicht und hat DIESELBE feste Höhe, damit
/// der Text darunter beim Umschalten (Ansicht ↔ Bearbeiten, Pinsel an/aus,
/// Aufgaben-Modus) nicht springt.
class _EditHint extends StatelessWidget {
  const _EditHint({
    required this.brushCat,
    this.taskMode = false,
    this.taskDeleteMode = false,
  });
  final Category? brushCat;
  final bool taskMode;
  final bool taskDeleteMode;

  /// Gleicher Aufbau wie `_SubToggle` der Ansicht: eine 14px-Textzeile plus
  /// [_gap] darunter (dort die Unterstreichung). Dadurch sind beide Zeilen in
  /// JEDER Schrift exakt gleich hoch — keine feste Pixelhöhe, die bei anderen
  /// Schriftgrößen überläuft.
  static const _fontSize = 14.0;
  static const _gap = 5.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final brush = brushCat;
    final color = taskDeleteMode
        ? AppColors.coral
        : (brush != null ? Color(brush.colorValue) : context.colors.textDim);
    final style = TextStyle(fontSize: _fontSize, color: context.colors.textMut);
    final Widget label;
    if (taskDeleteMode) {
      label = Text(l10n.taskDeleteHint,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    } else if (taskMode) {
      label = Text(l10n.taskSelectHint,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    } else if (brush != null) {
      label = Text.rich(
        TextSpan(style: style, children: [
          TextSpan(text: l10n.brushHintPrefix),
          TextSpan(
              text: brush.name,
              style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ]),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    } else {
      label = Text(l10n.editHint,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Container(
              width: 6, height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Expanded(child: label),
        ]),
        const SizedBox(height: _gap),
      ],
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
    required this.taskDeleteMode,
    required this.taskColor,
    required this.onTapTag,
    required this.onRemoveTag,
    required this.onAddTag,
    required this.onAddTask,
  });
  final List<String> tagIds;
  final Category? Function(String?) catFor;
  final String? brushCatId;
  final Animation<double> pulse;

  /// Aufgaben-Modus aktiv → Chip pulsiert (wie ein aktiver Pinsel).
  final bool taskMode;

  /// Lösch-Modus aktiv → Chip pulsiert warnfarben.
  final bool taskDeleteMode;

  /// Farbe der gewählten Aufgaben-Kategorie (nur im Aufgaben-Modus gesetzt).
  final Color? taskColor;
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
                  // Feste Höhe + gleiche Polsterung wie die Ansichts-Tags: die
                  // Zeile darf beim Auswählen/Pulsieren NICHT wachsen, sonst
                  // rutscht alles darunter (Geräte-Feedback 2026-07-24).
                  height: _tagHeight,
                  padding: const EdgeInsets.fromLTRB(11, 0, 9, 0),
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
            height: _tagHeight,
            padding: const EdgeInsets.symmetric(horizontal: 12),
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
        // „+ Aufgabe": öffnet den Aufgaben-Modus (Kategorie-Menü). Im
        // Aufgaben-Modus PULSIERT der Chip in der Farbe der gewählten Kategorie
        // — das ersetzt die frühere Hinweiszeile darunter.
        GestureDetector(
          onTap: onAddTask,
          child: AnimatedBuilder(
            animation: pulse,
            builder: (context, _) {
              final t = Curves.easeInOut.transform(pulse.value);
              final active = taskMode || taskDeleteMode;
              // Lösch-Modus pulsiert warnfarben, Hinzufügen in der Kategoriefarbe.
              final color = taskDeleteMode
                  ? AppColors.coral
                  : (taskColor ?? context.colors.accent);
              return Container(
                height: _tagHeight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: active ? color.withValues(alpha: 0.12) : null,
                  border: Border.all(
                      color: active
                          ? color.withValues(alpha: 0.5 + 0.5 * t)
                          : context.colors.border3),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: active
                      ? [
                          BoxShadow(
                              color: color.withValues(alpha: 0.25 * t),
                              blurRadius: 9)
                        ]
                      : null,
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  // „Aufgaben verwalten" (hinzufügen ODER entfernen) — deshalb
                  // eine Aufgaben-Liste statt eines reinen „+".
                  Icon(
                      taskDeleteMode
                          ? Icons.playlist_remove_rounded
                          : taskMode
                              ? Icons.playlist_add_check_rounded
                              : Icons.checklist_rounded,
                      size: 15,
                      color: active ? color : context.colors.textMut),
                  const SizedBox(width: 5),
                  Text(AppLocalizations.of(context)!.taskChipLabel,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: active ? color : context.colors.textMut)),
                ]),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Rückgabewert des Aufgaben-Sheets, wenn statt einer Kategorie „bestehende
/// Aufgabe entfernen" gewählt wurde.
const String kDeleteTasks = 'delete-tasks';

/// Einheitliche Tag-/Chip-Höhe in BEIDEN Modi (Ansicht + Bearbeiten) — damit der
/// Wechsel und das Auswählen die Zeile nicht wachsen lassen. Die Breite darf
/// beliebig sein; laufen die Tags um, ist das so gewollt.
const double _tagHeight = 32;

/// Bereinigt-Bereich im BEARBEITEN-Modus (Mockup):
///   Pinsel aktiv → Wort-Markierung: jedes Wort antippbar, Ziehen markiert den
///     ZUSAMMENHÄNGENDEN Bereich vom Startwort bis zum aktuellen Wort (wie die
///     Aufgaben-Auswahl; Zurückziehen gibt verlassenen Wörtern ihre alte
///     Kategorie zurück). Pinsel-Wörter farbig+fett mit rund gepulstem
///     Hintergrund (Mockup: scMarkPulse, borderRadius 5px), andere Kategorien
///     in ihrer Farbe, freie Wörter dezent unterstrichen. Wörter, die zu einer
///     Aufgabe gehören, sind GESPERRT (die Aufgabe behält ihre Kategorie).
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
    required this.wordCatIdOf,
    required this.onSetWord,
    required this.onRestoreWord,
    required this.onStrokeEnd,
    required this.onBlockedByTask,
    required this.onSelectionActive,
    required this.onTextChanged,
    required this.pulse,
    this.taskSpans = const [],
    this.lockedWords = const {},
  });
  final String draftText;
  final String? brushCatId;
  final Category? Function(String?) catFor;
  final bool Function(int wordIndex) isMarked;
  final Color? Function(int wordIndex) wordColorOf;

  /// Kategorie eines Wortes VOR dem Strich — um sie beim Zurückziehen der
  /// Wisch-Auswahl wiederherzustellen.
  final String? Function(int wordIndex) wordCatIdOf;
  final void Function(int wordIndex, {required bool add}) onSetWord;
  final void Function(int wordIndex, String? catId) onRestoreWord;

  /// Strich zu Ende → der Screen räumt leer gewordene Tags auf.
  final VoidCallback onStrokeEnd;

  /// Der Strich hat eine Aufgaben-Stelle berührt (gesperrt) → kurzer Hinweis.
  final VoidCallback onBlockedByTask;

  /// Meldet, ob gerade Text ausgewählt ist (Kopieren/Ausschneiden) — solange
  /// darf das obere Chrome nicht einklappen, sonst verrutscht die Auswahl.
  final ValueChanged<bool> onSelectionActive;
  final ValueChanged<String> onTextChanged;
  final Animation<double> pulse;

  /// Aufgaben-Marker im Text: Unterstreichung (Textfeld wie Pinsel-Ansicht).
  /// Entfernt werden Aufgaben im Aufgaben-Modus.
  final List<_EditTaskSpan> taskSpans;

  /// Wort-Indizes, die zu einer Aufgabe gehören → für den Pinsel gesperrt.
  final Set<int> lockedWords;

  @override
  State<_EditCleanArea> createState() => _EditCleanAreaState();
}

class _EditCleanAreaState extends State<_EditCleanArea> {
  late final _MarkedTextController _controller = _MarkedTextController(
    text: widget.draftText,
    wordColorOf: (i) => widget.wordColorOf(i),
  );
  // Beim Rausklicken (Fokus weg) die Textauswahl aufheben — sonst bliebe die
  // blaue Markierung stehen, obwohl die Tastatur/das Menü weg ist.
  late final FocusNode _focus = FocusNode()
    ..addListener(() {
      if (_focus.hasFocus) return;
      final at = _controller.selection.extentOffset;
      if (at < 0) return;
      _controller.selection = TextSelection.collapsed(
          offset: at.clamp(0, _controller.text.length));
    });

  // Ist gerade Text ausgewählt (Kopieren/Ausschneiden-Griffe)? Der Screen darf
  // das obere Chrome dann NICHT einklappen: der Text rutschte sonst mitten in
  // der Auswahl-Geste nach oben und man markierte plötzlich eine andere Zeile
  // (Geräte-Befund 2026-07-24 — passiert genau dann, wenn die Tastatur erst
  // durch das Markieren aufgeht).
  bool _selectionActive = false;
  void _onSelectionChanged() {
    final active = !_controller.selection.isCollapsed;
    if (active == _selectionActive) return;
    _selectionActive = active;
    widget.onSelectionActive(active);
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onSelectionChanged);
  }

  // Wisch-Auswahl (zusammenhängend, wie bei den Aufgaben): das Startwort ist der
  // Anker, der Bereich Anker..aktuelles Wort ist markiert. Das erste (nicht
  // gesperrte) Wort entscheidet, ob der Strich hinzufügt oder entfernt.
  // [_strokeOrig] merkt die Kategorie jedes berührten Wortes, damit ein wieder
  // verlassenes Wort seine alte Kategorie zurückbekommt (statt „unmarkiert").
  int? _anchorWord;
  bool? _strokeAdd;
  final Map<int, String?> _strokeOrig = {};
  Set<int> _strokeApplied = {};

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
    _controller.removeListener(_onSelectionChanged);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.brushCatId == null) {
      // Aufgaben-Unterstreichungen im Textfeld sichtbar halten (bestehende +
      // schon gesetzte neue) — der Controller liest sie live beim Bauen.
      _controller.taskSpans = widget.taskSpans;
      return TextField(
        controller: _controller,
        focusNode: _focus,
        maxLines: null,
        onChanged: widget.onTextChanged,
        style: _editTextStyle(context),
        decoration: _editFieldDecoration(context),
      );
    }

    // ── Wort-Markieren mit Pinsel ──
    final text = widget.draftText;
    final words = wordSpans(text);
    final brushCat = widget.catFor(widget.brushCatId);
    final brushColor =
        brushCat != null ? Color(brushCat.colorValue) : context.colors.textDim;

    // Identische Metrik wie das Textfeld (s. [_editTextStyle]) — sonst springt
    // der Text beim Umschalten Textfeld ↔ Pinsel.
    final base = _editTextStyle(context);
    final marks = TextMarks(text);
    // Markierte Wörter zu ZUSAMMENHÄNGENDEN Läufen verschmelzen: die Markierung
    // läuft dann inkl. der Leerzeichen dazwischen durch (wie die Aufgaben-
    // Auswahl; Geräte-Feedback 2026-07-24 — vorher pro Wort).
    final brushRuns = <({int start, int end})>[];
    int? runStart;
    for (var i = 0; i < words.length; i++) {
      final marked = widget.isMarked(i);
      if (marked) {
        runStart ??= words[i].start;
        marks.setColor(words[i].start, words[i].end, brushColor);
      } else {
        if (runStart != null) {
          brushRuns.add((start: runStart, end: words[i - 1].end));
          runStart = null;
        }
        final other = widget.wordColorOf(i);
        if (other != null) {
          marks.setColor(words[i].start, words[i].end, other);
        } else {
          // Freies Wort: dezent gepunktet = „hier kann markiert werden".
          marks.setHintUnderline(words[i].start, words[i].end,
              context.colors.textDim.withValues(alpha: 0.5));
        }
      }
    }
    if (runStart != null) brushRuns.add((start: runStart, end: words.last.end));
    // Aufgaben bleiben AUCH beim Pinseln unterstrichen (sonst sieht man nicht,
    // welche Stellen gesperrt sind — Geräte-Feedback 2026-07-24).
    for (final s in widget.taskSpans) {
      marks.setUnderline(s.start, s.end, s.color);
    }

    final scaler = MediaQuery.textScalerOf(context);

    // Wörter, die zu einer Aufgabe gehören: für den Pinsel gesperrt (sonst
    // stünde die Aufgaben-Unterstreichung in der alten Farbe über Text in einer
    // neuen Kategorie). Kommt fertig vom Screen — dieselbe Menge, die auch die
    // Aufgaben-Auswahl sperrt (im Pinsel-Modus gibt es keine aktive Auswahl).
    final locked = widget.lockedWords;

    // EIN Span-Baum für Anzeige, Treffer-Erkennung und Marken-Painter — so
    // können die drei nicht auseinanderlaufen.
    final root = marks.build(style: base);

    return _EditTextBox(
      child: LayoutBuilder(builder: (context, constraints) {
      // Layout für die Pointer→Wort-Zuordnung — identisch zum gerenderten Text
      // (gleicher Span, gleiche Metrik/Strut, gleiche Breite).
      final tp = TextPainter(
          text: root,
          textDirection: Directionality.of(context),
          textScaler: scaler,
          strutStyle: _editStrut(base))
        ..layout(maxWidth: constraints.maxWidth);

      // Antippen exakt, Ziehen mit „nächstliegendem Wort" (s. [wordIndexAt]).
      int? wordAt(Offset local) =>
          wordIndexAt(words, tp.getPositionForOffset(local).offset);
      int? wordNear(Offset local) => wordIndexAt(
          words, tp.getPositionForOffset(local).offset,
          nearest: true);

      // Bereich Anker..aktuelles Wort setzen; verlassene Wörter zurückstellen.
      void applyRange(int from, int to) {
        final lo = from < to ? from : to;
        final hi = from < to ? to : from;
        var blocked = false;
        final next = <int>{};
        for (var i = lo; i <= hi; i++) {
          if (locked.contains(i)) {
            blocked = true;
            continue;
          }
          next.add(i);
        }
        for (final i in _strokeApplied.difference(next)) {
          widget.onRestoreWord(i, _strokeOrig[i]);
        }
        for (final i in next.difference(_strokeApplied)) {
          _strokeOrig[i] = widget.wordCatIdOf(i);
          _strokeAdd ??= !widget.isMarked(i);
          widget.onSetWord(i, add: _strokeAdd!);
        }
        _strokeApplied = next;
        if (blocked) widget.onBlockedByTask();
      }

      void endStroke() {
        _anchorWord = null;
        _strokeAdd = null;
        _strokeOrig.clear();
        _strokeApplied = {};
        widget.onStrokeEnd();
      }

      final richText = RichText(
        key: const ValueKey('word-mark-text'),
        text: root,
        textScaler: scaler,
        strutStyle: _editStrut(base),
        textDirection: Directionality.of(context),
      );

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Tap-Erkennung MUSS hier liegen: sonst gewinnt der äußere „Rausklicken"-
        // Tap die Arena und ein einzelnes Wort anzutippen bräche das Markieren ab
        // (Geräte-Feedback 2026-07-24). Der Pan-Zweig zieht Bereiche.
        onTapUp: (d) {
          final i = wordAt(d.localPosition);
          if (i == null) return;
          _strokeAdd = null;
          _strokeOrig.clear();
          _strokeApplied = {};
          applyRange(i, i);
          endStroke();
        },
        onPanDown: (d) {
          _strokeAdd = null;
          _strokeOrig.clear();
          _strokeApplied = {};
          _anchorWord = wordAt(d.localPosition);
        },
        onPanStart: (d) {
          final a = _anchorWord;
          if (a == null) return;
          applyRange(a, wordNear(d.localPosition) ?? a);
        },
        onPanUpdate: (d) {
          final a = _anchorWord;
          if (a == null) return;
          applyRange(a, wordNear(d.localPosition) ?? a);
        },
        onPanEnd: (_) => endStroke(),
        onPanCancel: endStroke,
        child: brushRuns.isEmpty
            ? richText
            : AnimatedBuilder(
                animation: widget.pulse,
                builder: (context, child) {
                  // Mockup scMarkPulse: Hintergrund pulsiert ~15 % ↔ 30 %.
                  // Runde Marke hinter dem Text; der Text selbst wird NICHT neu
                  // gebaut (`child`) — sonst ruckelt das Wischen.
                  final t = Curves.easeInOut.transform(widget.pulse.value);
                  return CustomPaint(
                    painter: _HighlightPainter(
                      span: root,
                      ranges: [
                        for (final r in brushRuns)
                          (start: r.start, end: r.end, color: brushColor),
                      ],
                      opacity: 0.15 + 0.15 * t,
                      scaler: scaler,
                      textDirection: Directionality.of(context),
                      radius: 4,
                    ),
                    child: child,
                  );
                },
                child: richText,
              ),
      );
    }),
    );
  }
}

/// Basisstil des Fließtexts im BEARBEITEN-Modus — eine Quelle für Textfeld,
/// Pinsel-Ansicht und Aufgaben-Auswahl, damit der Text beim Umschalten nicht
/// springt (Geräte-Feedback 2026-07-24).
TextStyle _editTextStyle(BuildContext context) => DefaultTextStyle.of(context)
    .style
    .merge(TextStyle(fontSize: 17, height: 1.72, color: context.colors.textSoft));

/// Der Strut, den ein `TextField` intern verwendet — die Nur-Text-Ansichten
/// nutzen ihn ebenfalls, sonst wären die Zeilenhöhen minimal anders.
StrutStyle _editStrut(TextStyle base) =>
    StrutStyle.fromTextStyle(base, forceStrutHeight: true);

/// Rahmen/Polsterung des Bearbeiten-Textfelds — als [InputDecoration], damit
/// Textfeld UND Nur-Text-Ansichten DIESELBE Dekoration benutzen.
InputDecoration _editFieldDecoration(BuildContext context) {
  OutlineInputBorder border(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c),
      );
  return InputDecoration(
    filled: true,
    fillColor: context.colors.inset,
    contentPadding: const EdgeInsets.all(14),
    border: border(context.colors.border3),
    enabledBorder: border(context.colors.border3),
    focusedBorder: border(context.colors.border2),
  );
}

/// Rahmen um die Nur-Text-Ansichten (Pinsel, Aufgaben-Auswahl). Bewusst ein
/// echter [InputDecorator] mit derselben [InputDecoration] wie das Textfeld —
/// eine nachgebaute Container-Polsterung saß 3 px daneben (gemessen: der
/// Dekorator rückt den Inhalt bei Outline-Rahmen zusätzlich ein), und der Text
/// sprang beim Umschalten. So ist die Geometrie per Konstruktion gleich; einzig
/// den Cursor-Platz ([editableCaretMargin]), den `EditableText` INTERN von der
/// Textbreite abzieht, müssen wir hier selbst abziehen.
class _EditTextBox extends StatelessWidget {
  const _EditTextBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: _editFieldDecoration(context),
      child: Padding(
        padding: const EdgeInsets.only(right: editableCaretMargin),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// Aufgaben-AUSWAHL im Bearbeiten-Modus (nur beim Hinzufügen aktiv): der
/// bereinigte Text mit Kategorie-Farben + Aufgaben-Unterstreichungen. Über den
/// Text ziehen wählt EINEN zusammenhängenden Bereich (unterstrichen +
/// Kategoriefarbe + Puls); die Sprechblase darüber zeigt NUR ✓ (den Text sieht
/// man ja markiert). ✓ setzt die Aufgabe. Eine BESTEHENDE Aufgabe antippen zeigt
/// stattdessen eine ✕-Sprechblase (entfernen); nochmal antippen schließt sie.
/// Im [deleteMode] (Sheet → „Aufgabe entfernen") pulsieren ALLE bestehenden
/// Aufgaben und es wird nichts Neues markiert.
class _EditTaskArea extends StatefulWidget {
  const _EditTaskArea({
    required this.draftText,
    required this.taskSpans,
    required this.wordColorOf,
    required this.activeTaskId,
    required this.deleteMode,
    required this.pulse,
    required this.onSelectRange,
    required this.onClearSelection,
    required this.onConfirm,
    required this.onRemoveTask,
  });
  final String draftText;
  final List<_EditTaskSpan> taskSpans;
  final Color? Function(int wordIndex) wordColorOf;
  final String? activeTaskId;

  /// Lösch-Modus: ALLE bestehenden Aufgaben pulsieren, Antippen bietet ✕ an;
  /// es wird nichts Neues markiert. Nach dem Löschen bleibt der Modus an.
  final bool deleteMode;
  final Animation<double> pulse;

  /// Zusammenhängenden Wort-Bereich [von..bis] auswählen (Ziehen/Antippen).
  final void Function(int fromWord, int toWord) onSelectRange;

  /// Auswahl ganz verwerfen (letztes gewähltes Wort nochmal antippen) — der
  /// Aufgaben-Modus bleibt dabei an.
  final VoidCallback onClearSelection;
  final VoidCallback onConfirm;

  /// Bestehende/gesetzte Aufgabe entfernen (Schlüssel = Aufgaben- oder Draft-ID).
  final ValueChanged<String> onRemoveTask;

  @override
  State<_EditTaskArea> createState() => _EditTaskAreaState();
}

class _EditTaskAreaState extends State<_EditTaskArea> {
  int? _anchorWord; // Startwort des aktuellen Ziehens
  String? _removeKey; // angetippte bestehende Aufgabe → ✕-Sprechblase

  @override
  Widget build(BuildContext context) {
    final text = widget.draftText;
    final words = wordSpans(text);

    // Angetippte bestehende Aufgabe: ist sie (nach dem Entfernen) weg, fällt die
    // ✕-Sprechblase mit weg.
    final removeKey =
        widget.taskSpans.any((s) => s.key == _removeKey) ? _removeKey : null;
    final marks = TextMarks(text);
    for (var i = 0; i < words.length; i++) {
      marks.setColor(words[i].start, words[i].end, widget.wordColorOf(i));
    }
    final activeRanges = <({int start, int end, Color color})>[];
    // Wörter der laufenden Auswahl — fürs „dasselbe Wort nochmal antippen".
    final activeWords = <int>{};
    for (final s in widget.taskSpans) {
      marks.setUnderline(s.start, s.end, s.color);
      // Gepulst hervorgehoben: die laufende Auswahl, die angetippte Aufgabe —
      // im Lösch-Modus ALLE (damit man sieht, was man entfernen kann).
      if (s.active || s.key == removeKey || widget.deleteMode) {
        activeRanges.add((start: s.start, end: s.end, color: s.color));
      }
      if (s.active) {
        for (var k = 0; k < words.length; k++) {
          if (words[k].start < s.end && words[k].end > s.start) {
            activeWords.add(k);
          }
        }
      }
    }

    final base = _editTextStyle(context);
    final scaler = MediaQuery.textScalerOf(context);
    final root = marks.build(style: base);

    return _EditTextBox(
      child: LayoutBuilder(builder: (context, constraints) {
      final tp = TextPainter(
          text: root,
          textDirection: Directionality.of(context),
          textScaler: scaler,
          strutStyle: _editStrut(base))
        ..layout(maxWidth: constraints.maxWidth);

      // Immer das nächstliegende Wort: hier wird gezogen, nicht getippt.
      int? wordAt(Offset local) => wordIndexAt(
          words, tp.getPositionForOffset(local).offset,
          nearest: true);

      // Rechteck der ERSTEN ZEILE eines Bereichs — die Sprechblase sitzt mittig
      // darüber. Wichtig: über ALLE Kästen dieser Zeile vereinigen, nicht nur
      // `boxes.first` — eine Auswahl zerfällt in mehrere Kästen (je Stil-Wechsel,
      // z. B. wo eine andere Kategorie beginnt), sonst zentriert die Blase über
      // dem ersten Schnipsel statt über dem Satz (Geräte-Befund 2026-07-24).
      Rect? rectOf(bool Function(_EditTaskSpan) test) {
        for (final s in widget.taskSpans) {
          if (!test(s)) continue;
          final boxes = tp.getBoxesForSelection(
              TextSelection(baseOffset: s.start, extentOffset: s.end));
          if (boxes.isEmpty) continue;
          var rect = boxes.first.toRect();
          for (final b in boxes.skip(1)) {
            final r = b.toRect();
            // Nur dieselbe (erste) Zeile — Zeilenwechsel erkennt man am Sprung
            // der Oberkante um mehr als eine halbe Zeilenhöhe.
            if ((r.top - rect.top).abs() > rect.height / 2) break;
            rect = rect.expandToInclude(r);
          }
          return rect;
        }
        return null;
      }

      // Bestehende Aufgabe unter diesem Wort (nicht die laufende Auswahl).
      String? existingTaskAt(int wordIndex) {
        final w = words[wordIndex];
        for (final s in widget.taskSpans) {
          if (!widget.deleteMode &&
              (s.active || s.key == widget.activeTaskId)) {
            continue;
          }
          if (s.start < w.end && s.end > w.start) return s.key;
        }
        return null;
      }

      final richText = RichText(
        key: const ValueKey('task-select-text'),
        text: root,
        textScaler: scaler,
        strutStyle: _editStrut(base),
        textDirection: Directionality.of(context),
      );

      final gesture = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final w = wordAt(d.localPosition);
          if (w == null) return;
          // Auf eine bestehende Aufgabe getippt → ✕-Sprechblase (entfernen)
          // statt eine neue Auswahl zu starten. Nochmal antippen schließt sie
          // wieder (Toggle).
          final hit = existingTaskAt(w);
          if (hit != null) {
            setState(() => _removeKey = _removeKey == hit ? null : hit);
            return;
          }
          setState(() => _removeKey = null);
          // Im Lösch-Modus wird NICHTS Neues markiert.
          if (widget.deleteMode) return;
          // Dasselbe (einzige) Wort nochmal antippen = Auswahl aufheben —
          // sonst bliebe immer ein Wort übrig, das man nicht mehr loswird.
          if (activeWords.length == 1 && activeWords.contains(w)) {
            widget.onClearSelection();
            return;
          }
          widget.onSelectRange(w, w); // ein Wort auswählen
        },
        // HIER NICHT `_removeKey` löschen: onPanDown feuert schon beim
        // Fingerauflegen — also VOR onTapUp. Das machte das Umschalten der
        // ✕-Sprechblase unmöglich (Tap räumte sie erst weg und setzte sie
        // sofort wieder). Weg ist sie beim Ziehen (onPanStart) oder beim
        // Antippen einer anderen Stelle (onTapUp).
        onPanDown: (d) {
          _anchorWord = widget.deleteMode ? null : wordAt(d.localPosition);
        },
        onPanStart: (d) {
          if (widget.deleteMode) return;
          if (_removeKey != null) setState(() => _removeKey = null);
          final w = wordAt(d.localPosition);
          _anchorWord ??= w;
          if (_anchorWord != null && w != null) {
            widget.onSelectRange(_anchorWord!, w);
          }
        },
        onPanUpdate: (d) {
          if (widget.deleteMode) return;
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
                      textDirection: Directionality.of(context),
                      radius: 4,
                    ),
                    child: child,
                  );
                },
                child: richText,
              ),
      );

      // Sprechblase: ✓ über der aktiven Auswahl (Aufgabe setzen) bzw. ✕ über
      // einer angetippten bestehenden Aufgabe (entfernen). Nur eines von beiden.
      final Rect? rect = removeKey != null
          ? rectOf((s) => s.key == removeKey)
          : (widget.activeTaskId == null ? null : rectOf((s) => s.active));
      return Stack(
        clipBehavior: Clip.none,
        children: [
          gesture,
          if (rect != null)
            Positioned(
              top: rect.top - 46 >= 0 ? rect.top - 46 : rect.bottom + 8,
              // Mittig über der Auswahl (Blase ist 46 breit: 34 + 2×5 Polster + Rand).
              left: (rect.center.dx - 23)
                  .clamp(0.0, (constraints.maxWidth - 46).clamp(0.0, double.infinity)),
              child: removeKey != null
                  ? _TaskBubble(
                      key: const ValueKey('remove-task-bubble'),
                      icon: Icons.delete_outline_rounded,
                      color: AppColors.coral,
                      onTap: () {
                        setState(() => _removeKey = null);
                        widget.onRemoveTask(removeKey);
                      },
                    )
                  : _TaskBubble(
                      icon: Icons.check_rounded,
                      color: context.colors.accent,
                      onTap: widget.onConfirm,
                    ),
            ),
        ],
      );
    }),
    );
  }
}

/// Sprechblase über einer Aufgaben-Stelle: EINE runde Aktion — ✓ (Auswahl als
/// Aufgabe setzen) bzw. 🗑 (bestehende Aufgabe entfernen).
class _TaskBubble extends StatelessWidget {
  const _TaskBubble({
    super.key,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: onTap,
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
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: c.onAccent),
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

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final t = value.text;
    final marks = TextMarks(t);
    final words = wordSpans(t);
    for (var i = 0; i < words.length; i++) {
      marks.setColor(words[i].start, words[i].end, wordColorOf(i));
    }
    // Aufgaben-Unterstreichung über den GANZEN Bereich (inkl. Leerzeichen) —
    // sonst wirkt sie wortweise zerhackt (Geräte-Feedback 2026-07-24).
    for (final s in taskSpans) {
      marks.setUnderline(s.start, s.end, s.color);
    }
    return marks.build(style: style);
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
    this.trailingAction,
  });
  final String title;
  final String subtitle;
  final List<Category> categories;

  /// Optionale Aktion rechts oben (im Aufgaben-Sheet: „Aufgabe entfernen" →
  /// Lösch-Modus). Poppt mit [kDeleteTasks].
  final String? trailingAction;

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
            Row(children: [
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w600, color: context.colors.text)),
              ),
              // Rechts oben: in den Lösch-Modus wechseln (bestehende Aufgaben).
              if (trailingAction case final action?)
                PressableScale(
                  onTap: () => Navigator.of(context).pop(kDeleteTasks),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: context.colors.coralSurf,
                      border: Border.all(color: context.colors.coralBorder),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.delete_outline_rounded,
                          size: 15, color: AppColors.coral),
                      const SizedBox(width: 5),
                      Text(action,
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.coral)),
                    ]),
                  ),
                ),
            ]),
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

