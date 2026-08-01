part of 'detail_screen.dart';

/// Titel-Zeile im Detail-Kopf (Design „Notiz-Titel Optionen", 2b): 16px, w500,
/// letterSpacing −0.1 — unbestätigt kursiv/`text3`, bestätigt normal/`text2`;
/// bewusst KEIN „Vorschlag"-Badge (Kursiv + gedämpfte Farbe sind das Signal).
/// Tap schaltet auf ein dekorloses einzeiliges TextField (gleicher Mechanismus
/// wie andere Inline-Edits); Submit/Fokusverlust ruft [onCommit] mit dem
/// getrimmten Text. [hint] erscheint nur, wenn [title] leer ist (das passiert
/// nur im Bearbeiten-Modus — die Anzeige blendet leere Titel ganz aus).
class _EntryTitle extends StatefulWidget {
  const _EntryTitle({
    required this.title,
    required this.confirmed,
    required this.hint,
    required this.onCommit,
    this.onEditingChanged,
    this.trailing,
  });
  final String title;
  final bool confirmed;
  final String hint;
  final ValueChanged<String> onCommit;

  /// Meldet dem Screen, ob das Inline-Titelfeld gerade offen ist — der Screen
  /// darf das obere Chrome dann nicht einklappen (sonst würde das Textfeld beim
  /// Öffnen der Tastatur entfernt und der Fokus ginge sofort verloren).
  final ValueChanged<bool>? onEditingChanged;
  final Widget? trailing;

  @override
  State<_EntryTitle> createState() => _EntryTitleState();
}

class _EntryTitleState extends State<_EntryTitle> {
  bool _editing = false;
  late final TextEditingController _controller = TextEditingController();
  late final FocusNode _focusNode = FocusNode()..addListener(_onFocus);

  // Fokusverlust während des Editierens = Commit (wie Submit) — sonst ginge
  // die Eingabe beim Tippen daneben verloren.
  void _onFocus() {
    if (!_focusNode.hasFocus && _editing) _commit();
  }

  void _commit() {
    if (!_editing) return;
    setState(() => _editing = false);
    widget.onEditingChanged?.call(false);
    widget.onCommit(_controller.text.trim());
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  TextStyle _style(BuildContext context) => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w500,
        letterSpacing: -0.1,
        fontStyle: widget.confirmed ? FontStyle.normal : FontStyle.italic,
        color: widget.confirmed ? context.colors.text2 : context.colors.text3,
      );

  @override
  Widget build(BuildContext context) {
    final style = _style(context);
    final Widget body;
    if (_editing) {
      body = TextField(
        controller: _controller,
        focusNode: _focusNode,
        autofocus: true,
        maxLines: 1,
        style: style,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _commit(),
        decoration: InputDecoration(
          isDense: true,
          isCollapsed: true,
          border: InputBorder.none,
          hintText: widget.hint,
          hintStyle: style.copyWith(color: context.colors.textDim),
        ),
      );
    } else {
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _controller.text = widget.title;
          setState(() => _editing = true);
          widget.onEditingChanged?.call(true);
        },
        child: widget.title.isEmpty
            // Nur im Bearbeiten-Modus sichtbar (Anzeige blendet leere Titel aus).
            ? Text(widget.hint,
                style: style.copyWith(color: context.colors.textDim))
            : Text(widget.title,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      );
    }
    final trailing = widget.trailing;
    // FESTE Zeilenhöhe in BEIDEN Modi: das ↻-Icon daneben ist höher als der
    // Text und machte die Zeile im Bearbeiten-Modus größer — alles darunter
    // sprang beim Umschalten (Geräte-Feedback 2026-07-24). Ein Verstecken des
    // Icons aus dem Layout scheidet aus: außerhalb der Elternfläche gezeichnete
    // Kinder bekommen keine Tap-Events mehr. Also bekommt die Ansicht dieselbe
    // Höhe (etwas mehr Luft) statt der Bearbeiten-Modus weniger.
    return SizedBox(
      height: titleRowHeight,
      child: Row(children: [
        Expanded(
            child: Align(
                alignment: Alignment.centerLeft,
                child: Semantics(label: widget.hint, child: body))),
        if (trailing != null) ...[const SizedBox(width: 8), trailing],
      ]),
    );
  }
}

