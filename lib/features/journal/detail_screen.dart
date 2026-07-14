import 'dart:ui' as ui;
import 'package:disponere/core/theme/app_palette.dart';

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/core/text/entry_markdown.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/core/text/word_marks.dart';
import 'package:flutter/services.dart';
import 'package:disponere/core/theme/app_colors.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/pipeline/summary_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/date_text.dart';
import '../../l10n/app_localizations.dart';

enum _Tab { summary, clean, raw }

/// Detail-Ansicht eines gespeicherten Eintrags — angelehnt an das Design-Mockup
/// (Stimme.dc.html): „← Journal"-Header, Datum, Kategorie-Tags, 3 Tabs
/// (Zusammenfassung / Bereinigt / Roh). Eine Kategorie-Tag antippen hebt den Tag
/// samt seiner Textstellen pulsierend hervor — reine Anzeige. Das eigentliche
/// Bearbeiten (Kategorien ändern/entfernen) ist der Bearbeiten-Modus (Phase 2).
class DetailScreen extends ConsumerStatefulWidget {
  const DetailScreen({super.key, required this.recordingId});
  final String recordingId;

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen>
    with SingleTickerProviderStateMixin {
  _Tab _tab = _Tab.clean;
  Recording? _recording;
  List<Statement> _statements = [];
  List<Category> _categories = [];
  bool _loading = true;
  Object? _error;
  // Angetippte Kategorie: ihr Tag + ihre Textstellen werden pulsierend
  // hervorgehoben (Anzeige-Modus).
  String? _highlightCatId;
  bool _editMode = false;
  // Bearbeiten-Draft (Mockup-Modell): Pinsel-Kategorie, Wort-Marks pro
  // Kategorie, Tag-Liste, editierbarer Text. Committet erst „Fertig".
  String? _brushCatId;
  String _draftText = '';
  Map<String, Set<int>> _draftMarks = {};
  List<String> _draftTags = [];
  // catId → gewählte Unterkategorie (null = ohne). Wird beim Commit auf alle
  // Statements dieser Kategorie geschrieben.
  Map<String, String?> _draftSubcats = {};
  bool _draftDirty = false;
  // Neu generierte Zusammenfassung (Teil des Drafts) — erst „Fertig" speichert.
  List<SummaryBullet>? _draftSummary;
  bool _regenBusy = false;
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _load();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final repo = ref.read(repositoryProvider);
    final recR = await repo.getRecording(widget.recordingId);
    final stmtR = await repo.getStatementsForRecording(widget.recordingId);
    final catR = await repo.getCategories(userId: ref.read(currentUserIdProvider));
    if (!mounted) return;
    setState(() {
      if (recR.isErr) {
        _error = recR.error;
      } else {
        _recording = recR.value;
        _statements = stmtR.isOk ? stmtR.value : [];
        _categories = catR.isOk ? catR.value : [];
      }
      _loading = false;
    });
  }

  Category? _catFor(String? id) =>
      _categories.where((c) => c.id == id).firstOrNull;

  // Distinkte Kategorien des Eintrags (in Statement-Reihenfolge) — für Markdown.
  List<Category> _entryCategories() {
    final seen = <String>{};
    final out = <Category>[];
    for (final s in _statements) {
      if (seen.add(s.categoryId)) {
        if (_catFor(s.categoryId) case final c?) out.add(c);
      }
    }
    return out;
  }

  // Markdown-Quelltext des Eintrags mit lokalisierten Überschriften — Quelle für
  // Ansicht, Kopieren UND Export (deterministisch, s. [buildEntryMarkdown]).
  String _entryMarkdown(Recording rec) => buildEntryMarkdown(
        recording: rec,
        categories: _entryCategories(),
        language: rec.language,
        labels: EntryMarkdownLabels(
          date: AppLocalizations.of(context)!.mdDateLabel,
          categories: AppLocalizations.of(context)!.categoriesLabel,
          entry: AppLocalizations.of(context)!.mdEntryLabel,
          summary: AppLocalizations.of(context)!.tabSummary,
          cleaned: AppLocalizations.of(context)!.tabCleaned,
          timeSuffix: AppLocalizations.of(context)!.mdTimeSuffix,
        ),
      );

