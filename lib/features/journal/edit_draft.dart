import 'package:disponere/core/text/task_marks.dart';
import 'package:disponere/core/text/word_marks.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:uuid/uuid.dart';

/// Ein Aufgaben-Marker im bereinigten Text (Bearbeiten-Modus): Char-Bereich +
/// Kategorie-ID (die Farbe löst der Screen auf) + Schlüssel (bestehende
/// Aufgaben-`id` ODER Draft-`id`) + ob es die gerade aktive (pulsende) neue
/// Aufgabe ist.
class EditTaskSpan {
  const EditTaskSpan({
    required this.start,
    required this.end,
    required this.categoryId,
    required this.key,
    required this.active,
  });
  final int start;
  final int end;
  final String? categoryId;
  final String key;
  final bool active;
}

/// Reiner (Flutter-/Repo-/BuildContext-freier) Zustand + Logik des Bearbeiten-
/// Modus einer Notiz: Wort-Markierungen pro Kategorie, Aufgaben-Auswahl,
/// Titel-/Zusammenfassungs-Draft. Der Screen ([DetailScreen]) besitzt eine
/// Instanz, ruft die Mutationen in `setState(…)` und übergibt beim „Fertig" die
/// gebauten Statements/Aufgaben ([buildStatements]/[buildTasks]) an das Repo.
///
/// Bewusst hier extrahiert (host-testbar), damit die schwere Draft-Logik nicht
/// im Widget-State liegt. Farb-/Kategorie-Auflösung, Picker, Dialoge, Repo und
/// Navigation bleiben im Screen (brauchen BuildContext/Provider).
class EditDraft {
  static const _uuid = Uuid();

  // ── Kategorien / Text ──────────────────────────────────────────────────────
  String text = '';
  String? brushCatId; // aktive Pinsel-Kategorie (null = Textfeld editierbar)
  Map<String, Set<int>> marks = {}; // Kategorie-ID → Wort-Indizes
  List<String> tags = []; // Kategorie-Tags (Reihenfolge)
  Map<String, String?> subcats = {}; // Kategorie-ID → Unterkategorie
  List<SummaryBullet>? summary; // neu generierte Zusammenfassung; null = unverändert
  String? title; // null = unverändert
  bool? titleConfirmed; // null = unverändert
  bool dirty = false;

  // ── Aufgaben ───────────────────────────────────────────────────────────────
  bool taskMode = false; // Auswahl-Modus für EINE neue Aufgabe
  String? taskDraftCat; // Kategorie der neuen Aufgabe
  final Map<String, Set<int>> newTaskMarks = {}; // Draft-ID → (zusammenhängende) Wörter
  final Map<String, String> newTaskCat = {}; // Draft-ID → Kategorie
  String? activeTaskId; // gerade ausgewählte, noch nicht mit ✓ gesetzte Aufgabe
  final Set<String> removedTaskIds = {}; // bestehende Aufgaben → beim Commit löschen
  // Vorbestand (Marks/Tag) VOR der aktiven Auswahl — damit ein Abbruch nur das
  // entfernt, was die Auswahl selbst hinzugefügt hat (eine schon kategorisierte
  // Stelle darf durch Abbrechen nicht entkategorisiert werden).
  Set<int> _activePreMarks = {};
  bool _activePreTag = false;

  /// Aus den vorhandenen Statements den Draft aufbauen (Text + Wort-Marks +
  /// Tag-Reihenfolge + Unterkategorien).
  void init({required String text, required List<Statement> statements}) {
    this.text = text;
    brushCatId = null;
    final m = wordMarksFromStatements(
      text,
      [for (final s in statements) (text: s.text, categoryId: s.categoryId)],
    );
    marks = {for (final e in m.entries) e.key: {...e.value}};
    final seen = <String>{};
    tags = [
      for (final s in statements)
        if (seen.add(s.categoryId)) s.categoryId,
    ];
    final subs = <String, String?>{};
    for (final s in statements) {
      subs.putIfAbsent(s.categoryId, () => s.subcategory);
    }
    subcats = subs;
    summary = null;
    title = null;
    titleConfirmed = null;
    dirty = false;
    _resetTaskState();
  }