/// Höhe der Titel-Zeile — bestimmt vom ↻-Knopf im Bearbeiten-Modus (30) und
/// deshalb in der Ansicht genauso hoch.
const double titleRowHeight = 30;

/// Kompakte Icon-Variante der Regenerieren-Aktion (↻) neben der Titel-Zeile im
/// Bearbeiten-Modus — gleiche Optik-Familie wie [_RegenAction], nur ohne Label.
class _TitleRegenIcon extends StatelessWidget {
  const _TitleRegenIcon({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: 30, height: 30,
        decoration: BoxDecoration(
          color: context.colors.surface,
          border: Border.all(color: context.colors.border),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: busy
              ? SizedBox(
                  width: 13, height: 13,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: context.colors.accent))
              : Icon(Icons.refresh_rounded,
                  size: 15, color: context.colors.text2),
        ),
      ),
    );
  }
}

class _CleanTab extends StatefulWidget {
  const _CleanTab({
    required this.text,
    required this.statements,
    required this.tasks,
    required this.catFor,
    required this.highlightCatId,
    required this.pulse,
    required this.markdown,
    required this.onShareMarkdown,
  });
  final String text;
  final List<Statement> statements;
  final List<Task> tasks;
  final Category? Function(String?) catFor;
  final String? highlightCatId;
  final Animation<double> pulse;
  final String markdown;
  final Future<void> Function() onShareMarkdown;

  @override
  State<_CleanTab> createState() => _CleanTabState();
}

class _CleanTabState extends State<_CleanTab> {
  bool _markdown = false;

  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) {
      return Text(AppLocalizations.of(context)!.noCleanedText,
          style: TextStyle(fontSize: 16, height: 1.72, color: context.colors.textDim));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Fließtext / Markdown — rechtsbündig wie im Design-Mockup. Im
        // Bearbeiten-Modus steht an genau dieser Stelle die Hinweiszeile
        // ([_EditHint]); beide sind gleich aufgebaut (14px-Zeile + 5px), damit
        // der Text darunter beim Umschalten nicht springt.
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _SubToggle(label: AppLocalizations.of(context)!.flowTextLabel, active: !_markdown, onTap: () => setState(() => _markdown = false)),
            const SizedBox(width: 16),
            _SubToggle(label: AppLocalizations.of(context)!.markdownLabel, active: _markdown, onTap: () => setState(() => _markdown = true)),
          ],
        ),
        const SizedBox(height: 13),
        if (_markdown)
          _MarkdownView(
              markdown: widget.markdown, onShare: widget.onShareMarkdown)
        else
          _HighlightableText(
            text: widget.text,
            statements: widget.statements,
            tasks: widget.tasks,
            catFor: widget.catFor,
            highlightCatId: widget.highlightCatId,
            pulse: widget.pulse,
          ),
      ],
    );
  }
}