  // Kategorie-Tag antippen → ihre Stellen im Text hervorheben (Toggle).
  // Reine Anzeige; Hervorhebung ist nur im Bereinigt-Tab sichtbar.
  void _toggleHighlight(String catId) {
    setState(() {
      _highlightCatId = _highlightCatId == catId ? null : catId;
      if (_highlightCatId != null) _tab = _Tab.clean;
    });
  }

  // ── Bearbeiten-Modus (Design-Mockup) ────────────────────────────────────────
  // Das Mockup-Modell: Tag antippen = Kategorie wird zum PINSEL (Tag pulsiert)
  // → Wörter antippen/darüberwischen markiert sie wortgenau für diese Kategorie
  // (nochmal = entfernen). Tags haben ein × (entfernen) + „+ Kategorie" (Picker).
  // Ohne Pinsel ist der Fließtext direkt editierbar. Alles läuft in einem DRAFT:
  // „Fertig" committet (Statements werden aus den Wort-Läufen neu gebaut),
  // Zurück verwirft (mit Rückfrage) — Bugfix: Zurück speicherte vorher trotzdem.
  // Der „+ Kategorie"-Picker hat einen Unterkategorie-Schritt (Mockup), wenn die
  // Kategorie Unterkategorien hat (siehe _pickSubcategory); die Wahl je Tag steht
  // in _draftSubcats und landet beim „Fertig" auf den Statements.
  bool get _brushing => _editMode && _brushCatId != null;

  void _enterEdit() {
    final rec = _recording;
    if (rec == null) return;
    final text = rec.cleanedText ?? rec.rawTranscript;
    final marks = wordMarksFromStatements(
      text,
      [for (final s in _statements) (text: s.text, categoryId: s.categoryId)],
    );
    setState(() {
      _editMode = true;
      _highlightCatId = null;
      _brushCatId = null;
      _tab = _Tab.clean;
      _draftText = text;
      _draftMarks = {for (final e in marks.entries) e.key: {...e.value}};
      // Tag-Reihenfolge: wie die Statements (erste Nennung zählt).
      final seen = <String>{};
      _draftTags = [
        for (final s in _statements)
          if (seen.add(s.categoryId)) s.categoryId,
      ];
      // Unterkategorie je Kategorie aus dem ersten Statement übernehmen.
      final subs = <String, String?>{};
      for (final s in _statements) {
        subs.putIfAbsent(s.categoryId, () => s.subcategory);
      }
      _draftSubcats = subs;
      _draftDirty = false;
    });
  }

  void _exitEditDiscard() {
    setState(() {
      _editMode = false;
      _brushCatId = null;
      _draftMarks = {};
      _draftTags = [];
      _draftSubcats = {};
      _draftDirty = false;
      _draftSummary = null;
      _regenBusy = false;
    });
  }

