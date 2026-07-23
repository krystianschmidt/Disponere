import 'dart:ui' as ui;
import 'package:disponere/core/theme/app_palette.dart';

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/identity/user_identity.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/share/markdown_share.dart';
import 'package:disponere/core/text/entry_markdown.dart';
import 'package:disponere/core/text/task_marks.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/core/text/word_marks.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:flutter/services.dart';
import 'package:disponere/core/theme/app_colors.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/pipeline/summary_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/date_text.dart';
import '../../l10n/app_localizations.dart';

part 'detail_view_widgets.dart';
part 'detail_edit_widgets.dart';

enum _Tab { summary, clean, raw }

/// Ein Aufgaben-Marker im bereinigten Text (Bearbeiten-Modus): Char-Bereich +
/// Kategoriefarbe + Schlüssel (bestehende Aufgaben-`id` ODER Draft-`id`) +
/// ob es die gerade aktive (pulsende) neue Aufgabe ist.
class _EditTaskSpan {
  const _EditTaskSpan({
    required this.start,
    required this.end,
    required this.color,
    required this.key,
    required this.active,
  });
  final int start;
  final int end;
  final Color color;
  final String key;
  final bool active;
}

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

  // ── Aufgaben im Bearbeiten-Modus ────────────────────────────────────────────
  // HINZUFÜGEN läuft im „Aufgaben-Auswahl-Modus" (`_taskMode`): „+ Aufgabe"
  // öffnet ein kurzes Kategorie-Menü; danach zieht man EINEN zusammenhängenden
  // Bereich über den Text (contiguous) → er wird unterstrichen + in der Kategorie
  // eingefärbt (Puls); die Sprechblase zeigt NUR ✓ (der Text steht ja markiert
  // da). ✓ setzt die Aufgabe. Die Markierung ist zugleich eine Kategorie-
  // Textstelle (Entscheidung: Aufgabe erzeugt AUCH ein Statement).
  // ENTFERNEN läuft im NORMALEN Textfeld: bestehende Aufgaben sind unterstrichen;
  // langes Drücken öffnet das System-Auswahlmenü mit „Aufgabe entfernen" (kurzes
  // Tippen bearbeitet weiterhin den Text). Alles im Draft; „Fertig" schreibt in DB.
  bool _taskMode = false; // Auswahl-Modus für EINE neue Aufgabe
  String? _taskDraftCat; // Kategorie der neuen Aufgabe
  // Neue (Draft-)Aufgaben: temporäre ID → (zusammenhängende) Wort-Marks / Kategorie.
  final Map<String, Set<int>> _newTaskMarks = {};
  final Map<String, String> _newTaskCat = {};
  String? _activeTaskId; // gerade ausgewählte, noch nicht mit ✓ gesetzte Aufgabe
  final Set<String> _removedTaskIds = {}; // bestehende Aufgaben → beim Commit löschen
  // Kategorie-Marks/Tag, die es VOR der aktiven Auswahl schon gab — damit ein
  // Abbruch nur DIE Marks entfernt, die die Auswahl selbst hinzugefügt hat (eine
  // bereits kategorisierte Stelle darf durch Abbrechen nicht entkategorisiert werden).
  Set<int> _activePreMarks = {};
  bool _activePreTag = false;
  // Titel-Draft (Bearbeiten-Modus): null = unverändert (Werte vom Recording).
  // '' = Titel gelöscht (Zeile verschwindet). Erst „Fertig" speichert.
  String? _draftTitle;
  bool? _draftTitleConfirmed;
  bool _titleRegenBusy = false;
  // Der Titel wird gerade inline getippt. Wichtig fürs „Chrome einklappen":
  // beim freien Body-Tippen klappt der obere Teil ein (Tastatur-Platz) — aber
  // NICHT, während man den Titel tippt, sonst würde die Titel-Zeile (samt
  // Textfeld) beim Öffnen der Tastatur aus dem Baum entfernt und die Tastatur
  // schlösse sofort wieder (man könnte den Titel gar nicht editieren).
  bool _titleEditing = false;
  // Läuft gerade eine Generierung (Titel ODER Zusammenfassung)? Dann ist
  // „Fertig" gesperrt (committen darf erst nach Abschluss).
  bool get _generating => _regenBusy || _titleRegenBusy;
  // Cancel-Token für laufende Generierungen: beim Verwerfen hochgezählt, damit
  // ein noch offener LLM-Aufruf sein Ergebnis nicht mehr in den Draft schreibt
  // (der native Aufruf lässt sich nicht hart abbrechen — wir verwerfen ihn).
  int _genToken = 0;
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
      _resetTaskDraft();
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
      // Laufende Generierungen entwerten — ihr Ergebnis darf den verworfenen
      // Draft nicht wiederbeleben.
      _genToken++;
      _editMode = false;
      _brushCatId = null;
      _draftMarks = {};
      _draftTags = [];
      _draftSubcats = {};
      _draftDirty = false;
      _draftSummary = null;
      _regenBusy = false;
      _draftTitle = null;
      _draftTitleConfirmed = null;
      _titleRegenBusy = false;
      _titleEditing = false;
      _resetTaskDraft();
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
    final titleChanged = _draftTitle != null || _draftTitleConfirmed != null;
    if (textChanged || _draftSummary != null || titleChanged) {
      updated = rec.copyWith(
        cleanedText: newText,
        summary: _draftSummary ?? rec.summary,
        // Body-Edit fasst titleConfirmed bewusst NICHT an — nur Titel-Edit
        // (confirmed=true) bzw. Titel-Regeneration (confirmed=false) im Draft.
        title: _draftTitle ?? rec.title,
        titleConfirmed: _draftTitleConfirmed ?? rec.titleConfirmed,
        updatedAt: now,
      );
      final res = await repo.saveRecording(updated);
      if (res.isErr) {
        if (mounted) _showError(AppLocalizations.of(context)!.save, res.error);
        return;
      }
    }

    // ── Aufgaben ──: entfernte bestehende löschen, neue Draft-Aufgaben anlegen.
    // (Die Kategorie-Textstellen der Aufgaben stecken bereits in den Statements
    // oben — Q1: Aufgabe = auch Kategorie-Stelle.) Fail-soft: ein Aufgaben-Fehler
    // darf den bereits gespeicherten Eintrag nicht mehr kippen.
    for (final id in _removedTaskIds) {
      final r = await repo.deleteTask(id);
      if (r.isErr && mounted) _showError(AppLocalizations.of(context)!.save, r.error);
    }
    final commitWords = wordSpans(newText);
    for (final id in _newTaskMarks.keys) {
      final valid = _newTaskMarks[id]!
          .where((i) => i >= 0 && i < commitWords.length)
          .toList()
        ..sort();
      if (valid.isEmpty) continue;
      // Aufgabe = EIN zusammenhängender Bereich → der ganze Bereich vom ersten
      // bis zum letzten markierten Wort (robust, falls eine Textänderung die
      // Marks zwischendurch aufgetrennt hat — nichts geht verloren). Text = Anker
      // (später im Aufgaben-Tab umbenennbar; sourceText hält die Unterstreichung).
      final span = newText.substring(
          commitWords[valid.first].start, commitWords[valid.last].end);
      final catId = _newTaskCat[id];
      final r = await repo.saveTask(Task(
        id: const Uuid().v4(),
        userId: rec.userId,
        text: span,
        done: false,
        recordingId: rec.id,
        categoryId: catId,
        subcategory: catId != null ? _draftSubcats[catId] : null,
        sourceText: span,
        createdAt: now,
        updatedAt: now,
      ));
      if (r.isErr && mounted) _showError(AppLocalizations.of(context)!.save, r.error);
    }

    if (!mounted) return;
    setState(() {
      _recording = updated;
      _statements = newStatements;
      _resetTaskDraft();
      _editMode = false;
      _brushCatId = null;
      _draftMarks = {};
      _draftTags = [];
      _draftSubcats = {};
      _draftDirty = false;
      _draftSummary = null;
      _regenBusy = false;
      _draftTitle = null;
      _draftTitleConfirmed = null;
      _titleRegenBusy = false;
      _titleEditing = false;
    });
  }

  /// Titel im ANZEIGE-Modus bestätigt/geändert (Tap → Inline-TextField →
  /// Commit): sofort speichern. Auch unverändertes Bestätigen setzt
  /// titleConfirmed (Design: „taps/edits/confirms"); leer ⇒ '' ⇒ die Zeile
  /// verschwindet (bewusst kein Fallback-Text).
  Future<void> _commitTitle(String value) async {
    final rec = _recording;
    if (rec == null) return;
    if (value == (rec.title ?? '') && rec.titleConfirmed) return;
    final updated = rec.copyWith(
      title: value,
      titleConfirmed: true,
      updatedAt: DateTime.now(),
    );
    final res = await ref.read(repositoryProvider).saveRecording(updated);
    if (!mounted) return;
    if (res.isErr) {
      _showError(AppLocalizations.of(context)!.save, res.error);
      return;
    }
    setState(() => _recording = updated);
  }

  /// Titel im BEARBEITEN-Modus geändert: nur in den Draft — „Fertig" speichert.
  void _setDraftTitle(String value) {
    setState(() {
      _draftTitle = value;
      _draftTitleConfirmed = true;
      _draftDirty = true;
    });
  }

  /// „Titel neu generieren" (Bearbeiten-Modus): gleicher LLM-Schritt wie die
  /// Pipeline ([CleanupService.title]) auf dem AKTUELLEN Draft-Stand (Summary-
  /// Bullets bevorzugt, sonst Anfang des Draft-Texts), in der Sprache der
  /// Aufnahme. Ergebnis landet als UNBESTÄTIGTER Vorschlag im Draft (Design:
  /// Regeneration setzt titleConfirmed zurück); erst „Fertig" speichert.
  Future<void> _regenerateTitle() async {
    if (_titleRegenBusy) return;
    final token = _genToken;
    setState(() => _titleRegenBusy = true);
    try {
      final cleanup = ref.read(cleanupProvider);
      final language = _recording?.language ?? 'de';
      final bullets = _draftSummary ?? _recording?.summary ?? const [];
      final text = _draftText.trim();
      final sentences = splitSentences(text, language: language);
      final input = bullets.isNotEmpty
          ? [for (final b in bullets.take(3)) b.text].join('. ')
          : (sentences.isEmpty ? text : sentences.take(4).join(' '));
      final res = await cleanup.title(input, language: language);
      // Draft verworfen, während der Aufruf lief → Ergebnis fallen lassen.
      if (!mounted || token != _genToken) return;
      setState(() {
        _titleRegenBusy = false;
        if (res.isOk) {
          _draftTitle = res.value;
          _draftTitleConfirmed = false;
          _draftDirty = true;
        }
      });
      // Titel-Fehlschlag ist bewusst KEIN Error-State (Design): der alte Titel
      // bleibt, nur ein leiser, neutraler Hinweis (kein rotes „fehlgeschlagen").
      if (res.isErr) _showTitleRegenHint();
    } catch (e) {
      if (!mounted || token != _genToken) return;
      setState(() => _titleRegenBusy = false);
      _showTitleRegenHint();
    }
  }

  void _showTitleRegenHint() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.titleRegenFailed)),
    );
  }

  // „Fertig" während einer laufenden Generierung angetippt: nicht committen,
  // nur kurz erklären, warum (der Button ist sichtbar gedimmt). Guard gegen
  // schnelles Mehrfach-Tippen: solange die Meldung sichtbar ist, wird keine
  // weitere eingereiht (sonst stapelten sich viele SnackBars und liefen lange
  // nach — Geräte-Befund).
  bool _waitHintActive = false;
  void _showWaitForGeneration() {
    if (_waitHintActive) return;
    _waitHintActive = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.waitForGeneration),
            duration: const Duration(seconds: 2),
          ),
        )
        .closed
        .then((_) {
      if (mounted) _waitHintActive = false;
    });
  }

  void _showError(String action, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(
              AppLocalizations.of(context)!.actionFailed(action, '$error'))),
    );
  }

  // Pinsel wählen/abwählen (Tag im Edit-Modus antippen). Der Pinsel wirkt NUR
  // im Bereinigt-Tab (dort werden Wörter markiert) → beim Wählen dorthin
  // springen, sonst wäre die Kategorie aktiv, ohne dass man etwas malen kann.
  void _toggleBrush(String catId) {
    setState(() {
      if (_taskMode) {
        _discardActiveTask();
        _taskMode = false; // Kategorie-Pinsel und Aufgaben-Modus schließen sich aus
      }
      _brushCatId = _brushCatId == catId ? null : catId;
      if (_brushCatId != null) _tab = _Tab.clean;
    });
  }

  // Tab-Wechsel. Die Kategorie-Auswahl (Hervorhebung im Anzeige-Modus bzw.
  // Pinsel im Bearbeiten-Modus) wirkt nur im Bereinigt-Tab — verlässt man ihn,
  // wird sie aufgehoben; sonst bliebe ein „aktiver" Tag zurück, dessen Wirkung
  // man nicht sieht.
  void _onTab(_Tab t) {
    setState(() {
      _tab = t;
      if (t != _Tab.clean) {
        _highlightCatId = null;
        _brushCatId = null;
        if (_taskMode) {
          _discardActiveTask();
          _taskMode = false;
        }
      }
    });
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
      // Auch gesetzte NEUE Aufgaben tragen Wort-Indizes → mit-remappen, sonst
      // zeigt die Aufgabe nach einer Textänderung auf falsche Wörter (ihr
      // Unterstreichungs-/sourceText wäre beim Speichern verschoben).
      final remappedTasks = remapWordMarks(_draftText, v, _newTaskMarks);
      _newTaskMarks
        ..clear()
        ..addAll(remappedTasks);
      _newTaskCat.removeWhere((id, _) => !_newTaskMarks.containsKey(id));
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
    final token = _genToken;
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
      // Draft verworfen, während der Aufruf lief → Ergebnis fallen lassen.
      if (!mounted || token != _genToken) return;
      setState(() {
        _draftSummary = summary;
        _draftDirty = true;
        _tab = _Tab.summary; // Ergebnis direkt zeigen
        _regenBusy = false;
      });
    } catch (e) {
      if (!mounted || token != _genToken) return;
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
      // Pendente NEUE Aufgaben dieser Kategorie mit-entfernen — sie entstanden
      // zusammen mit dem Tag; sonst bliebe eine Aufgabe ohne ihre Kategorie-Stelle
      // (Q1) übrig. Bestehende (gespeicherte) Aufgaben sind davon unberührt (sie
      // liegen nicht im Draft; Entfernen läuft dort über Langdruck im Textfeld).
      final drop = [
        for (final id in _newTaskMarks.keys)
          if (_newTaskCat[id] == catId) id
      ];
      for (final id in drop) {
        _newTaskMarks.remove(id);
        _newTaskCat.remove(id);
      }
      if (_activeTaskId != null && !_newTaskMarks.containsKey(_activeTaskId)) {
        _activeTaskId = null;
      }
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
      if (_taskMode) {
        _discardActiveTask();
        _taskMode = false; // „+ Kategorie" verlässt den Aufgaben-Modus
      }
      _draftTags = [..._draftTags, picked.id];
      _draftSubcats[picked.id] = sub;
      // Die neue Kategorie wird sofort zum Pinsel — der wirkt nur im
      // Bereinigt-Tab, also (wie beim Tag-Antippen, s. _toggleBrush) dorthin
      // springen. Sonst wäre sie in einem Tab ausgewählt, in dem man nichts
      // markieren kann.
      _brushCatId = picked.id;
      _tab = _Tab.clean;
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

  // ── Aufgaben im Bearbeiten-Modus ────────────────────────────────────────────

  void _resetTaskDraft() {
    _taskMode = false;
    _taskDraftCat = null;
    _newTaskMarks.clear();
    _newTaskCat.clear();
    _activeTaskId = null;
    _removedTaskIds.clear();
    _activePreMarks = {};
    _activePreTag = false;
  }

  // „+ Aufgabe" (Toggle): an → kurzes Kategorie-Menü + Auswahl-Modus; aus →
  // abbrechen (aktive Auswahl verwerfen), zurück zum normalen Textfeld.
  Future<void> _onAddTaskChip() async {
    if (_taskMode) {
      setState(() {
        _discardActiveTask();
        _taskMode = false;
      });
      return;
    }
    final cat = await _pickTaskCategory();
    if (cat == null || !mounted) return;
    setState(() {
      _taskMode = true;
      _brushCatId = null;
      _highlightCatId = null;
      _taskDraftCat = cat.id;
      _tab = _Tab.clean;
    });
  }

  // Kategorie der neuen Aufgabe wechseln (Chip in der Auswahl-Hinweiszeile) —
  // recolort eine bereits laufende Auswahl auf die neue Kategorie.
  Future<void> _changeTaskCat() async {
    final cat = await _pickTaskCategory();
    if (cat == null || !mounted) return;
    setState(() {
      final old = _taskDraftCat;
      _taskDraftCat = cat.id;
      final id = _activeTaskId;
      if (id != null && old != null && old != cat.id) {
        // Neue Kategorie: erst den Vorbestand merken (fürs Abbrechen), dann die
        // Auswahl-Wörter umhängen (Marks + Statement).
        _activePreMarks = {...?_draftMarks[cat.id]};
        _activePreTag = _draftTags.contains(cat.id);
        _newTaskCat[id] = cat.id;
        for (final w in _newTaskMarks[id] ?? const <int>{}) {
          _draftMarks[old]?.remove(w);
          _draftMarks.putIfAbsent(cat.id, () => <int>{}).add(w);
        }
        if (!_draftTags.contains(cat.id)) _draftTags.add(cat.id);
        _draftSubcats.putIfAbsent(cat.id, () => null);
      }
    });
  }

  Future<Category?> _pickTaskCategory() => showModalBottomSheet<Category>(
        context: context,
        backgroundColor: context.colors.inset,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _CategoryPicker(
          title: AppLocalizations.of(context)!.addTaskCatTitle,
          subtitle: AppLocalizations.of(context)!.addTaskCatSubtitle,
          categories: _categories,
        ),
      );

  // Zusammenhängenden Auswahl-Bereich [von..bis] der neuen Aufgabe setzen (Wisch).
  // Eine Aufgabe ist IMMER zusammenhängend → wir füllen den ganzen Bereich. Die
  // Marks sind zugleich Kategorie-Marks (Q1; eine Farbe pro Wort).
  void _selectTaskRange(int fromWord, int toWord) {
    final cat = _taskDraftCat;
    if (cat == null) return;
    final lo = fromWord < toWord ? fromWord : toWord;
    final hi = fromWord < toWord ? toWord : fromWord;
    setState(() {
      var id = _activeTaskId;
      if (id == null) {
        id = const Uuid().v4();
        _activeTaskId = id;
        _newTaskCat[id] = cat;
        // Was gab es in dieser Kategorie schon? (fürs saubere Abbrechen)
        _activePreMarks = {...?_draftMarks[cat]};
        _activePreTag = _draftTags.contains(cat);
      }
      // Alte Marks dieser Auswahl aus allen Kategorien lösen, dann neu setzen.
      final prev = _newTaskMarks[id] ?? const <int>{};
      for (final w in prev) {
        _draftMarks[_newTaskCat[id]]?.remove(w);
      }
      final range = {for (var i = lo; i <= hi; i++) i};
      _newTaskMarks[id] = range;
      for (final w in range) {
        for (final e in _draftMarks.entries) {
          if (e.key != cat) e.value.remove(w);
        }
        _draftMarks.putIfAbsent(cat, () => <int>{}).add(w);
      }
      if (!_draftTags.contains(cat)) _draftTags.add(cat);
      _draftSubcats.putIfAbsent(cat, () => null);
      _draftDirty = true;
    });
  }

  // Aktive Auswahl verwerfen (Abbruch) — auch die mit-gesetzten Kategorie-Marks
  // dieser Auswahl wieder lösen (sie entstand ja nur durch das Aufgaben-Markieren).
  void _discardActiveTask() {
    final id = _activeTaskId;
    if (id == null) return;
    final cat = _newTaskCat[id];
    final range = _newTaskMarks[id] ?? const <int>{};
    if (cat != null) {
      // NUR die von dieser Auswahl neu hinzugefügten Marks entfernen (Vorbestand
      // bleibt) — sonst würde Abbrechen eine schon vorher kategorisierte Stelle
      // entkategorisieren.
      _draftMarks[cat]?.removeAll(range.difference(_activePreMarks));
      if (_draftMarks[cat]?.isEmpty ?? false) _draftMarks.remove(cat);
      // Tag nur entfernen, wenn er erst durch diese Auswahl entstand und nun leer ist.
      if (!_activePreTag && (_draftMarks[cat]?.isEmpty ?? true)) {
        _draftTags.remove(cat);
        _draftSubcats.remove(cat);
      }
    }
    _newTaskMarks.remove(id);
    _newTaskCat.remove(id);
    _activeTaskId = null;
    _activePreMarks = {};
    _activePreTag = false;
  }

  // ✓ : aktive Auswahl als gesetzte Draft-Aufgabe übernehmen und Modus verlassen.
  void _confirmActiveTask() {
    final id = _activeTaskId;
    setState(() {
      if (id != null && (_newTaskMarks[id]?.isEmpty ?? true)) {
        _newTaskMarks.remove(id);
        _newTaskCat.remove(id);
      }
      _activeTaskId = null;
      _taskMode = false;
    });
  }

  // Aufgabe entfernen (System-Auswahlmenü im Textfeld). Schlüssel = bestehende
  // `id` ODER Draft-`id`. Kategorie-Textstelle bleibt bewusst stehen.
  void _removeTaskByKey(String key) {
    setState(() {
      if (_newTaskMarks.containsKey(key)) {
        _newTaskCat.remove(key);
        _newTaskMarks.remove(key);
      } else {
        _removedTaskIds.add(key);
      }
      _draftDirty = true;
    });
  }

  // Alle Aufgaben-Marken (Char-Bereiche) für Anzeige/Entfernen: bestehende
  // (nicht entfernte) + gesetzte/aktive Draft-Aufgaben.
  List<_EditTaskSpan> _editTaskSpans(List<Task> existing) {
    final text = _draftText;
    final out = <_EditTaskSpan>[];
    final live = [for (final t in existing) if (!_removedTaskIds.contains(t.id)) t];
    for (final r in taskAnchorRanges(text, [for (final t in live) t.sourceText ?? t.text])) {
      final t = live[r.index];
      final cat = _catFor(t.categoryId);
      out.add(_EditTaskSpan(
        start: r.start, end: r.end,
        color: cat != null ? Color(cat.colorValue) : context.colors.textDim,
        key: t.id, active: false));
    }
    final ws = wordSpans(text);
    for (final id in _newTaskMarks.keys) {
      final marks = _newTaskMarks[id]!;
      if (marks.isEmpty) continue;
      final cat = _catFor(_newTaskCat[id]);
      final color = cat != null ? Color(cat.colorValue) : context.colors.textDim;
      for (final run in runsFromWordMarks(text, marks)) {
        final startC = ws[run.firstWord].start;
        out.add(_EditTaskSpan(
          start: startC, end: startC + run.text.length,
          color: color, key: id, active: id == _activeTaskId));
      }
    }
    return out;
  }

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
    // Aufgaben dieser Notiz — live beobachtet, damit Löschen/Erledigen im
    // Aufgaben-Tab die Unterstreichung im Fließtext sofort widerspiegelt.
    final recTasks = [
      for (final t in ref.watch(tasksProvider).valueOrNull ?? const <Task>[])
        if (t.recordingId == rec.id) t
    ];
    final locale = Localizations.localeOf(context).languageCode;
    final time = timeHm(rec.createdAt, locale);
    final date =
        '${rec.createdAt.day}. ${monthShort(rec.createdAt, locale)} ${rec.createdAt.year}';
    // Freies Text-Tippen = Edit-Modus ohne Pinsel; bei offener Tastatur klappt
    // das obere Chrome ein, damit das Textfeld die volle Höhe bekommt.
    final typingText =
        _editMode && _brushCatId == null && !_taskMode && _tab == _Tab.clean;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    // Beim Titel-Tippen NICHT einklappen (sonst verschwindet das Titel-Textfeld
    // beim Öffnen der Tastatur und der Fokus geht sofort verloren).
    final collapseChrome = typingText && keyboardOpen && !_titleEditing;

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
              PressableScale(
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
              PressableScale(
                scale: 0.9,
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
              // Bearbeiten ↔ Fertig (Mockup): Fertig committet den Draft. Während
              // Titel/Zusammenfassung generiert werden ist „Fertig" gesperrt
              // (gedimmt) — der Tap erklärt dann nur kurz, warum.
              PressableScale(
                scale: 0.94,
                onTap: () {
                  if (_editMode && _generating) {
                    _showWaitForGeneration();
                    return;
                  }
                  HapticFeedback.selectionClick();
                  _editMode ? _commitEdit() : _enterEdit();
                },
                child: Opacity(
                  opacity: (_editMode && _generating) ? 0.45 : 1,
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
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Datum, Tags und Hinweis klappen beim freien Text-Tippen (Tastatur
          // offen) ein — dann verdeckt die Tastatur nicht mehr den zu
          // bearbeitenden Text (der obere Teil bleibt sonst starr).
          if (!collapseChrome) ...[
            // Titel (Design „Notiz-Titel Optionen", finale Lösung 2b): leise
            // Zeile über dem Datum — kursiv/gedimmt = unbestätigter Vorschlag,
            // normal = vom Nutzer bestätigt; KEIN Badge. Leer ⇒ Zeile komplett
            // verborgen; nur der Bearbeiten-Modus zeigt sie dann trotzdem
            // (Platzhalter + ↻), damit man einen Titel setzen/generieren kann.
            if (_editMode || (rec.title ?? '').isNotEmpty) ...[
              const SizedBox(height: 4), // 14 + 4 = 18 (Design: margin-top 18)
              _EntryTitle(
                title: _editMode
                    ? (_draftTitle ?? rec.title ?? '')
                    : (rec.title ?? ''),
                confirmed: _editMode
                    ? (_draftTitleConfirmed ?? rec.titleConfirmed)
                    : rec.titleConfirmed,
                hint: AppLocalizations.of(context)!.entryTitleLabel,
                onCommit: _editMode ? _setDraftTitle : _commitTitle,
                onEditingChanged: (editing) {
                  if (_titleEditing != editing) {
                    setState(() => _titleEditing = editing);
                  }
                },
                trailing: _editMode
                    ? _TitleRegenIcon(
                        busy: _titleRegenBusy, onTap: _regenerateTitle)
                    : null,
              ),
              const SizedBox(height: 7),
            ],
            Text('$date · $time', style: TextStyle(fontSize: 14, color: context.colors.textMut)),
            const SizedBox(height: 16),
            if (_editMode)
              _EditTagsRow(
                tagIds: _draftTags,
                catFor: _catFor,
                brushCatId: _brushCatId,
                pulse: _pulseCtrl,
                taskMode: _taskMode,
                onTapTag: _toggleBrush,
                onRemoveTag: _removeDraftTag,
                onAddTag: _addDraftTag,
                onAddTask: _onAddTaskChip,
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
              _taskMode
                  ? _TaskEditHint(
                      cat: _catFor(_taskDraftCat), onChangeCat: _changeTaskCat)
                  : _EditHint(brushCat: _catFor(_brushCatId)),
            ],
            const SizedBox(height: 20),
          ],
          _TabBar(selected: _tab, onTab: _onTab),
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
                    ? (_taskMode
                        ? _EditTaskArea(
                            draftText: _draftText,
                            taskSpans: _editTaskSpans(recTasks),
                            wordColorOf: _draftWordColor,
                            activeTaskId: _activeTaskId,
                            pulse: _pulseCtrl,
                            onSelectRange: _selectTaskRange,
                            onConfirm: _confirmActiveTask,
                          )
                        : _EditCleanArea(
                            draftText: _draftText,
                            brushCatId: _brushCatId,
                            catFor: _catFor,
                            isMarked: _isWordMarked,
                            wordColorOf: _draftWordColor,
                            onSetWord: _setWordMark,
                            onTextChanged: _onDraftTextChanged,
                            pulse: _pulseCtrl,
                            taskSpans: _editTaskSpans(recTasks),
                            onRemoveTask: _removeTaskByKey,
                          ))
                    : _CleanTab(
                        text: rec.cleanedText ?? rec.rawTranscript,
                        statements: _statements,
                        tasks: recTasks,
                        catFor: _catFor,
                        highlightCatId: _highlightCatId,
                        pulse: _pulseCtrl,
                        markdown: _entryMarkdown(rec),
                        onShareMarkdown: () => ref.read(markdownShareProvider)(
                          _entryMarkdown(rec),
                          // Dateiname mit Titel-Slug (falls Titel vorhanden).
                          fileName: entryExportFileName(rec),
                          subject: 'Disponere',
                        ),
                      ),
                // Roh-Text im Ansichtsmodus auswählbar/kopierbar (langes Drücken
                // → Auswahl + Kopieren-Menü).
                _Tab.raw => SelectableText(rec.rawTranscript,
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