class _SubToggle extends StatelessWidget {
  const _SubToggle({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Statt statischer TextDecoration.underline: eine eigene Unterstreichung, die
    // beim Umschalten aus der Mitte herauswächst.
    //
    // Aufbau als Stack: der Text (nicht-positioniert) bestimmt die Größe, der
    // Balken liegt positioniert darunter und spannt genau die Textbreite.
    // Zwei Sackgassen, die hier vermieden werden:
    //  - `AnimatedContainer.transform`: dessen Matrix4Tween ZERLEGT die Matrix
    //    (decompose); eine Skalierung auf 0 ist singulär → Balken blieb weg.
    //  - `IntrinsicWidth` + `FractionallySizedBox`: dessen intrinsische Breite
    //    teilt durch den widthFactor → bei 0 unendlich → Layout-Assertion.
    //    Im Positioned fragt niemand Intrinsics ab, dort ist widthFactor 0 sicher.
    return PressableScale(
      onTap: onTap,
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? context.colors.text : context.colors.textMut,
                ),
              ),
              const SizedBox(height: 5), // Platz für die Unterstreichung
            ],
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 2,
            child: AnimatedFractionallySizedBox(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.center,
              widthFactor: active ? 1.0 : 0.0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.colors.text,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Markdown-Ansicht des Eintrags: „Ansicht" (aus dem Quelltext gerendert) ↔
/// „Quelltext" (roher Markdown, auswählbar) + Kopieren. Quelle: [buildEntryMarkdown].
/// Winziger zeilenweiser Renderer (wir erzeugen den Markdown selbst, Struktur ist
/// einfach) — kein externer Parser.
class _MarkdownView extends StatefulWidget {
  const _MarkdownView({required this.markdown, required this.onShare});
  final String markdown;

  /// Öffnet das System-Teilen-Sheet mit dem Eintrag als `.md`-Datei.
  final Future<void> Function() onShare;

  @override
  State<_MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<_MarkdownView> {
  bool _source = false;
  bool _sharing = false;

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.markdown));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.markdownCopied)),
    );
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await widget.onShare();
    } catch (error) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.actionFailed(l10n.shareMarkdown, '$error'))),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap) =>
      PressableScale(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            color: context.colors.surface,
            border: Border.all(color: context.colors.border),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 15, color: context.colors.text2),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text2)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _SubToggle(label: AppLocalizations.of(context)!.viewLabel, active: !_source, onTap: () => setState(() => _source = false)),
            const SizedBox(width: 16),
            _SubToggle(label: AppLocalizations.of(context)!.sourceLabel, active: _source, onTap: () => setState(() => _source = true)),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: context.colors.deep,
            border: Border.all(color: context.colors.surface2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: _source
              ? SelectableText(
                  widget.markdown,
                  style: TextStyle(
                      fontFamily: 'monospace', fontSize: 12.5, height: 1.7, color: context.colors.text3),
                )
              : _MarkdownRendered(markdown: widget.markdown),
        ),
        const SizedBox(height: 13),
        Row(children: [
          _actionChip(Icons.copy_rounded,
              AppLocalizations.of(context)!.copyMarkdown, _copy),
          const SizedBox(width: 10),
          _actionChip(Icons.share_rounded,
              AppLocalizations.of(context)!.shareMarkdown, _share),
        ]),
      ],
    );
  }
}

/// Rendert den selbst erzeugten Markdown zeilenweise (Frontmatter, `#`/`##`,
/// `-`-Bullet, Absatz) — 1:1 aus dem Quelltext.
class _MarkdownRendered extends StatelessWidget {
  const _MarkdownRendered({required this.markdown});
  final String markdown;

  @override
  Widget build(BuildContext context) {
    final widgets = <Widget>[];
    var inFront = false;
    final frontRows = <Widget>[];

    void flushFront() {
      if (frontRows.isEmpty) return;
      widgets.add(Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: context.colors.inset)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: List.of(frontRows)),
      ));
      frontRows.clear();
    }

    for (final line in markdown.split('\n')) {
      if (line.trim() == '---') {
        if (inFront) flushFront();
        inFront = !inFront;
        continue;
      }
      if (inFront) {
        final i = line.indexOf(':');
        if (i > 0) {
          frontRows.add(Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: 88,
                child: Text(line.substring(0, i),
                    style: TextStyle(fontSize: 13, color: context.colors.textDim2)),
              ),
              Expanded(
                child: Text(line.substring(i + 1).trim(),
                    style: TextStyle(fontSize: 13, color: context.colors.text2)),
              ),
            ]),
          ));
        }
        continue;
      }
      if (line.startsWith('# ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 8),
          child: Text(line.substring(2),
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: context.colors.text, height: 1.3)),
        ));
      } else if (line.startsWith('## ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Text(line.substring(3).toUpperCase(),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5, color: context.colors.textDim2)),
        ));
      } else if (line.startsWith('- ')) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 6, height: 6, margin: const EdgeInsets.only(top: 7, right: 11),
                decoration: BoxDecoration(color: context.colors.textDim, shape: BoxShape.circle)),
            Expanded(child: Text(line.substring(2),
                style: TextStyle(fontSize: 15, height: 1.5, color: context.colors.text2))),
          ]),
        ));
      } else if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
      } else {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(line, style: TextStyle(fontSize: 15, height: 1.7, color: context.colors.text2)),
        ));
      }
    }
    flushFront();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: widgets);
  }
}