  /// Zurück im Bearbeiten-Modus: Draft verwerfen — bei Änderungen mit Rückfrage.
  /// (true = Edit-Modus wurde verlassen, Aufrufer darf navigieren/bleiben.)
  Future<bool> _leaveEditMode() async {
    if (!_draftDirty) {
      _exitEditDiscard();
      return true;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text(AppLocalizations.of(context)!.discardChangesTitle),
        content: Text(AppLocalizations.of(context)!.discardChangesBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.keepEditing,
                style: TextStyle(color: context.colors.text2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.discard,
                style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      _exitEditDiscard();
      return true;
    }
    return false;
  }

  /// „Fertig": Draft committen — Statements werden komplett aus den Wort-Läufen
  /// neu gebaut (wörtliche Teilstrings, userConfirmed). Kategorien ohne
  /// markierte Wörter fallen weg (Tags existieren im Datenmodell über Statements).
  Future<void> _commitEdit() async {
    final rec = _recording;
    if (rec == null) return;
    final repo = ref.read(repositoryProvider);
    final newText = _draftText;
    final now = DateTime.now();

    // Neue Statements aus den Läufen bauen (Reihenfolge über Start-Wort-Index).
    final newStatements = <Statement>[];
    for (final catId in _draftTags) {
      for (final run in runsFromWordMarks(newText, _draftMarks[catId] ?? {})) {
        newStatements.add(Statement(
          id: const Uuid().v4(),
          recordingId: rec.id,
          userId: rec.userId,
          text: run.text,
          categoryId: catId,
          subcategory: _draftSubcats[catId],
          confidence: 1.0,
          userConfirmed: true,
          orderIndex: run.firstWord,
          createdAt: now,
          updatedAt: now,
        ));
      }
    }
    newStatements.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    // Alte ersetzen + ggf. Text aktualisieren.
    for (final s in _statements) {
      final res = await repo.deleteStatement(s.id);
      if (res.isErr) {
        if (mounted) _showError(AppLocalizations.of(context)!.save, res.error);
        return;
      }
    }
    for (final s in newStatements) {
      final res = await repo.saveStatement(s);
      if (res.isErr) {
        if (mounted) _showError(AppLocalizations.of(context)!.save, res.error);
        return;
      }
    }
    var updated = rec;
    final textChanged = newText != (rec.cleanedText ?? rec.rawTranscript);
    if (textChanged || _draftSummary != null) {
      updated = rec.copyWith(
        cleanedText: newText,
        summary: _draftSummary ?? rec.summary,
        updatedAt: now,
      );
      final res = await repo.saveRecording(updated);
      if (res.isErr) {
        if (mounted) _showError(AppLocalizations.of(context)!.save, res.error);
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _recording = updated;
      _statements = newStatements;
      _editMode = false;
      _brushCatId = null;
      _draftMarks = {};
      _draftTags = [];
      _draftSubcats = {};
      _draftDirty = false;
      _draftSummary = null;
      _regenBusy = false;
    });
  }

  void _showError(String action, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(
              AppLocalizations.of(context)!.actionFailed(action, '$error'))),
    );
  }

  // Pinsel wählen/abwählen (Tag im Edit-Modus antippen).
  void _toggleBrush(String catId) {
    setState(() => _brushCatId = _brushCatId == catId ? null : catId);
  }

  // Ein Wort für die Pinsel-Kategorie setzen/entfernen (Tap & Wisch-Stroke).
  // INVARIANTE „eine Färbung pro Wort": Beim Setzen wird das Wort aus ALLEN
  // anderen Kategorien entfernt — Übermalen ÜBERSCHREIBT die alte Farbe.
  // (Vorher blieb die alte Markierung bestehen → nach „Fertig" überlappende
  // Statements, die die Anzeige zerlegten.)
  void _setWordMark(int wordIndex, {required bool add}) {
    final brush = _brushCatId;
    if (brush == null) return;
    setState(() {
      if (add) {
        for (final e in _draftMarks.entries) {
          if (e.key != brush) e.value.remove(wordIndex);
        }
        _draftMarks.putIfAbsent(brush, () => <int>{}).add(wordIndex);
      } else {
        _draftMarks[brush]?.remove(wordIndex);
      }
      _draftDirty = true;
    });
  }

  bool _isWordMarked(int wordIndex) =>
      _brushCatId != null &&
      (_draftMarks[_brushCatId]?.contains(wordIndex) ?? false);

  /// Kategorie eines Wortes im Draft (höchstens eine — Invariante).
  String? _draftWordCatId(int wordIndex) {
    for (final catId in _draftTags) {
      if (_draftMarks[catId]?.contains(wordIndex) ?? false) return catId;
    }
    return null;
  }

  /// Farbe eines Wortes im Draft — fürs Editierfeld UND die Pinsel-Ansicht.
  Color? _draftWordColor(int wordIndex) {
    final cat = _catFor(_draftWordCatId(wordIndex));
    return cat != null ? Color(cat.colorValue) : null;
  }

  void _onDraftTextChanged(String v) {
    setState(() {
      // Marks auf den neuen Text übertragen (Wort-Indizes verschieben sich
      // beim Tippen) — sonst wandern die Farben nach einer Einfügung.
      _draftMarks = remapWordMarks(_draftText, v, _draftMarks);
      _draftText = v;
      _draftDirty = true;
    });
  }

