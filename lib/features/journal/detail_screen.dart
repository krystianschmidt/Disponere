import 'dart:ui' as ui;

import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/text/rich_marks.dart';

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

import '../../core/l10n/date_text.dart';
import '../../l10n/app_localizations.dart';
import 'edit_draft.dart';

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
  bool _deleteBusy = false;
  Object? _error;
  // Angetippte Kategorie: ihr Tag + ihre Textstellen werden pulsierend
  // hervorgehoben (Anzeige-Modus).
  String? _highlightCatId;
  bool _editMode = false;
  // Bearbeiten-Draft: der gesamte (Flutter-/Repo-freie) Zustand des Bearbeiten-
  // Modus — Wort-Marks pro Kategorie, Tags, Aufgaben-Auswahl, Titel-/Summary-
  // Draft — liegt in [EditDraft] (host-testbar). Der Screen mutiert ihn in
  // setState und übergibt beim „Fertig" die gebauten Statements/Aufgaben ans
  // Repo. `_enterEdit` initialisiert ihn, „Zurück"/„Fertig" setzen ihn leer.
  EditDraft _draft = EditDraft();
  // Lese-Sichten auf den Draft — build + Sub-Widgets lesen weiter über diese
  // Namen; Mutationen laufen über die _draft-Methoden (siehe unten).
  String get _draftText => _draft.text;
  String? get _brushCatId => _draft.brushCatId;
  List<String> get _draftTags => _draft.tags;
  List<SummaryBullet>? get _draftSummary => _draft.summary;
  String? get _draftTitle => _draft.title;
  bool? get _draftTitleConfirmed => _draft.titleConfirmed;
  bool get _draftDirty => _draft.dirty;
  bool get _taskMode => _draft.taskMode;
  String? get _taskDraftCat => _draft.taskDraftCat;
  String? get _activeTaskId => _draft.activeTaskId;
  // UI-Busy-Flags der Generierungen (bleiben im Widget, steuern nur die Anzeige).
  bool _regenBusy = false;
  bool _titleRegenBusy = false;
  // Der Titel wird gerade inline getippt. Wichtig fürs „Chrome einklappen":
  // beim freien Body-Tippen klappt der obere Teil ein (Tastatur-Platz) — aber
  // NICHT, während man den Titel tippt, sonst würde die Titel-Zeile (samt
  // Textfeld) beim Öffnen der Tastatur aus dem Baum entfernt und die Tastatur
  // schlösse sofort wieder (man könnte den Titel gar nicht editieren).
  bool _titleEditing = false;
  // Im Fließtext ist gerade Text ausgewählt (Kopieren/Ausschneiden). Dann darf
  // das Chrome NICHT einklappen — sonst rutscht der Text mitten in der Geste
  // nach oben und man markiert eine andere Zeile.
  bool _textSelectionActive = false;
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
    final catR = await repo.getCategories(
      userId: ref.read(currentUserIdProvider),
    );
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

  /// Gespeicherte Aufgaben DIESER Notiz — der Draft braucht sie auch in
  /// Callbacks (Überschneidungen, Tag-Sperre), wo kein `ref.watch` läuft; der
  /// Build liest dieselbe Liste beobachtend.
  List<Task> _tasksOfEntry() => [
    for (final t in ref.read(tasksProvider).valueOrNull ?? const <Task>[])
      if (t.recordingId == widget.recordingId) t,
  ];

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
    setState(() {
      _draft = EditDraft()
        ..init(
          text: rec.cleanedText ?? rec.rawTranscript,
          statements: _statements,
        );
      _editMode = true;
      _highlightCatId = null;
      _tab = _Tab.clean;
    });
  }

  void _exitEditDiscard() {
    setState(() {
      // Laufende Generierungen entwerten — ihr Ergebnis darf den verworfenen
      // Draft nicht wiederbeleben.
      _genToken++;
      _editMode = false;
      _draft = EditDraft();
      _regenBusy = false;
      _titleRegenBusy = false;
      _titleEditing = false;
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
            child: Text(
              AppLocalizations.of(context)!.keepEditing,
              style: TextStyle(color: context.colors.text2),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              AppLocalizations.of(context)!.discard,
              style: TextStyle(color: AppColors.coral),
            ),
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

    // Statements + Aufgaben aus dem Draft bauen (reine Logik in [EditDraft]).
    final newStatements = _draft.buildStatements(
      recordingId: rec.id,
      userId: rec.userId,
      now: now,
    );
    final newTasks = _draft.buildTasks(
      recordingId: rec.id,
      userId: rec.userId,
      now: now,
    );

    // Recording nur aktualisieren, wenn Text/Titel/Zusammenfassung sich änderten.
    final changed = _draft.recordingChanged(rec);
    final updated = changed
        ? rec.copyWith(
            cleanedText: newText,
            summary: _draft.summary ?? rec.summary,
            // Body-Edit fasst titleConfirmed bewusst NICHT an — nur Titel-Edit
            // (confirmed=true) bzw. Titel-Regeneration (confirmed=false) im Draft.
            title: _draft.title ?? rec.title,
            titleConfirmed: _draft.titleConfirmed ?? rec.titleConfirmed,
            updatedAt: now,
          )
        : rec;

    // ATOMAR: Statements ersetzen + Recording + Aufgaben in EINER Transaktion —
    // ein Fehler mittendrin hinterlässt keinen halben Zustand.
    final res = await repo.applyEntryEdit(
      recordingId: rec.id,
      statements: newStatements,
      recording: changed ? updated : null,
      newTasks: newTasks,
      removedTaskIds: _draft.removedTaskIds.toList(),
    );
    if (res.isErr) {
      if (mounted) _showError(AppLocalizations.of(context)!.save, res.error);
      return;
    }

    if (!mounted) return;
    setState(() {
      _recording = updated;
      _statements = newStatements;
      _editMode = false;
      _draft = EditDraft();
      _regenBusy = false;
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
    setState(() => _draft.setTitle(value));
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
        if (res.isOk) _draft.setTitleSuggestion(res.value);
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
          AppLocalizations.of(context)!.actionFailed(action, '$error'),
        ),
      ),
    );
  }

  // Pinsel wählen/abwählen (Tag im Edit-Modus antippen). Der Pinsel wirkt NUR
  // im Bereinigt-Tab (dort werden Wörter markiert) → beim Wählen dorthin
  // springen, sonst wäre die Kategorie aktiv, ohne dass man etwas malen kann.
  void _toggleBrush(String catId) {
    setState(() {
      if (_draft.toggleBrush(catId)) _tab = _Tab.clean;
      // Pinsel gewechselt/abgewählt → eine leer gewordene Kategorie (komplett
      // übermalt) verliert jetzt ihren Tag.
      _draft.pruneEmptyTags();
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
        _draft.brushCatId = null;
        // Beide Aufgaben-Modi (Hinzufügen UND Löschen) beenden — sonst käme man
        // aus einem anderen Tab in einen Modus zurück, den man nicht mehr sieht.
        _draft.exitTaskMode();
      }
    });
  }

  void _setWordMark(int wordIndex, {required bool add}) {
    setState(() => _draft.setWordMark(wordIndex, add: add));
  }

  // Wisch-Auswahl zurückgezogen: das verlassene Wort bekommt seine ursprüngliche
  // Kategorie zurück (nicht bloß „unmarkiert" — sonst verlöre ein versehentlich
  // überstrichenes Wort seine alte Farbe).
  void _restoreWordCat(int wordIndex, String? catId) {
    setState(() => _draft.restoreWordCat(wordIndex, catId));
  }

  // Strich zu Ende: jetzt (nicht pro Wort) leere Tags aufräumen.
  void _onStrokeEnd() {
    setState(() => _draft.pruneEmptyTags());
  }

  // Der Pinsel hat eine Aufgaben-Stelle berührt — die ist gesperrt (die Aufgabe
  // behält die Kategorie ihres Textes). Einmal pro Strich erklären.
  bool _lockHintActive = false;
  void _showTaskLockedHint() {
    if (_lockHintActive) return;
    _lockHintActive = true;
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.taskLockedHint),
            duration: const Duration(seconds: 2),
          ),
        )
        .closed
        .then((_) {
          if (mounted) _lockHintActive = false;
        });
  }

  bool _isWordMarked(int wordIndex) => _draft.isWordMarked(wordIndex);

  String? _draftWordCatId(int wordIndex) => _draft.wordCatId(wordIndex);

  /// Farbe eines Wortes im Draft — fürs Editierfeld UND die Pinsel-Ansicht.
  Color? _draftWordColor(int wordIndex) {
    final cat = _catFor(_draft.wordCatId(wordIndex));
    return cat != null ? Color(cat.colorValue) : null;
  }

  void _onDraftTextChanged(String v) {
    setState(() => _draft.onTextChanged(v));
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
        _draft.setSummary(summary);
        _tab = _Tab.summary; // Ergebnis direkt zeigen
        _regenBusy = false;
      });
    } catch (e) {
      if (!mounted || token != _genToken) return;
      setState(() => _regenBusy = false);
      _showError(AppLocalizations.of(context)!.tabSummary, e);
    }
  }

  // Tag im Edit-Modus entfernen (×) — nimmt Kategorie + ihre Marks (+ pendente
  // neue Aufgaben derselben Kategorie) aus dem Draft. Hängt eine GESPEICHERTE
  // Aufgabe an der Kategorie, ist das gesperrt (sonst bliebe sie ohne Tag
  // unterstrichen zurück) — dann erst die Aufgabe entfernen.
  void _removeDraftTag(String catId) {
    if (!_draft.removeDraftTag(catId, existing: _tasksOfEntry())) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.tagLockedByTaskHint),
          duration: const Duration(seconds: 3),
        ),
      );
      return;
    }
    setState(() {});
  }

  // „+ Kategorie": noch nicht verwendete Kategorie als Tag aufnehmen und direkt
  // als Pinsel aktivieren (der Nutzer will jetzt Wörter dafür markieren).
  Future<void> _addDraftTag() async {
    final unused = [
      for (final c in _categories)
        if (!_draftTags.contains(c.id)) c,
    ];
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
    // Die neue Kategorie wird sofort zum Pinsel — der wirkt nur im Bereinigt-Tab,
    // also dorthin springen.
    setState(() {
      _draft.addTag(picked.id, sub);
      _tab = _Tab.clean;
    });
  }

  /// Unterkategorie-Auswahl (Mockup Schritt 2). Rückgabe: Name oder null = ohne
  /// (auch bei Wegtippen des Sheets → optional).
  Future<String?> _pickSubcategory(Category cat) =>
      showModalBottomSheet<String>(
        context: context,
        backgroundColor: context.colors.inset,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _SubcategoryPicker(category: cat),
      );

  // ── Aufgaben im Bearbeiten-Modus ────────────────────────────────────────────

  // „+ Aufgabe" (Toggle): an → kurzes Kategorie-Menü + Auswahl-Modus; aus →
  // abbrechen (aktive Auswahl verwerfen), zurück zum normalen Textfeld.
  Future<void> _onAddTaskChip() async {
    // Chip erneut antippen = raus (aus Hinzufügen ODER Löschen).
    if (_draft.taskMode || _draft.taskDeleteMode) {
      setState(() => _draft.exitTaskMode());
      return;
    }
    final picked = await _pickTaskAction();
    if (picked == null || !mounted) return;
    setState(() {
      if (picked == kDeleteTasks) {
        _draft.enterTaskDeleteMode();
      } else if (picked is Category) {
        _draft.enterTaskMode(picked.id);
      }
      _highlightCatId = null;
      _tab = _Tab.clean;
    });
  }

  /// Aufgaben-Sheet: Kategorie wählen (→ neue Aufgabe markieren) ODER rechts
  /// oben „Aufgabe entfernen" (→ Lösch-Modus). Kategorie wechseln = Chip aus
  /// und wieder an.
  Future<Object?> _pickTaskAction() => showModalBottomSheet<Object>(
    context: context,
    backgroundColor: context.colors.inset,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CategoryPicker(
      title: AppLocalizations.of(context)!.addTaskCatTitle,
      subtitle: AppLocalizations.of(context)!.addTaskCatSubtitle,
      categories: _categories,
      trailingAction: AppLocalizations.of(context)!.removeTaskAction,
    ),
  );

  // Eine Textstelle trägt genau EINE Aufgabe: die Auswahl stoppt vor einer
  // bestehenden, statt sie zu überschreiben — mit kurzer Erklärung. Die
  // gesperrten Wörter kommen aus dem letzten Build (`_lockedTaskWords`) statt
  // sie pro Zeigerbewegung neu über den ganzen Text zu suchen.
  void _selectTaskRange(int fromWord, int toWord) {
    late final bool ok;
    setState(() {
      ok = _draft.selectTaskRange(fromWord, toWord, locked: _lockedTaskWords);
    });
    if (!ok) _showTaskLockedHint();
  }

  /// Aktive Auswahl komplett verwerfen — der Aufgaben-Modus BLEIBT an (man will
  /// meist gleich neu markieren). Auslöser: das einzige gewählte Wort nochmal
  /// antippen oder daneben tippen.
  void _clearTaskSelection() {
    if (_draft.activeTaskId == null) return;
    setState(() => _draft.discardActiveTask());
  }

  // ✓ : aktive Auswahl als gesetzte Draft-Aufgabe übernehmen und Modus verlassen.
  void _confirmActiveTask() {
    setState(_draft.confirmActiveTask);
  }

  // Aufgabe entfernen (Antippen im Aufgaben-Modus → ✕-Sprechblase).
  // Die Kategorie-Textstelle bleibt bestehen.
  void _removeTaskByKey(String key) {
    setState(() => _draft.removeTaskByKey(key));
  }

  /// Tippen NEBEN den Inhalt (freie Fläche): hebt jede aktive Markierung auf —
  /// Kategorie-Hervorhebung (Anzeige), Pinsel und laufende Aufgaben-Auswahl
  /// (Bearbeiten) sowie die Text-/Tastatur-Auswahl. Läuft als äußerer Tap: die
  /// inneren Gesten (Text, Tags, Buttons) gewinnen die Arena zuerst, hier landet
  /// nur, was daneben getippt wurde.
  void _onOutsideTap() {
    final hadSelection =
        _highlightCatId != null ||
        (_editMode &&
            (_brushCatId != null ||
                _draft.activeTaskId != null ||
                _draft.taskDeleteMode));
    FocusManager.instance.primaryFocus?.unfocus();
    if (!hadSelection) return;
    setState(() {
      _highlightCatId = null;
      if (_editMode) {
        _draft.brushCatId = null;
        // Im Hinzufügen-Modus nur die laufende AUSWAHL verwerfen — der Modus
        // bleibt an (sonst fliegt man beim Danebentippen ganz heraus). Aus dem
        // LÖSCH-Modus kommt man per Danebentippen dagegen heraus.
        _draft.discardActiveTask();
        if (_draft.taskDeleteMode) _draft.exitTaskMode();
        _draft.pruneEmptyTags();
      }
    });
  }

  // Farbe eines Aufgaben-Markers (EditDraft liefert nur Kategorie-IDs auf).
  Color _taskColor(String? catId) {
    final c = _catFor(catId);
    return c != null ? Color(c.colorValue) : context.colors.textDim;
  }

  // Aufgaben-Marken (Char-Bereiche) für Anzeige/Entfernen — Farben aufgelöst.
  // Einmal pro Build (nicht je Teil-Widget), s. [_taskSpans].
  List<_EditTaskSpan> _editTaskSpans(List<Task> existing) => [
    for (final s in _draft.taskSpans(existing))
      _EditTaskSpan(
        start: s.start,
        end: s.end,
        color: _taskColor(s.categoryId),
        key: s.key,
        active: s.active,
      ),
  ];

  // Ergebnis des letzten Builds: Aufgaben-Marken + die daraus gesperrten Wörter.
  // Beides ist pro Build konstant; die Gesten-Callbacks (Wischen!) lesen es,
  // statt es je Bewegung neu über den ganzen Text zu berechnen.
  List<_EditTaskSpan> _taskSpans = const [];
  Set<int> _lockedTaskWords = const {};

  Future<void> _confirmDelete() async {
    if (_deleteBusy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text(AppLocalizations.of(context)!.deleteEntryTitle),
        content: Text(AppLocalizations.of(context)!.deleteEntryBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              AppLocalizations.of(context)!.cancel,
              style: TextStyle(color: context.colors.text2),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              AppLocalizations.of(context)!.delete,
              style: TextStyle(color: AppColors.coral),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    _deleteBusy = true;
    final result = await ref
        .read(repositoryProvider)
        .deleteRecording(widget.recordingId);
    if (!mounted) return;
    if (result.isErr) {
      _deleteBusy = false;
      _showError(AppLocalizations.of(context)!.delete, result.error);
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bg,
      body: SafeArea(
        child: _loading
            ? Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: context.colors.accent,
                ),
              )
            : (_error != null || _recording == null)
            ? Center(
                child: Text(
                  '${AppLocalizations.of(context)!.entryLoadFailed}\n$_error',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: context.colors.textMut),
                ),
              )
            : _buildContent(_recording!),
      ),
    );
  }

  Widget _buildContent(Recording rec) {
    // Aufgaben dieser Notiz — live beobachtet, damit Löschen/Erledigen im
    // Aufgaben-Tab die Unterstreichung im Fließtext sofort widerspiegelt.
    final recTasks = [
      for (final t in ref.watch(tasksProvider).valueOrNull ?? const <Task>[])
        if (t.recordingId == rec.id) t,
    ];
    // Aufgaben-Marken + gesperrte Wörter EINMAL je Build (die Gesten-Callbacks
    // lesen sie danach, statt sie je Bewegung neu zu berechnen).
    _taskSpans = _editMode ? _editTaskSpans(recTasks) : const [];
    _lockedTaskWords = _editMode ? _draft.lockedTaskWords(recTasks) : const {};
    final locale = Localizations.localeOf(context).languageCode;
    final time = timeHm(rec.createdAt, locale);
    final date =
        '${rec.createdAt.day}. ${monthShort(rec.createdAt, locale)} ${rec.createdAt.year}';
    // Freies Text-Tippen = Edit-Modus ohne Pinsel; bei offener Tastatur klappt
    // das obere Chrome ein, damit das Textfeld die volle Höhe bekommt.
    final typingText =
        _editMode &&
        _brushCatId == null &&
        !_taskMode &&
        !_draft.taskDeleteMode &&
        _tab == _Tab.clean;
    final keyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;
    // Beim Titel-Tippen NICHT einklappen (sonst verschwindet das Titel-Textfeld
    // beim Öffnen der Tastatur und der Fokus geht sofort verloren).
    final collapseChrome =
        typingText && keyboardOpen && !_titleEditing && !_textSelectionActive;

    return PopScope(
      // System-Back im Edit-Modus: Draft verwerfen (mit Rückfrage) statt
      // stillschweigend „gespeichert lassen" — der Screen bleibt offen.
      canPop: !_editMode,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leaveEditMode();
      },
      child: GestureDetector(
        // „Rausklicken" hebt Markierungen auf (s. [_onOutsideTap]).
        behavior: HitTestBehavior.opaque,
        onTap: _onOutsideTap,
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
                    child: Row(
                      children: [
                        Icon(
                          Icons.chevron_left_rounded,
                          size: 22,
                          color: context.colors.textMut,
                        ),
                        Text(
                          AppLocalizations.of(context)!.journalTitle,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: context.colors.textMut,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Löschen (kompaktes Icon — im Design steckt Löschen im Bearbeiten-
                  // Modus; in Phase 1 bleibt es direkt erreichbar).
                  PressableScale(
                    scale: 0.9,
                    onTap: _confirmDelete,
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: context.colors.surface,
                        border: Border.all(color: context.colors.border),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.delete_outline_rounded,
                        size: 17,
                        color: context.colors.textMut,
                      ),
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
                          color: _editMode
                              ? context.colors.text
                              : context.colors.surface,
                          border: Border.all(
                            color: _editMode
                                ? context.colors.text
                                : context.colors.border,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!_editMode) ...[
                              Icon(
                                Icons.edit_outlined,
                                size: 15,
                                color: context.colors.textMut,
                              ),
                              const SizedBox(width: 5),
                            ],
                            Text(
                              _editMode
                                  ? AppLocalizations.of(context)!.doneLabel
                                  : AppLocalizations.of(context)!.editLabel,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                // „Fertig" liegt auf c.text-Fill → Label c.bg (onAccent
                                // war auf hellen Themes dunkel auf dunkel).
                                color: _editMode
                                    ? context.colors.bg
                                    : context.colors.textMut,
                              ),
                            ),
                          ],
                        ),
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
                  const SizedBox(
                    height: 4,
                  ), // 14 + 4 = 18 (Design: margin-top 18)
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
                            busy: _titleRegenBusy,
                            onTap: _regenerateTitle,
                          )
                        : null,
                  ),
                  const SizedBox(height: 7),
                ],
                Text(
                  '$date · $time',
                  style: TextStyle(fontSize: 14, color: context.colors.textMut),
                ),
                const SizedBox(height: 16),
                if (_editMode)
                  _EditTagsRow(
                    tagIds: _draftTags,
                    catFor: _catFor,
                    brushCatId: _brushCatId,
                    pulse: _pulseCtrl,
                    taskMode: _taskMode,
                    taskDeleteMode: _draft.taskDeleteMode,
                    // Aufgaben-Chip pulsiert in der Farbe der gewählten Kategorie
                    // (ersetzt die frühere Hinweiszeile darunter).
                    taskColor: _taskMode ? _taskColor(_taskDraftCat) : null,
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
                const SizedBox(height: 20),
              ],
              _TabBar(selected: _tab, onTab: _onTab),
              const SizedBox(height: 18),
              Expanded(
                child: SingleChildScrollView(
                  // Beim Wort-Malen (Pinsel aktiv) das Scrollen sperren — sonst
                  // kämpfen Wisch-Markierung und Scroll um dieselbe Geste (Mockup:
                  // touch-action none).
                  physics: _brushing
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  child: switch (_tab) {
                    // Im Edit-Modus zeigt der Tab die (ggf. neu generierte)
                    // Draft-Zusammenfassung + den Regenerieren-Button (gehört
                    // thematisch hierher, nicht dauerhaft unter die Tags).
                    _Tab.summary =>
                      _editMode
                          ? _EditSummaryView(
                              summary: _draftSummary ?? rec.summary,
                              catFor: _catFor,
                              busy: _regenBusy,
                              onRegenerate: _regenerateSummary,
                            )
                          : _SummaryView(summary: rec.summary, catFor: _catFor),
                    // Bearbeiten: der Hinweis sitzt HIER — an derselben Stelle, an
                    // der die Ansicht ihre „Fließtext / Markdown"-Zeile hat. So ist
                    // der Block über den Tabs in beiden Modi gleich hoch und der
                    // Text springt beim Umschalten nicht (Geräte-Feedback).
                    _Tab.clean =>
                      _editMode
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _EditHint(
                                  brushCat: _catFor(_brushCatId),
                                  taskMode: _taskMode,
                                  taskDeleteMode: _draft.taskDeleteMode,
                                ),
                                const SizedBox(height: 13),
                                if (_taskMode || _draft.taskDeleteMode)
                                  _EditTaskArea(
                                    draftText: _draftText,
                                    taskSpans: _taskSpans,
                                    wordColorOf: _draftWordColor,
                                    activeTaskId: _activeTaskId,
                                    deleteMode: _draft.taskDeleteMode,
                                    pulse: _pulseCtrl,
                                    onSelectRange: _selectTaskRange,
                                    onClearSelection: _clearTaskSelection,
                                    onConfirm: _confirmActiveTask,
                                    onRemoveTask: _removeTaskByKey,
                                  )
                                else
                                  _EditCleanArea(
                                    draftText: _draftText,
                                    brushCatId: _brushCatId,
                                    catFor: _catFor,
                                    isMarked: _isWordMarked,
                                    wordColorOf: _draftWordColor,
                                    wordCatIdOf: _draftWordCatId,
                                    onSetWord: _setWordMark,
                                    onRestoreWord: _restoreWordCat,
                                    onStrokeEnd: _onStrokeEnd,
                                    onBlockedByTask: _showTaskLockedHint,
                                    onSelectionActive: (active) {
                                      if (_textSelectionActive == active) {
                                        return;
                                      }
                                      setState(
                                        () => _textSelectionActive = active,
                                      );
                                    },
                                    onTextChanged: _onDraftTextChanged,
                                    pulse: _pulseCtrl,
                                    taskSpans: _taskSpans,
                                    lockedWords: _lockedTaskWords,
                                  ),
                              ],
                            )
                          : _CleanTab(
                              text: rec.cleanedText ?? rec.rawTranscript,
                              statements: _statements,
                              tasks: recTasks,
                              catFor: _catFor,
                              highlightCatId: _highlightCatId,
                              pulse: _pulseCtrl,
                              markdown: _entryMarkdown(rec),
                              onShareMarkdown: () =>
                                  ref.read(markdownShareProvider)(
                                    _entryMarkdown(rec),
                                    // Dateiname mit Titel-Slug (falls Titel vorhanden).
                                    fileName: entryExportFileName(rec),
                                    subject: 'Disponere',
                                  ),
                            ),
                    // Roh-Text im Ansichtsmodus auswählbar/kopierbar (langes Drücken
                    // → Auswahl + Kopieren-Menü).
                    _Tab.raw => SelectableText(
                      rec.rawTranscript,
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.7,
                        color: context.colors.textDim2,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Bereinigt-Tab: Fließtext/Markdown-Umschalter + farbiger Fließtext ─────────