/// Fließtext mit farbigen Kategorie-Phrasen (reine Anzeige): ein gewählter Tag
/// lässt seine Stellen pulsierend aufleuchten (Hintergrund IM Span, s.
/// [TextMarks]). Das Bearbeiten läuft separat über [_EditCleanArea].
/// Farbige Char-Bereiche der Aufgaben-Unterstreichung: [taskAnchorRanges]
/// (reine Logik) + Kategoriefarbe je Aufgabe. Ohne Kategorie → [fallback].
List<({int start, int end, Color color})> taskRangesIn(
  String text,
  List<Task> tasks,
  Category? Function(String?) catFor, {
  required Color fallback,
}) {
  final out = <({int start, int end, Color color})>[];
  final anchors = [for (final t in tasks) t.sourceText ?? t.text];
  for (final r in taskAnchorRanges(text, anchors)) {
    final cat = catFor(tasks[r.index].categoryId);
    out.add((
      start: r.start,
      end: r.end,
      color: cat != null ? Color(cat.colorValue) : fallback,
    ));
  }
  return out;
}

class _HighlightableText extends StatefulWidget {
  const _HighlightableText({
    required this.text,
    required this.statements,
    required this.tasks,
    required this.catFor,
    required this.highlightCatId,
    required this.pulse,
  });
  final String text;
  final List<Statement> statements;
  final List<Task> tasks;
  final Category? Function(String?) catFor;
  final String? highlightCatId;
  final Animation<double> pulse;

  @override
  State<_HighlightableText> createState() => _HighlightableTextState();
}

class _HighlightableTextState extends State<_HighlightableText> {
  @override
  Widget build(BuildContext context) {
    final text = widget.text;

    // Zeichenweise sammeln (Kategorie-Farbe + Aufgaben-Unterstreichung können
    // sich überlappen), dann als Spans verschmelzen — s. [TextMarks].
    final marks = TextMarks(text);
    final ranges = <({int start, int end, Color color})>[]; // Pulse-Highlight
    // Cursor-Matching: doppelt vorkommende Segmente treffen ihr JEWEILIGES
    // Vorkommen statt beide das erste.
    for (final r in matchPhrasesInOrder(
        text, [for (final s in widget.statements) s.text])) {
      final s = widget.statements[r.phraseIndex];
      final cat = widget.catFor(s.categoryId);
      final color = cat != null ? Color(cat.colorValue) : context.colors.textFaint;
      marks.setColor(r.start, r.end, color);
      if (s.categoryId == widget.highlightCatId) {
        ranges.add((start: r.start, end: r.end, color: color));
      }
    }
    for (final r in taskRangesIn(text, widget.tasks, widget.catFor,
        fallback: context.colors.textDim)) {
      marks.setUnderline(r.start, r.end, r.color);
    }

    final base = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontSize: 17, height: 1.72, color: context.colors.textSoft));
    final scaler = MediaQuery.textScalerOf(context);
    final root = marks.build(style: base);

    // Ansichtsmodus: der Fließtext ist auswählbar/kopierbar (langes Drücken →
    // Auswahl + Kopieren). Bearbeitet wird separat über [_EditCleanArea].
    // `style` explizit mitgeben, damit der Painter denselben Stil layoutet.
    final richText =
        SelectableText.rich(root, style: base, textScaler: scaler);
    if (ranges.isEmpty) return richText;

    // Angetippter Tag: seine Stellen pulsieren (runde Marke hinter dem Text).
    // Der Painter bekommt denselben Span, denselben Scaler UND dieselbe
    // Umbruchbreite wie das SelectableText — inkl. des Cursor-Abzugs, den
    // RenderEditable intern nimmt ([editableCaretMargin]); ohne den brach er
    // anders um und die Marke saß auf manchen Zeilen verschoben.
    return AnimatedBuilder(
      animation: widget.pulse,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(widget.pulse.value);
        return CustomPaint(
          painter: _HighlightPainter(
            span: root,
            ranges: ranges,
            opacity: 0.14 + 0.22 * t,
            scaler: scaler,
            textDirection: Directionality.of(context),
            widthInset: editableCaretMargin,
          ),
          child: child,
        );
      },
      child: richText,
    );
  }
}

