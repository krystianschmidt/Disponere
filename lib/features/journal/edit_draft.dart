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
  // Wort → Kategorie, die der Pinsel dort ÜBERMALT hat. Wird das Wort wieder
  // abgewählt, kommt sie zurück (s. [setWordMark]).
  final Map<int, String?> _overwritten = {};

  // ── Aufgaben ───────────────────────────────────────────────────────────────
  bool taskMode = false; // Auswahl-Modus für EINE neue Aufgabe
  /// Lösch-Modus: bestehende Aufgaben pulsieren, Antippen bietet ✕ an. Bleibt
  /// nach dem Löschen an (man will oft mehrere entfernen).
  bool taskDeleteMode = false;
  String? taskDraftCat; // Kategorie der neuen Aufgabe
  final Map<String, Set<int>> newTaskMarks = {}; // Draft-ID → (zusammenhängende) Wörter
  final Map<String, String> newTaskCat = {}; // Draft-ID → Kategorie
  String? activeTaskId; // gerade ausgewählte, noch nicht mit ✓ gesetzte Aufgabe
  final Set<String> removedTaskIds = {}; // bestehende Aufgaben → beim Commit löschen
  // URSPRUNGS-Kategorie jedes Wortes, das die AKTIVE Auswahl übermalt hat
  // (null = war frei). Damit bekommt ein Wort seine alte Kategorie zurück, wenn
  // die Auswahl es wieder verlässt oder abgebrochen wird — vorher war eine
  // versehentlich überstrichene Kategorie-Stelle unwiederbringlich weg
  // (Geräte-Befund 2026-07-24).
  final Map<int, String?> _taskOverwritten = {};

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
    taskDeleteMode = false;
    taskDraftCat = null;
    newTaskMarks.clear();
    newTaskCat.clear();
    activeTaskId = null;
    removedTaskIds.clear();
    _taskOverwritten.clear();
  }

  // ── Kategorie-Pinsel ────────────────────────────────────────────────────────

  /// Pinsel wählen/abwählen (verlässt jeden Aufgaben-Modus). Rückgabe: ob jetzt
  /// ein Pinsel aktiv ist (der Screen springt dann in den Bereinigt-Tab).
  bool toggleBrush(String catId) {
    leaveTaskModes();
    brushCatId = brushCatId == catId ? null : catId;
    return brushCatId != null;
  }

  /// Aus JEDEM Aufgaben-Modus aussteigen (Hinzufügen wie Löschen), inkl. einer
  /// laufenden Auswahl. Eine Stelle dafür, damit Pinsel/„+ Kategorie"/Tab-Wechsel
  /// nicht je eigene Teilmengen zurücksetzen (Audit 2026-07-24: der Lösch-Modus
  /// blieb beim Pinselwechsel an — man pinselte in der Lösch-Ansicht).
  void leaveTaskModes() {
    discardActiveTask();
    taskMode = false;
    taskDeleteMode = false;
    taskDraftCat = null;
  }

  /// Setzt ein Wort auf GENAU EINE Kategorie (null = frei). Die einzige Stelle,
  /// an der die Invariante „eine Farbe pro Wort" durchgesetzt wird — Pinsel,
  /// Zurückziehen, Aufgaben-Auswahl und das Rückgängig-Gedächtnis laufen alle
  /// hierüber (vorher vier Kopien derselben Schleife).
  void _assignWordCat(int wordIndex, String? catId) {
    for (final e in marks.entries) {
      if (e.key != catId) e.value.remove(wordIndex);
    }
    if (catId == null) return;
    marks.putIfAbsent(catId, () => <int>{}).add(wordIndex);
    // Der Tag kann zwischenzeitlich leer geworden sein (aufgeräumt wird erst am
    // Strich-Ende, s. [pruneEmptyTags]) — hier zur Sicherheit nachziehen.
    if (!tags.contains(catId)) tags.add(catId);
  }

  /// Ein Wort für die Pinsel-Kategorie setzen/entfernen. Die übermalte Kategorie
  /// wird GEMERKT ([_overwritten]) und kommt beim Abwählen desselben Wortes
  /// zurück — sonst wäre die alte Zuordnung nach „übermalen + wieder abwählen"
  /// endgültig weg (Geräte-Befund 2026-07-24).
  void setWordMark(int wordIndex, {required bool add}) {
    final brush = brushCatId;
    if (brush == null) return;
    if (add) {
      final before = wordCatId(wordIndex);
      if (before != null && before != brush) {
        _overwritten.putIfAbsent(wordIndex, () => before);
      }
      _assignWordCat(wordIndex, brush);
    } else {
      marks[brush]?.remove(wordIndex);
      // Abgewählt → die zuvor übermalte Kategorie zurückholen.
      _assignWordCat(wordIndex, _overwritten.remove(wordIndex));
    }
    dirty = true;
  }

  /// Ein Wort auf eine BESTIMMTE Kategorie zurücksetzen (null = keine) — für das
  /// Zurückziehen beim Wisch-Bereich: ein überstrichenes und wieder verlassenes
  /// Wort bekommt seine ursprüngliche Kategorie zurück (nicht bloß „unmarkiert").
  void restoreWordCat(int wordIndex, String? catId) {
    _overwritten.remove(wordIndex); // explizit zurückgesetzt → Merker hinfällig
    _assignWordCat(wordIndex, catId);
  }

  /// Tags ohne markierte Wörter fallen weg — SCHON im Bearbeiten-Modus, nicht
  /// erst beim Speichern (eine komplett übermalte Kategorie ist weg, also darf
  /// ihr Tag nicht stehen bleiben). Ausgenommen: der aktive Pinsel bzw. die
  /// Aufgaben-Kategorie (frisch per „+ Kategorie" aufgenommen, noch ungemalt)
  /// und Kategorien pendenter Aufgaben. Läuft am Strich-Ende, nicht pro Wort —
  /// sonst verschwände ein Tag mitten im Zurückziehen einer Wisch-Auswahl.
  void pruneEmptyTags() {
    final keep = {
      ?brushCatId,
      if (taskDraftCat != null && taskMode) taskDraftCat!,
      ...newTaskCat.values,
    };
    tags = [
      for (final c in tags)
        if (keep.contains(c) || (marks[c]?.isNotEmpty ?? false)) c,
    ];
    marks.removeWhere((c, w) => w.isEmpty && !keep.contains(c));
    subcats.removeWhere((c, _) => !tags.contains(c));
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
    // Das Rückgängig-Gedächtnis des Pinsels hängt an WORT-INDIZES — die
    // verschieben sich beim Tippen. Ein remap wäre Scheingenauigkeit (die
    // gemerkte Kategorie kann selbst weggetippt worden sein), also endet es
    // hier: sonst holt ein späteres Abwählen eine Kategorie auf ein fremdes
    // Wort zurück (Audit-Befund 2026-07-24).
    _overwritten.clear();
    text = v;
    // Wurde die letzte Stelle einer Kategorie weggetippt, ist ihr Tag hinfällig.
    pruneEmptyTags();
    dirty = true;
  }

  /// „+ Kategorie": neue (Pinsel-)Kategorie aufnehmen — verlässt jeden Aufgaben-Modus.
  void addTag(String catId, String? subcategory) {
    leaveTaskModes();
    tags = [...tags, catId];
    subcats[catId] = subcategory;
    brushCatId = catId; // sofort Pinsel
    dirty = true;
  }

  /// Tag entfernen (×): Kategorie + Marks + Unterkategorie aus dem Draft nehmen.
  ///
  /// GESPERRT (Rückgabe false), solange ÜBERHAUPT eine Aufgabe dieser Kategorie
  /// im Text hängt — gespeichert wie gerade gesetzt. Sonst bliebe sie in der
  /// Kategoriefarbe unterstrichen stehen, obwohl ihr Tag weg ist. Eine Regel für
  /// beide Fälle: erst die Aufgabe entfernen (Aufgaben-Modus → antippen → ✕),
  /// dann den Tag — und der Nutzer bekommt in JEDEM Fall die Erklärung dazu
  /// (Geräte-Feedback 2026-07-24: das stille Mit-Entfernen war überraschend).
  bool removeDraftTag(String catId, {List<Task> existing = const []}) {
    if (taskSpans(existing).any((s) => s.categoryId == catId)) return false;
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
    return true;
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
    leaveTaskModes();
    brushCatId = null;
    taskMode = true;
    taskDraftCat = catId;
  }

  /// Lösch-Modus betreten: nur bestehende Aufgaben antippen/entfernen.
  void enterTaskDeleteMode() {
    leaveTaskModes();
    brushCatId = null;
    taskDeleteMode = true;
    pruneEmptyTags();
  }

  /// Aufgaben-Modus verlassen (aktive Auswahl verwerfen) — beide Varianten.
  void exitTaskMode() {
    leaveTaskModes();
    pruneEmptyTags();
  }

  /// Wort-Indizes, die schon zu einer ANDEREN Aufgabe gehören — dort darf keine
  /// neue Aufgabe hin (eine Textstelle, eine Aufgabe).
  Set<int> lockedTaskWords(List<Task> existing) => taskLockedWords(text, [
        for (final s in taskSpans(existing))
          if (s.key != activeTaskId) (start: s.start, end: s.end),
      ]);

  /// Zusammenhängenden Auswahl-Bereich [von..bis] der neuen Aufgabe setzen.
  /// Eine Aufgabe ist IMMER zusammenhängend → der ganze Bereich wird gefüllt.
  /// Die Marks sind zugleich Kategorie-Marks (Q1; eine Farbe pro Wort).
  ///
  /// [locked] = Wörter bestehender Aufgaben: die Auswahl STOPPT davor, statt sie
  /// zu überschreiben (Rückgabe false → der Aufrufer erklärt es kurz). Eine
  /// Textstelle trägt genau eine Aufgabe; wer sie ersetzen will, entfernt erst
  /// die alte (Geräte-Feedback 2026-07-24 — vorher ersetzte die neue still).
  bool selectTaskRange(int fromWord, int toWord,
      {Set<int> locked = const {}}) {
    final cat = taskDraftCat;
    if (cat == null) return true;
    if (locked.contains(fromWord)) return false; // Start liegt auf einer Aufgabe
    // Vom Anker in Richtung Ziel laufen und vor der ersten gesperrten Stelle
    // stoppen — die Auswahl bleibt dadurch zusammenhängend.
    final step = toWord >= fromWord ? 1 : -1;
    var end = fromWord;
    var blocked = false;
    for (var i = fromWord; i != toWord + step; i += step) {
      if (locked.contains(i)) {
        blocked = true;
        break;
      }
      end = i;
    }
    final lo = fromWord < end ? fromWord : end;
    final hi = fromWord < end ? end : fromWord;

    var id = activeTaskId;
    if (id == null) {
      id = _uuid.v4();
      activeTaskId = id;
      newTaskCat[id] = cat;
    }
    final prev = newTaskMarks[id] ?? const <int>{};
    final range = {for (var i = lo; i <= hi; i++) i};
    // Zurückgezogene Wörter: ursprüngliche Kategorie zurück (nicht einfach
    // entfärben — sonst verliert ein versehentlich überstrichener Satz seine
    // Kategorie endgültig).
    _restoreOverwritten(prev.difference(range));
    // Neu erfasste Wörter: Ursprung merken, BEVOR übermalt wird.
    for (final w in range.difference(prev)) {
      _taskOverwritten.putIfAbsent(w, () => wordCatId(w));
    }
    newTaskMarks[id] = range;
    for (final w in range) {
      _assignWordCat(w, cat);
    }
    subcats.putIfAbsent(cat, () => null);
    dirty = true;
    return !blocked;
  }

  /// Gibt den gemerkten Wörtern ihre ursprüngliche Kategorie zurück (bzw. löst
  /// sie ganz, wenn sie vorher frei waren) und vergisst den Merker.
  void _restoreOverwritten(Iterable<int> words) {
    for (final w in words.toList()) {
      if (!_taskOverwritten.containsKey(w)) continue;
      _assignWordCat(w, _taskOverwritten.remove(w));
    }
  }

  /// Aktive Auswahl verwerfen (Abbruch): der Zustand VOR der Auswahl kommt
  /// zurück — jedes übermalte Wort bekommt seine ursprüngliche Kategorie wieder,
  /// vorher freie Wörter bleiben frei.
  void discardActiveTask() {
    final id = activeTaskId;
    if (id == null) return;
    _restoreOverwritten(newTaskMarks[id] ?? const <int>{});
    _taskOverwritten.clear();
    newTaskMarks.remove(id);
    newTaskCat.remove(id);
    activeTaskId = null;
  }

  /// ✓ : aktive Auswahl als gesetzte Draft-Aufgabe übernehmen, Modus verlassen.
  /// Überschneidungen kann es hier nicht mehr geben — die Auswahl stoppt schon
  /// vor einer bestehenden Aufgabe ([selectTaskRange] mit `locked`).
  void confirmActiveTask() {
    final id = activeTaskId;
    if (id != null && (newTaskMarks[id]?.isEmpty ?? true)) {
      newTaskMarks.remove(id);
      newTaskCat.remove(id);
    }
    // Gesetzt = die Übermalung bleibt (nichts mehr zurückzunehmen).
    _taskOverwritten.clear();
    activeTaskId = null;
    taskMode = false;
    taskDraftCat = null;
  }

  /// Aufgabe entfernen (✕-Sprechblase im Aufgaben-Modus). Schlüssel = bestehende
  /// `id` ODER Draft-`id`. Die Kategorie-Textstelle bleibt bewusst stehen.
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