  /// „Zusammenfassung neu generieren" (Bearbeiten-Modus): verdichtet den
  /// AKTUELLEN Draft (Text + Wort-Marks) mit derselben Stufe-4-Logik wie die
  /// Pipeline ([buildSummaryBullets] — LLM mit Guards, wörtlicher Fallback).
  /// Ergebnis landet im Draft; erst „Fertig" speichert es.
  Future<void> _regenerateSummary() async {
    if (_regenBusy) return;
    setState(() => _regenBusy = true);
    try {
      final cleanup = ref.read(cleanupProvider);
      // Sprache der AUFNAHME (nicht der aktuellen Einstellung) — rückwirkende
      // Verarbeitung bleibt in der Sprache, in der gesprochen wurde.
      final language = _recording?.language ?? 'de';
      final text = _draftText.trim();
      final sentences = splitSentences(text, language: language);
      final segments = sentences.isEmpty ? [text] : sentences;
      // Kategorie pro Segment: das erste markierte Wort im Satz entscheidet
      // (Marks sind wortgenau; Nutzer-Zuordnung gilt als sicher → conf 1.0).
      final words = wordSpans(text);
      final catByIndex = <int, String>{};
      for (final r in matchPhrasesInOrder(text, segments)) {
        for (var i = 0; i < words.length; i++) {
          if (words[i].start >= r.end) break;
          if (words[i].end <= r.start) continue;
          final catId = _draftWordCatId(i);
          if (catId != null) {
            catByIndex[r.phraseIndex] = catId;
            break;
          }
        }
      }
      final summary = await buildSummaryBullets(
        cleanup: cleanup,
        segments: segments,
        catByIndex: catByIndex,
        confByIndex: {for (final k in catByIndex.keys) k: 1.0},
        language: language,
      );
      if (!mounted) return;
      setState(() {
        _draftSummary = summary;
        _draftDirty = true;
        _tab = _Tab.summary; // Ergebnis direkt zeigen
        _regenBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _regenBusy = false);
      _showError(AppLocalizations.of(context)!.tabSummary, e);
    }
  }

  // Tag im Edit-Modus entfernen (×) — nimmt Kategorie + ihre Marks aus dem Draft.
  void _removeDraftTag(String catId) {
    setState(() {
      _draftTags = [for (final c in _draftTags) if (c != catId) c];
      _draftMarks.remove(catId);
      _draftSubcats.remove(catId);
      if (_brushCatId == catId) _brushCatId = null;
      _draftDirty = true;
    });
  }

  // „+ Kategorie": noch nicht verwendete Kategorie als Tag aufnehmen und direkt
  // als Pinsel aktivieren (der Nutzer will jetzt Wörter dafür markieren).
  Future<void> _addDraftTag() async {
    final unused =
        [for (final c in _categories) if (!_draftTags.contains(c.id)) c];
    if (unused.isEmpty) return;
    final picked = await showModalBottomSheet<Category>(
      context: context,
      backgroundColor: context.colors.inset,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _CategoryPicker(
        title: AppLocalizations.of(context)!.addCategoryTitle,
        subtitle: AppLocalizations.of(context)!.addCategorySubtitle,
        categories: unused,
      ),
    );
    if (picked == null || !mounted) return;

    // Schritt 2 (Mockup): hat die Kategorie Unterkategorien, optional eine wählen.
    String? sub;
    if (picked.subcategories.isNotEmpty) {
      sub = await _pickSubcategory(picked);
      if (!mounted) return;
    }
    setState(() {
      _draftTags = [..._draftTags, picked.id];
      _draftSubcats[picked.id] = sub;
      _brushCatId = picked.id;
      _draftDirty = true;
    });
  }

  /// Unterkategorie-Auswahl (Mockup Schritt 2). Rückgabe: Name oder null = ohne
  /// (auch bei Wegtippen des Sheets → optional).
  Future<String?> _pickSubcategory(Category cat) => showModalBottomSheet<String>(
        context: context,
        backgroundColor: context.colors.inset,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _SubcategoryPicker(category: cat),
      );

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text(AppLocalizations.of(context)!.deleteEntryTitle),
        content: Text(AppLocalizations.of(context)!.deleteEntryBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.cancel,
                style: TextStyle(color: context.colors.text2)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppLocalizations.of(context)!.delete,
                style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(repositoryProvider).deleteRecording(widget.recordingId);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: _loading
            ? Center(
                child: CircularProgressIndicator(strokeWidth: 2, color: context.colors.accent))
            : (_error != null || _recording == null)
                ? Center(
                    child: Text(
                        '${AppLocalizations.of(context)!.entryLoadFailed}\n$_error',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.colors.textMut)))
                : _buildContent(_recording!),
      ),
    );
  }

  Widget _buildContent(Recording rec) {
    final locale = Localizations.localeOf(context).languageCode;
    final time = timeHm(rec.createdAt, locale);
    final date =
        '${rec.createdAt.day}. ${monthShort(rec.createdAt, locale)} ${rec.createdAt.year}';
    // Freies Text-Tippen = Edit-Modus ohne Pinsel; bei offener Tastatur klappt
    // das obere Chrome ein, damit das Textfeld die volle Höhe bekommt.
    final typingText = _editMode && _brushCatId == null && _tab == _Tab.clean;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    final collapseChrome = typingText && keyboardOpen;

    return PopScope(
      // System-Back im Edit-Modus: Draft verwerfen (mit Rückfrage) statt
      // stillschweigend „gespeichert lassen" — der Screen bleibt offen.
      canPop: !_editMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveEditMode();
      },
      child: Padding(
      padding: const EdgeInsets.fromLTRB(22, 6, 22, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: ← Journal  …  Löschen
          Row(
            children: [
              GestureDetector(
                onTap: () async {
                  if (_editMode) {
                    // Zurück im Edit-Modus = Draft verwerfen, auf Detail bleiben.
                    await _leaveEditMode();
                    return;
                  }
                  if (mounted) Navigator.of(context).pop();
                },
                child: Row(children: [
                  Icon(Icons.chevron_left_rounded, size: 22, color: context.colors.textMut),
                  Text(AppLocalizations.of(context)!.journalTitle,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: context.colors.textMut)),
                ]),
              ),
              const Spacer(),
              // Löschen (kompaktes Icon — im Design steckt Löschen im Bearbeiten-
              // Modus; in Phase 1 bleibt es direkt erreichbar).
              GestureDetector(
                onTap: _confirmDelete,
                child: Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    border: Border.all(color: context.colors.border),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.delete_outline_rounded, size: 17, color: context.colors.textMut),
                ),
              ),
              const SizedBox(width: 8),
              // Bearbeiten ↔ Fertig (Mockup): Fertig committet den Draft.
              GestureDetector(
                onTap: _editMode ? _commitEdit : _enterEdit,
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: _editMode ? context.colors.text : context.colors.surface,
                    border: Border.all(
                        color: _editMode ? context.colors.text : context.colors.border),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (!_editMode) ...[
                      Icon(Icons.edit_outlined, size: 15, color: context.colors.textMut),
                      const SizedBox(width: 5),
                    ],
                    Text(
                        _editMode
                            ? AppLocalizations.of(context)!.doneLabel
                            : AppLocalizations.of(context)!.editLabel,
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700,
                            // „Fertig" liegt auf c.text-Fill → Label c.bg (onAccent
                            // war auf hellen Themes dunkel auf dunkel).
                            color: _editMode ? context.colors.bg : context.colors.textMut)),
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Datum, Tags und Hinweis klappen beim freien Text-Tippen (Tastatur
          // offen) ein — dann verdeckt die Tastatur nicht mehr den zu
          // bearbeitenden Text (der obere Teil bleibt sonst starr).
          if (!collapseChrome) ...[
            Text('$date · $time', style: TextStyle(fontSize: 14, color: context.colors.textMut)),
            const SizedBox(height: 16),
            if (_editMode)
              _EditTagsRow(
                tagIds: _draftTags,
                catFor: _catFor,
                brushCatId: _brushCatId,
                pulse: _pulseCtrl,
                onTapTag: _toggleBrush,
                onRemoveTag: _removeDraftTag,
                onAddTag: _addDraftTag,
              )
            else
              _CategoryTags(
                statements: _statements,
                catFor: _catFor,
                selectedId: _highlightCatId,
                pulse: _pulseCtrl,
                onTap: _toggleHighlight,
              ),
            if (_editMode) ...[
              const SizedBox(height: 8),
              // Kompakter Hinweis direkt unter den Tags (früher großes Banner).
              _EditHint(brushCat: _catFor(_brushCatId)),
            ],
            const SizedBox(height: 20),
          ],
          _TabBar(selected: _tab, onTab: (t) => setState(() => _tab = t)),
          const SizedBox(height: 18),
          Expanded(
            child: SingleChildScrollView(
              // Beim Wort-Malen (Pinsel aktiv) das Scrollen sperren — sonst
              // kämpfen Wisch-Markierung und Scroll um dieselbe Geste (Mockup:
              // touch-action none).
              physics: _brushing ? const NeverScrollableScrollPhysics() : null,
              child: switch (_tab) {
                // Im Edit-Modus zeigt der Tab die (ggf. neu generierte)
                // Draft-Zusammenfassung + den Regenerieren-Button (gehört
                // thematisch hierher, nicht dauerhaft unter die Tags).
                _Tab.summary => _editMode
                    ? _EditSummaryView(
                        summary: _draftSummary ?? rec.summary,
                        catFor: _catFor,
                        busy: _regenBusy,
                        onRegenerate: _regenerateSummary,
                      )
                    : _SummaryView(summary: rec.summary, catFor: _catFor),
                _Tab.clean => _editMode
                    ? _EditCleanArea(
                        draftText: _draftText,
                        brushCatId: _brushCatId,
                        catFor: _catFor,
                        isMarked: _isWordMarked,
                        wordColorOf: _draftWordColor,
                        onSetWord: _setWordMark,
                        onTextChanged: _onDraftTextChanged,
                        pulse: _pulseCtrl,
                      )
                    : _CleanTab(
                        text: rec.cleanedText ?? rec.rawTranscript,
                        statements: _statements,
                        catFor: _catFor,
                        highlightCatId: _highlightCatId,
                        pulse: _pulseCtrl,
                        markdown: _entryMarkdown(rec),
                        onShareMarkdown: () => ref.read(markdownShareProvider)(
                          _entryMarkdown(rec),
                          fileName: 'disponere-'
                              '${rec.createdAt.toIso8601String().split('T').first}.md',
                          subject: 'Disponere',
                        ),
                      ),
                _Tab.raw => Text(rec.rawTranscript,
                    style: TextStyle(fontSize: 16, height: 1.7,
                        color: context.colors.textDim2, fontStyle: FontStyle.italic)),
              },
            ),
          ),
        ],
      ),
      ),
    );
  }

}