  void _resetTaskState() {
    taskMode = false;
    taskDraftCat = null;
    newTaskMarks.clear();
    newTaskCat.clear();
    activeTaskId = null;
    removedTaskIds.clear();
    _activePreMarks = {};
    _activePreTag = false;
  }

  // ── Kategorie-Pinsel ────────────────────────────────────────────────────────

  /// Pinsel wählen/abwählen (schließt den Aufgaben-Modus aus). Rückgabe: ob jetzt
  /// ein Pinsel aktiv ist (der Screen springt dann in den Bereinigt-Tab).
  bool toggleBrush(String catId) {
    if (taskMode) {
      discardActiveTask();
      taskMode = false;
    }
    brushCatId = brushCatId == catId ? null : catId;
    return brushCatId != null;
  }

  /// Ein Wort für die Pinsel-Kategorie setzen/entfernen. INVARIANTE „eine Farbe
  /// pro Wort": Beim Setzen wird das Wort aus ALLEN anderen Kategorien entfernt.
  void setWordMark(int wordIndex, {required bool add}) {
    final brush = brushCatId;
    if (brush == null) return;
    if (add) {
      for (final e in marks.entries) {
        if (e.key != brush) e.value.remove(wordIndex);
      }
      marks.putIfAbsent(brush, () => <int>{}).add(wordIndex);
    } else {
      marks[brush]?.remove(wordIndex);
    }
    dirty = true;
  }

  bool isWordMarked(int wordIndex) =>
      brushCatId != null && (marks[brushCatId]?.contains(wordIndex) ?? false);

  /// Kategorie eines Wortes (höchstens eine — Invariante).
  String? wordCatId(int wordIndex) {
    for (final catId in tags) {
      if (marks[catId]?.contains(wordIndex) ?? false) return catId;
    }
    return null;
  }

  /// Beim Tippen im Textfeld: Wort-Indizes von Kategorien UND gesetzten neuen
  /// Aufgaben auf den neuen Text übertragen (sonst zeigen sie danach auf falsche
  /// Wörter).
  void onTextChanged(String v) {
    marks = remapWordMarks(text, v, marks);
    final remappedTasks = remapWordMarks(text, v, newTaskMarks);
    newTaskMarks
      ..clear()
      ..addAll(remappedTasks);
    newTaskCat.removeWhere((id, _) => !newTaskMarks.containsKey(id));
    text = v;
    dirty = true;
  }

  /// „+ Kategorie": neue (Pinsel-)Kategorie aufnehmen — verlässt den Aufgaben-Modus.
  void addTag(String catId, String? subcategory) {
    if (taskMode) {
      discardActiveTask();
      taskMode = false;
    }
    tags = [...tags, catId];
    subcats[catId] = subcategory;
    brushCatId = catId; // sofort Pinsel
    dirty = true;
  }

  /// Tag entfernen (×): Kategorie + Marks + Unterkategorie aus dem Draft nehmen,
  /// UND pendente neue Aufgaben dieser Kategorie mit-entfernen (sie entstanden
  /// zusammen mit dem Tag). Bestehende Aufgaben sind davon unberührt.
  void removeDraftTag(String catId) {
    tags = [for (final c in tags) if (c != catId) c];
    marks.remove(catId);
    subcats.remove(catId);
    if (brushCatId == catId) brushCatId = null;
    final drop = [for (final id in newTaskMarks.keys) if (newTaskCat[id] == catId) id];
    for (final id in drop) {
      newTaskMarks.remove(id);
      newTaskCat.remove(id);
    }
    if (activeTaskId != null && !newTaskMarks.containsKey(activeTaskId)) {
      activeTaskId = null;
    }
    dirty = true;
  }

  // ── Titel / Zusammenfassung ─────────────────────────────────────────────────

  void setTitle(String value) {
    title = value;
    titleConfirmed = true;
    dirty = true;
  }

