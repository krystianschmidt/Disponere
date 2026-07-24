// Unit-Tests für die reine Bearbeiten-Draft-Logik (EditDraft) — ohne Flutter/
// Widget/Repo. Das ist der Kern, der früher im 1200-Zeilen-Widget-State steckte:
// Wort-Marks pro Kategorie (Überschreib-Invariante), Aufgaben-Auswahl (contiguous,
// Abbrechen stellt den Vorzustand her), Text-Remap, Commit-Datenbau, Sperren.

import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:disponere/features/journal/edit_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 7, 23);

  Statement stmt(String id, String text, String cat, {int order = 0}) =>
      Statement(
        id: id, recordingId: 'r1', userId: 'u', text: text, categoryId: cat,
        confidence: 1, userConfirmed: true, orderIndex: order,
        createdAt: now, updatedAt: now,
      );

  test('init baut Marks/Tags aus vorhandenen Statements', () {
    final d = EditDraft()
      ..init(text: 'Heute war im Büro Stress.', statements: [
        stmt('s1', 'Heute war im Büro', 'arbeit'),
      ]);
    expect(d.text, 'Heute war im Büro Stress.');
    expect(d.tags, ['arbeit']);
    expect(d.marks['arbeit'], isNotEmpty);
    expect(d.dirty, isFalse);
  });

  test('setWordMark: „eine Farbe pro Wort" — Übermalen überschreibt', () {
    final d = EditDraft()..init(text: 'a b c', statements: []);
    d.tags.addAll(['x', 'y']);
    d.brushCatId = 'x';
    d.setWordMark(0, add: true);
    d.brushCatId = 'y';
    d.setWordMark(0, add: true);
    expect(d.marks['x']?.contains(0) ?? false, isFalse, reason: 'aus x entfernt');
    expect(d.marks['y']?.contains(0), isTrue);
    expect(d.dirty, isTrue);
  });

  test('BUG: übermalte Kategorie kommt beim ABWÄHLEN des Wortes zurück', () {
    final d = EditDraft()
      ..init(text: 'a b', statements: [stmt('s', 'a', 'alt')]);
    d.addTag('neu', null); // wird Pinsel
    d.setWordMark(0, add: true); // „alt" übermalt
    expect(d.wordCatId(0), 'neu');
    d.setWordMark(0, add: false); // wieder abgewählt
    expect(d.wordCatId(0), 'alt', reason: 'alte Kategorie zurück, nicht farblos');
  });

  test('selectTaskRange: zusammenhängend + setzt zugleich Kategorie-Marks (Q1)', () {
    final d = EditDraft()..init(text: 'a b c d', statements: []);
    d.enterTaskMode('cat');
    d.selectTaskRange(2, 1); // umgekehrt → normalisiert zu {1,2}
    expect(d.newTaskMarks.values.single, {1, 2});
    expect(d.marks['cat'], {1, 2});
    expect(d.tags, contains('cat'));
  });

  test('discardActiveTask lässt einen VORBESTAND stehen (entkategorisiert nicht)',
      () {
    final d = EditDraft()
      ..init(text: 'a b c', statements: [stmt('s', 'a b', 'cat')]);
    // 'cat' hat schon Wörter 0,1.
    d.enterTaskMode('cat');
    d.selectTaskRange(0, 2); // erweitert um Wort 2
    d.discardActiveTask();
    expect(d.marks['cat'], {0, 1}, reason: 'nur das neu markierte 2 fällt weg');
    expect(d.activeTaskId, isNull);
  });

  test('BUG: Aufgaben-Auswahl zurückziehen gibt die ÜBERMALTE Kategorie zurück '
      '(verrutschen darf keine Kategorie-Stelle vernichten)', () {
    final d = EditDraft()
      ..init(text: 'a b c d', statements: [stmt('s', 'c d', 'alt')]);
    d.enterTaskMode('neu');
    d.selectTaskRange(0, 3); // verrutscht über die „alt"-Stelle
    expect(d.wordCatId(2), 'neu', reason: 'währenddessen übermalt');
    d.selectTaskRange(0, 1); // wieder zurückgezogen
    expect(d.wordCatId(2), 'alt', reason: 'Kategorie zurück');
    expect(d.wordCatId(3), 'alt');
    expect(d.marks['alt'], {2, 3});
  });

  test('BUG: Aufgaben-Auswahl abbrechen stellt den Zustand VOR der Auswahl her',
      () {
    final d = EditDraft()
      ..init(text: 'a b c', statements: [stmt('s', 'b', 'alt')]);
    d.enterTaskMode('neu');
    d.selectTaskRange(0, 2);
    d.discardActiveTask();
    expect(d.wordCatId(1), 'alt');
    expect(d.wordCatId(0), isNull, reason: 'vorher frei → bleibt frei');
    expect(d.marks['neu'] ?? const <int>{}, isEmpty);
  });

  test('onTextChanged remappt AUCH die Aufgaben-Wortindizes', () {
    final d = EditDraft()..init(text: 'Heute Büro', statements: []);
    d.enterTaskMode('cat');
    d.selectTaskRange(0, 0); // „Heute"
    d.confirmActiveTask();
    d.onTextChanged('Notiz Heute Büro'); // +1 Wort vorne
    final tasks = d.buildTasks(recordingId: 'r1', userId: 'u', now: now);
    expect(tasks.single.sourceText, 'Heute', reason: 'nicht auf „Notiz" verschoben');
  });

  test('confirm → buildStatements + buildTasks (Text = zusammenhängender Bereich)',
      () {
    final d = EditDraft()..init(text: 'Rechnung senden heute', statements: []);
    d.enterTaskMode('arbeit');
    d.selectTaskRange(0, 1); // „Rechnung senden"
    d.confirmActiveTask();
    final stmts = d.buildStatements(recordingId: 'r1', userId: 'u', now: now);
    expect(stmts.single.text, 'Rechnung senden');
    expect(stmts.single.categoryId, 'arbeit');
    final tasks = d.buildTasks(recordingId: 'r1', userId: 'u', now: now);
    expect(tasks.single.text, 'Rechnung senden');
    expect(tasks.single.sourceText, 'Rechnung senden');
    expect(tasks.single.categoryId, 'arbeit');
  });

  test('Tag-× ist auch bei einer GERADE GESETZTEN Aufgabe gesperrt — eine Regel '
      'für gespeicherte und neue (der Nutzer bekommt immer die Erklärung)', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.enterTaskMode('cat');
    d.selectTaskRange(0, 0);
    d.confirmActiveTask();
    expect(d.newTaskMarks, isNotEmpty);
    expect(d.removeDraftTag('cat'), isFalse);
    expect(d.tags, contains('cat'));
    // Erst Aufgabe weg, dann geht der Tag.
    d.removeTaskByKey(d.newTaskMarks.keys.first);
    expect(d.removeDraftTag('cat'), isTrue);
    expect(d.tags, isNot(contains('cat')));
  });

  Task task(String id, String anchor, {String? cat}) => Task(
        id: id, userId: 'u', text: 'egal', done: false, recordingId: 'r1',
        categoryId: cat, sourceText: anchor, createdAt: now, updatedAt: now,
      );

  test('BUG: eine BESTEHENDE Aufgabe wird nicht überschrieben — die Auswahl '
      'lässt sich dort gar nicht erst setzen (Meldung)', () {
    final d = EditDraft()..init(text: 'Rechnung senden heute', statements: []);
    final vorhanden = task('t1', 'Rechnung senden', cat: 'arbeit');
    d.enterTaskMode('arbeit');
    final locked = d.lockedTaskWords([vorhanden]);
    expect(locked, {0, 1});
    // Start mitten in der bestehenden Aufgabe → gar keine Auswahl.
    expect(d.selectTaskRange(1, 2, locked: locked), isFalse);
    expect(d.activeTaskId, isNull);
    expect(d.removedTaskIds, isEmpty, reason: 'die alte bleibt unangetastet');
  });

  test('Auswahl STOPPT vor einer bestehenden Aufgabe (zusammenhängend)', () {
    final d = EditDraft()
      ..init(text: 'Heute Rechnung senden', statements: []);
    final vorhanden = task('t1', 'senden', cat: 'arbeit');
    d.enterTaskMode('arbeit');
    final locked = d.lockedTaskWords([vorhanden]);
    // Von „Heute" bis über „senden" ziehen → endet vor „senden".
    expect(d.selectTaskRange(0, 2, locked: locked), isFalse);
    expect(d.newTaskMarks.values.single, {0, 1});
  });

  test('freie Stelle neben einer Aufgabe bleibt wählbar', () {
    final d = EditDraft()..init(text: 'Rechnung senden heute', statements: []);
    final vorhanden = task('t1', 'Rechnung', cat: 'arbeit');
    d.enterTaskMode('arbeit');
    final locked = d.lockedTaskWords([vorhanden]);
    expect(d.selectTaskRange(2, 2, locked: locked), isTrue);
    d.confirmActiveTask();
    expect(d.removedTaskIds, isEmpty);
    expect(d.taskSpans([vorhanden]), hasLength(2));
  });

  test('BUG: Tag-× ist gesperrt, solange eine GESPEICHERTE Aufgabe daran hängt',
      () {
    final d = EditDraft()
      ..init(text: 'Heute Büro', statements: [stmt('s', 'Büro', 'cat')]);
    final vorhanden = task('t1', 'Büro', cat: 'cat');
    expect(d.removeDraftTag('cat', existing: [vorhanden]), isFalse);
    expect(d.tags, contains('cat'), reason: 'Tag bleibt → keine Aufgabe ohne Tag');
    // Erst Aufgabe entfernen, dann geht der Tag.
    d.removeTaskByKey('t1');
    expect(d.removeDraftTag('cat', existing: [vorhanden]), isTrue);
    expect(d.tags, isNot(contains('cat')));
  });

  test('BUG: komplett übermalte Kategorie verliert ihren Tag SOFORT '
      '(nicht erst beim Speichern)', () {
    final d = EditDraft()
      ..init(text: 'Heute Büro', statements: [stmt('s', 'Heute', 'alt')]);
    d.addTag('neu', null); // wird sofort Pinsel
    d.setWordMark(0, add: true); // übermalt die einzige Stelle von „alt"
    d.pruneEmptyTags();
    expect(d.tags, ['neu']);
    expect(d.marks.containsKey('alt'), isFalse);
  });

  test('pruneEmptyTags behält den frisch aufgenommenen (noch ungemalten) Tag', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.addTag('neu', null);
    d.pruneEmptyTags();
    expect(d.tags, contains('neu'), reason: 'Pinsel-Kategorie bleibt stehen');
  });

  test('restoreWordCat gibt einem Wort seine ursprüngliche Kategorie zurück', () {
    final d = EditDraft()
      ..init(text: 'Heute Büro', statements: [stmt('s', 'Heute', 'alt')]);
    d.addTag('neu', null);
    d.setWordMark(0, add: true); // übermalt
    expect(d.wordCatId(0), 'neu');
    d.restoreWordCat(0, 'alt'); // Wisch-Auswahl zurückgezogen
    expect(d.wordCatId(0), 'alt');
    expect(d.marks['neu']?.contains(0) ?? false, isFalse);
  });

  // ── Randfälle (Audit 2026-07-24) ──────────────────────────────────────────

  test('RANDFALL: nach einer Textänderung darf das Rückgängig-Gedächtnis keine '
      'Kategorie auf ein FREMDES Wort zurückholen (Indizes verschieben sich)',
      () {
    final d = EditDraft()
      ..init(text: 'a b c', statements: [stmt('s', 'b', 'alt')]);
    d.addTag('neu', null);
    d.setWordMark(1, add: true); // „b" übermalt: alt → neu (Merker: 1→alt)
    d.onTextChanged('x a b c'); // ein Wort vorne: alle Indizes +1
    d.setWordMark(1, add: false); // Nutzer wählt jetzt „a" ab
    expect(d.wordCatId(1), isNull,
        reason: 'keine Geister-Kategorie aus einem veralteten Index');
  });

  test('RANDFALL: Pinsel wählen verlässt den Aufgaben-LÖSCH-Modus', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.enterTaskDeleteMode();
    d.toggleBrush('cat');
    expect(d.taskDeleteMode, isFalse,
        reason: 'sonst pinselt man in der Lösch-Ansicht');
    expect(d.brushCatId, 'cat');
  });

  test('RANDFALL: „+ Kategorie" verlässt den Aufgaben-LÖSCH-Modus', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.enterTaskDeleteMode();
    d.addTag('neu', null);
    expect(d.taskDeleteMode, isFalse);
  });

  test('RANDFALL: Aufgaben-Modus betreten verlässt den Pinsel — und umgekehrt',
      () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.addTag('cat', null); // Pinsel an
    d.enterTaskMode('cat');
    expect(d.brushCatId, isNull);
    d.toggleBrush('cat');
    expect(d.taskMode, isFalse);
  });

  test('RANDFALL: leerer Text — Auswahl/Marks bleiben leer, kein Absturz', () {
    final d = EditDraft()..init(text: '', statements: []);
    d.enterTaskMode('cat');
    d.selectTaskRange(0, 0);
    d.confirmActiveTask();
    expect(d.buildTasks(recordingId: 'r', userId: 'u', now: now), isEmpty);
    expect(d.buildStatements(recordingId: 'r', userId: 'u', now: now), isEmpty);
  });

  test('RANDFALL: Aufgabe entfernen + Draft verwerfen ⇒ nichts wird gelöscht',
      () {
    final d = EditDraft()..init(text: 'Heute Büro', statements: []);
    d.removeTaskByKey('t1');
    expect(d.removedTaskIds, contains('t1'));
    // „Zurück/Verwerfen" ersetzt den Draft komplett — der Screen legt einen
    // neuen an; hier gleichwertig: init() setzt den Aufgaben-Zustand zurück.
    d.init(text: 'Heute Büro', statements: []);
    expect(d.removedTaskIds, isEmpty);
  });

  test('removeTaskByKey: bestehende → removedTaskIds; Draft-ID → sofort weg', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.removeTaskByKey('existing-id');
    expect(d.removedTaskIds, contains('existing-id'));
  });

  test('taskSpans matcht bestehende Aufgabe über sourceText', () {
    final d = EditDraft()..init(text: 'Heute Büro Stress', statements: []);
    final spans = d.taskSpans([
      Task(id: 't1', userId: 'u', text: 'egal', done: false, recordingId: 'r1',
          sourceText: 'Büro', createdAt: now, updatedAt: now),
    ]);
    expect(spans, hasLength(1));
    expect(spans.single.key, 't1');
    expect(d.text.substring(spans.single.start, spans.single.end), 'Büro');
  });

  test('entfernte bestehende Aufgabe erscheint NICHT mehr in taskSpans', () {
    final d = EditDraft()..init(text: 'Heute Büro', statements: []);
    final t = Task(id: 't1', userId: 'u', text: 'x', done: false, recordingId: 'r1',
        sourceText: 'Büro', createdAt: now, updatedAt: now);
    d.removeTaskByKey('t1');
    expect(d.taskSpans([t]), isEmpty);
  });
}