// ── Bereinigt-Tab: Fließtext/Markdown-Umschalter + farbiger Fließtext ─────────

class _CleanTab extends StatefulWidget {
  const _CleanTab({
    required this.text,
    required this.statements,
    required this.catFor,
    required this.highlightCatId,
    required this.pulse,
    required this.markdown,
    required this.onShareMarkdown,
  });
  final String text;
  final List<Statement> statements;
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
        // Fließtext / Markdown — rechtsbündig wie im Design-Mockup.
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
    return GestureDetector(
      onTap: onTap,
      child: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          color: active ? context.colors.text : context.colors.textMut,
          decoration: active ? TextDecoration.underline : TextDecoration.none,
          decorationColor: context.colors.text,
          decorationThickness: 2,
        ),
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

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.markdown));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.markdownCopied)),
    );
  }

  // Fire-and-forget: das System-Teilen-Sheet übernimmt die weitere UX
  // (Abbruch = kein Fehler); der injizierte Sharer schreibt die .md + teilt.
  void _share() {
    widget.onShare();
  }

  Widget _actionChip(IconData icon, String label, VoidCallback onTap) =>
      GestureDetector(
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
/// lässt seine Stellen pulsierend aufleuchten (CustomPainter hinter dem Text,
/// weil `TextStyle.backgroundColor` keine runden Ecken kann). Das Bearbeiten
/// läuft separat über [_EditCleanArea] (Wort-Markierung nach Mockup).
class _HighlightableText extends StatefulWidget {
  const _HighlightableText({
    required this.text,
    required this.statements,
    required this.catFor,
    required this.highlightCatId,
    required this.pulse,
  });
  final String text;
  final List<Statement> statements;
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
    // Cursor-Matching (matchPhrasesInOrder): doppelt vorkommende Segmente
    // treffen ihr JEWEILIGES Vorkommen statt beide das erste.
    final marks = <({int start, int end, Color color, bool highlight})>[];
    for (final r in matchPhrasesInOrder(
        text, [for (final s in widget.statements) s.text])) {
      final s = widget.statements[r.phraseIndex];
      final cat = widget.catFor(s.categoryId);
      final color = cat != null ? Color(cat.colorValue) : context.colors.textFaint;
      marks.add((
        start: r.start,
        end: r.end,
        color: color,
        highlight: s.categoryId == widget.highlightCatId,
      ));
    }
    marks.sort((a, b) => a.start.compareTo(b.start));

    // Basisstil aus dem effektiven DefaultTextStyle ableiten, damit Painter und
    // RichText mit identischer Schrift/Metrik layouten (gleiche Zeilenumbrüche).
    final base = DefaultTextStyle.of(context).style.merge(
        TextStyle(fontSize: 17, height: 1.72, color: context.colors.textSoft));

    final spans = <TextSpan>[];
    final ranges = <({int start, int end, Color color})>[];
    var pos = 0;
    for (final m in marks) {
      if (m.start < pos) continue;
      if (m.start > pos) spans.add(TextSpan(text: text.substring(pos, m.start)));
      spans.add(TextSpan(
        text: text.substring(m.start, m.end),
        style: TextStyle(color: m.color, fontWeight: FontWeight.w600),
      ));
      if (m.highlight) ranges.add((start: m.start, end: m.end, color: m.color));
      pos = m.end;
    }
    if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));

    final root = TextSpan(style: base, children: spans);
    final scaler = MediaQuery.textScalerOf(context);
    final dir = Directionality.of(context);
    final richText = RichText(text: root, textScaler: scaler, textDirection: dir);

    if (ranges.isEmpty) return richText;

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
            textDirection: dir,
          ),
          child: child,
        );
      },
      child: richText,
    );
  }
}