  /// Titel-Vorschlag (Regeneration) — unbestätigt (kursiv/gedämpft).
  void setTitleSuggestion(String value) {
    title = value;
    titleConfirmed = false;
    dirty = true;
  }

  void setSummary(List<SummaryBullet> bullets) {
    summary = bullets;
    dirty = true;
  }

  // ── Aufgaben-Auswahl ────────────────────────────────────────────────────────

  /// „+ Aufgabe": Aufgaben-Modus betreten (Pinsel aus), Kategorie setzen.
  void enterTaskMode(String catId) {
    taskMode = true;
    brushCatId = null;
    taskDraftCat = catId;
  }

  /// Aufgaben-Modus verlassen (aktive Auswahl verwerfen).
  void exitTaskMode() {
    discardActiveTask();
    taskMode = false;
  }

  /// Kategorie der neuen Aufgabe wechseln — recolort eine laufende Auswahl.
  void changeTaskCat(String catId) {
    final old = taskDraftCat;
    taskDraftCat = catId;
    final id = activeTaskId;
    if (id != null && old != null && old != catId) {
      _activePreMarks = {...?marks[catId]};
      _activePreTag = tags.contains(catId);
      newTaskCat[id] = catId;
      for (final w in newTaskMarks[id] ?? const <int>{}) {
        marks[old]?.remove(w);
        marks.putIfAbsent(catId, () => <int>{}).add(w);
      }
      if (!tags.contains(catId)) tags.add(catId);
      subcats.putIfAbsent(catId, () => null);
    }
  }

  /// Zusammenhängenden Auswahl-Bereich [von..bis] der neuen Aufgabe setzen.
  /// Eine Aufgabe ist IMMER zusammenhängend → der ganze Bereich wird gefüllt.
  /// Die Marks sind zugleich Kategorie-Marks (Q1; eine Farbe pro Wort).
  void selectTaskRange(int fromWord, int toWord) {
    final cat = taskDraftCat;
    if (cat == null) return;
    final lo = fromWord < toWord ? fromWord : toWord;
    final hi = fromWord < toWord ? toWord : fromWord;
    var id = activeTaskId;
    if (id == null) {
      id = _uuid.v4();
      activeTaskId = id;
      newTaskCat[id] = cat;
      _activePreMarks = {...?marks[cat]};
      _activePreTag = tags.contains(cat);
    }
    final prev = newTaskMarks[id] ?? const <int>{};
    for (final w in prev) {
      marks[newTaskCat[id]]?.remove(w);
    }
    final range = {for (var i = lo; i <= hi; i++) i};
    newTaskMarks[id] = range;
    for (final w in range) {
      for (final e in marks.entries) {
        if (e.key != cat) e.value.remove(w);
      }
      marks.putIfAbsent(cat, () => <int>{}).add(w);
    }
    if (!tags.contains(cat)) tags.add(cat);
    subcats.putIfAbsent(cat, () => null);
    dirty = true;
  }

  /// Aktive Auswahl verwerfen (Abbruch) — auch die mit-gesetzten Kategorie-Marks
  /// dieser Auswahl wieder lösen, ABER nur die von dieser Auswahl neu
  /// hinzugefügten (Vorbestand bleibt).
  void discardActiveTask() {
    final id = activeTaskId;
    if (id == null) return;
    final cat = newTaskCat[id];
    final range = newTaskMarks[id] ?? const <int>{};
    if (cat != null) {
      marks[cat]?.removeAll(range.difference(_activePreMarks));
      if (marks[cat]?.isEmpty ?? false) marks.remove(cat);
      if (!_activePreTag && (marks[cat]?.isEmpty ?? true)) {
        tags.remove(cat);
        subcats.remove(cat);
      }
    }
    newTaskMarks.remove(id);
    newTaskCat.remove(id);
    activeTaskId = null;
    _activePreMarks = {};
    _activePreTag = false;
  }

  /// ✓ : aktive Auswahl als gesetzte Draft-Aufgabe übernehmen, Modus verlassen.
  void confirmActiveTask() {
    final id = activeTaskId;
    if (id != null && (newTaskMarks[id]?.isEmpty ?? true)) {
      newTaskMarks.remove(id);
      newTaskCat.remove(id);
    }
    activeTaskId = null;
    taskMode = false;
  }