/// Runde, pulsierende Markierung HINTER dem Text. Bewusst ein Painter (kein
/// `TextStyle.background`): nur so gibt es runde Ecken, und die Animation
/// zeichnet pro Bild nur neu, statt den Span-Baum neu zu bauen — sonst ruckelt
/// das Wischen (Geräte-Befund 2026-07-24).
///
/// BEDINGUNG für exakten Sitz: [span], [scaler] und die Layout-Breite müssen
/// denen des rendernden Widgets entsprechen. Hinter einem `EditableText`
/// (`TextField`/`SelectableText`) ist die Textbreite um [widthInset] kleiner als
/// das Widget ([editableCaretMargin]); hinter einem `RichText` ist sie gleich.
class _HighlightPainter extends CustomPainter {
  _HighlightPainter({
    required this.span,
    required this.ranges,
    required this.opacity,
    required this.scaler,
    required this.textDirection,
    this.radius = 4,
    this.widthInset = 0,
  });
  final TextSpan span;
  final List<({int start, int end, Color color})> ranges;
  final double opacity;
  final TextScaler scaler;
  final TextDirection textDirection;
  final double radius;
  final double widthInset;

  /// Seitlicher Überstand; vertikal bewusst NEGATIV — die Marke soll schlank am
  /// Text liegen und benachbarte Zeilen nicht berühren (Geräte-Feedback).
  static const _padX = 1.5;
  static const _padY = -1.5;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(text: span, textDirection: textDirection, textScaler: scaler)
      ..layout(maxWidth: (size.width - widthInset).clamp(0.0, double.infinity));
    for (final r in ranges) {
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: r.start, extentOffset: r.end),
        boxHeightStyle: ui.BoxHeightStyle.tight,
      );
      final paint = Paint()..color = r.color.withValues(alpha: opacity);
      // Ein Bereich zerfällt in EINEN Kasten je Stil-Wechsel (Farbe/Unter-
      // streichung). Zusammenhängende Kästen derselben Zeile ZUERST vereinen —
      // sonst überlappen sich ihre gepolsterten Ränder und die Naht zwischen
      // zwei Wörtern wird dunkler (Geräte-Feedback 2026-07-24).
      for (final rect in _mergeRuns(boxes)) {
        final padded = Rect.fromLTRB(rect.left - _padX, rect.top - _padY,
            rect.right + _padX, rect.bottom + _padY);
        canvas.drawRRect(
            RRect.fromRectAndRadius(padded, Radius.circular(radius)), paint);
      }
    }
  }

  /// Kästen derselben Zeile, die sich berühren, zu einem Rechteck verschmelzen.
  static List<Rect> _mergeRuns(List<ui.TextBox> boxes) {
    final out = <Rect>[];
    for (final b in boxes) {
      final r = b.toRect();
      if (out.isNotEmpty) {
        final last = out.last;
        final sameLine = (r.top - last.top).abs() < last.height / 2;
        // 1 px Toleranz: aneinandergrenzende Kästen sind selten exakt bündig.
        if (sameLine && r.left <= last.right + 1) {
          out[out.length - 1] = last.expandToInclude(r);
          continue;
        }
      }
      out.add(r);
    }
    return out;
  }

  @override
  bool shouldRepaint(_HighlightPainter old) =>
      old.opacity != opacity || old.ranges != ranges || old.span != span;
}

/// Kompakter Hinweis unter den Tags im Bearbeiten-Modus (früher ein großes
/// Banner, das zu viel Platz nahm): eine kleine, dezente Zeile — mit Pinsel
/// „Wörter antippen/wischen für `<Kategorie>`", ohne Pinsel „Tag antippen zum
/// Markieren · Text antippen zum Bearbeiten".
class _CategoryTags extends StatelessWidget {
  const _CategoryTags({
    required this.statements,
    required this.catFor,
    required this.selectedId,
    required this.pulse,
    required this.onTap,
  });
  final List<Statement> statements;
  final Category? Function(String?) catFor;
  final String? selectedId;
  final Animation<double> pulse;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final ids = <String>[];
    for (final s in statements) {
      if (seen.add(s.categoryId)) ids.add(s.categoryId);
    }
    if (ids.isEmpty) {
      return Text(AppLocalizations.of(context)!.noCategories,
          style: TextStyle(fontSize: 12, color: context.colors.textDim));
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final id in ids)
          if (catFor(id) case final c?)
            _Tag(
              category: c,
              selected: id == selectedId,
              pulse: pulse,
              onTap: () => onTap(id),
            ),
      ],
    );
  }
}