class _HighlightPainter extends CustomPainter {
  _HighlightPainter({
    required this.span,
    required this.ranges,
    required this.opacity,
    required this.scaler,
    required this.textDirection,
    this.padX = 1.5,
    this.padY = 1.5,
    this.radius = 4,
  });
  final TextSpan span;
  final List<({int start, int end, Color color})> ranges;
  final double opacity;
  final TextScaler scaler;
  final TextDirection textDirection;
  // Horizontale/vertikale Aufweitung der Markierung. Negativ = enger als der
  // Text-Kasten (Pinsel-Marken: leicht gekürzt + vertikal geschrumpft, damit
  // benachbarte Wörter und Zeilen sich nicht berühren).
  final double padX;
  final double padY;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final tp = TextPainter(text: span, textDirection: textDirection, textScaler: scaler)
      ..layout(maxWidth: size.width);
    for (final r in ranges) {
      final boxes = tp.getBoxesForSelection(
        TextSelection(baseOffset: r.start, extentOffset: r.end),
        boxHeightStyle: ui.BoxHeightStyle.tight,
      );
      final paint = Paint()..color = r.color.withValues(alpha: opacity);
      for (final b in boxes) {
        final raw = b.toRect();
        final rect = Rect.fromLTRB(
            raw.left - padX, raw.top - padY, raw.right + padX, raw.bottom + padY);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) =>
      old.opacity != opacity || old.ranges != ranges || old.span != span;
}

/// Kompakter Hinweis unter den Tags im Bearbeiten-Modus (früher ein großes
/// Banner, das zu viel Platz nahm): eine kleine, dezente Zeile — mit Pinsel
/// „Wörter antippen/wischen für `<Kategorie>`", ohne Pinsel „Tag antippen zum
/// Markieren · Text antippen zum Bearbeiten".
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
    return GestureDetector(
      onTap: onTap,
      child: AnimatedBuilder(
        animation: pulse,
        builder: (context, inner) {
          final t = Curves.easeInOut.transform(pulse.value);
          final borderA = selected ? 0.5 + 0.45 * t : 0.35;
          final fillA = selected ? 0.14 + 0.12 * t : 0.12;
          return Container(
            padding: const EdgeInsets.fromLTRB(11, 6, 12, 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: fillA),
              border: Border.all(
                  color: color.withValues(alpha: borderA), width: selected ? 1.5 : 1),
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
        child: GestureDetector(
          onTap: () => onTab(t),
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