  /// Aufgabe entfernen (System-Auswahlmenü). Schlüssel = bestehende `id` ODER
  /// Draft-`id`. Kategorie-Textstelle bleibt bewusst stehen.
  void removeTaskByKey(String key) {
    if (newTaskMarks.containsKey(key)) {
      newTaskCat.remove(key);
      newTaskMarks.remove(key);
    } else {
      removedTaskIds.add(key);
    }
    dirty = true;
  }

  /// Alle Aufgaben-Marken (Char-Bereiche) für Anzeige/Entfernen: bestehende
  /// (nicht entfernte) + gesetzte/aktive Draft-Aufgaben.
  List<EditTaskSpan> taskSpans(List<Task> existing) {
    final out = <EditTaskSpan>[];
    final live = [for (final t in existing) if (!removedTaskIds.contains(t.id)) t];
    for (final r in taskAnchorRanges(text, [for (final t in live) t.sourceText ?? t.text])) {
      final t = live[r.index];
      out.add(EditTaskSpan(
          start: r.start, end: r.end, categoryId: t.categoryId, key: t.id, active: false));
    }
    final ws = wordSpans(text);
    for (final id in newTaskMarks.keys) {
      final m = newTaskMarks[id]!;
      if (m.isEmpty) continue;
      for (final run in runsFromWordMarks(text, m)) {
        final startC = ws[run.firstWord].start;
        out.add(EditTaskSpan(
            start: startC,
            end: startC + run.text.length,
            categoryId: newTaskCat[id],
            key: id,
            active: id == activeTaskId));
      }
    }
    return out;
  }

  // ── Commit-Daten (aus den Marks bauen) ──────────────────────────────────────

  /// Neue Statements aus den Wort-Läufen (wörtliche Teilstrings, userConfirmed).
  List<Statement> buildStatements({
    required String recordingId,
    required String userId,
    required DateTime now,
  }) {
    final out = <Statement>[];
    for (final catId in tags) {
      for (final run in runsFromWordMarks(text, marks[catId] ?? {})) {
        out.add(Statement(
          id: _uuid.v4(),
          recordingId: recordingId,
          userId: userId,
          text: run.text,
          categoryId: catId,
          subcategory: subcats[catId],
          confidence: 1.0,
          userConfirmed: true,
          orderIndex: run.firstWord,
          createdAt: now,
          updatedAt: now,
        ));
      }
    }
    out.sort((a, b) => a.orderIndex.compareTo(b.orderIndex));
    return out;
  }

  /// Neue Aufgaben aus den (gesetzten) Draft-Auswahlen — jede ein zusammen-
  /// hängender Bereich (robust bei aufgetrennter Markierung: erster..letzter Wort-
  /// Index). Text = Anker (sourceText).
  List<Task> buildTasks({
    required String recordingId,
    required String userId,
    required DateTime now,
  }) {
    final out = <Task>[];
    final ws = wordSpans(text);
    for (final id in newTaskMarks.keys) {
      final valid = newTaskMarks[id]!
          .where((i) => i >= 0 && i < ws.length)
          .toList()
        ..sort();
      if (valid.isEmpty) continue;
      final span = text.substring(ws[valid.first].start, ws[valid.last].end);
      final catId = newTaskCat[id];
      out.add(Task(
        id: _uuid.v4(),
        userId: userId,
        text: span,
        done: false,
        recordingId: recordingId,
        categoryId: catId,
        subcategory: catId != null ? subcats[catId] : null,
        sourceText: span,
        createdAt: now,
        updatedAt: now,
      ));
    }
    return out;
  }

  /// Ob sich Text/Titel/Zusammenfassung gegenüber [rec] geändert haben (dann
  /// wird das Recording beim Commit aktualisiert).
  bool recordingChanged(Recording rec) =>
      text != (rec.cleanedText ?? rec.rawTranscript) ||
      summary != null ||
      title != null ||
      titleConfirmed != null;
}
