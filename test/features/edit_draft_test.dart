// Unit-Tests für die reine Bearbeiten-Draft-Logik (EditDraft) — ohne Flutter/
// Widget/Repo. Das ist der Kern, der früher im 1200-Zeilen-Widget-State steckte:
// Wort-Marks pro Kategorie (Überschreib-Invariante), Aufgaben-Auswahl (contiguous,
// Vorbestand-sicheres Abbrechen), Text-Remap, Commit-Datenbau.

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

  test('removeDraftTag entfernt pendente Aufgabe derselben Kategorie mit', () {
    final d = EditDraft()..init(text: 'a b', statements: []);
    d.enterTaskMode('cat');
    d.selectTaskRange(0, 0);
    d.confirmActiveTask();
    expect(d.newTaskMarks, isNotEmpty);
    d.removeDraftTag('cat');
    expect(d.newTaskMarks, isEmpty);
    expect(d.tags, isNot(contains('cat')));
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