/// Kategorie-Pill. Angetippt/ausgewählt pulsiert Rand + Glow (Design: scPulseLbl),
/// als visuelle Kopplung zur Hervorhebung im Text.
class _Tag extends StatelessWidget {
  const _Tag({
    required this.category,
    required this.selected,
    required this.pulse,
    required this.onTap,
  });
  final Category category;
  final bool selected;
  final Animation<double> pulse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    final child = Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 7),
      Text(category.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
    ]);
    // Farbige Tap-Welle (Ink) in der Kategorie-Farbe — analog zur Hervorhebung
    // in der unteren Nav-Leiste. Der transparente Material trägt den Splash, die
    // halbtransparente Pill-Füllung liegt darüber (Welle scheint durch). Der
    // bestehende Puls (Auswahl-Glow) bleibt.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: color.withValues(alpha: 0.24),
        highlightColor: color.withValues(alpha: 0.10),
        child: AnimatedBuilder(
          animation: pulse,
          builder: (context, inner) {
            final t = Curves.easeInOut.transform(pulse.value);
            final borderA = selected ? 0.5 + 0.45 * t : 0.35;
            final fillA = selected ? 0.14 + 0.12 * t : 0.12;
            return Container(
              // Feste Höhe + KONSTANTE Randbreite: eine dickere Auswahl-Linie
              // (vorher 1.5 statt 1) vergrößert die Pill und schiebt alles
              // darunter — die Auswahl zeigt sich nur über Farbe/Glow
              // (Geräte-Feedback 2026-07-24).
              height: _tagHeight,
              padding: const EdgeInsets.symmetric(horizontal: 11),
              decoration: BoxDecoration(
                color: color.withValues(alpha: fillA),
                border: Border.all(color: color.withValues(alpha: borderA)),
                borderRadius: BorderRadius.circular(999),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: color.withValues(alpha: 0.30 * (1 - t)),
                          blurRadius: 8,
                          spreadRadius: 1.5 * t,
                        ),
                      ]
                    : null,
              ),
              child: inner,
            );
          },
          child: child,
        ),
      ),
    );
  }
}

// ── Tab bar ───────────────────────────────────────────────────────────────────

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selected, required this.onTab});
  final _Tab selected;
  final ValueChanged<_Tab> onTab;

  @override
  Widget build(BuildContext context) {
    Widget btn(String label, _Tab t) {
      final active = t == selected;
      return Expanded(
        child: PressableScale(
          onTap: () => onTab(t),
          // Aktiv-Hintergrund bewusst OHNE Animation: eine überblendende
          // Markierung ließ die zuletzt gewählte Lasche nachleuchten — der
          // Wechsel wirkte träge/„am falschen Feld" (Geräte-Befund).
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: active ? context.colors.surface2 : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(label, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                    color: active ? context.colors.text : context.colors.textMut)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.colors.inset,
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(children: [
        btn(AppLocalizations.of(context)!.tabSummary, _Tab.summary),
        btn(AppLocalizations.of(context)!.tabCleaned, _Tab.clean),
        btn(AppLocalizations.of(context)!.tabRaw, _Tab.raw),
      ]),
    );
  }
}

// ── Summary view ──────────────────────────────────────────────────────────────

class _SummaryView extends StatelessWidget {
  const _SummaryView({required this.summary, required this.catFor});
  final List<SummaryBullet> summary;
  final Category? Function(String?) catFor;

  @override
  Widget build(BuildContext context) {
    if (summary.isEmpty) {
      return Text(AppLocalizations.of(context)!.noSummary,
          style: TextStyle(fontSize: 16, height: 1.5, color: context.colors.textMut));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in summary)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Container(width: 7, height: 7,
                    decoration: BoxDecoration(
                        color: catFor(b.categoryId) is Category
                            ? Color(catFor(b.categoryId)!.colorValue)
                            : context.colors.textDim,
                        shape: BoxShape.circle)),
              ),
              const SizedBox(width: 11),
              Expanded(child: Text(b.text, style: TextStyle(fontSize: 16, height: 1.5, color: context.colors.textSoft))),
            ]),
          ),
      ],
    );
  }
}

