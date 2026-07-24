// Der Fließtext im Bearbeiten-Modus darf beim Umschalten NICHT springen:
// Textfeld (tippen) ↔ Pinsel-Ansicht (Kategorie markieren) ↔ Aufgaben-Auswahl
// müssen exakt dieselbe Textfläche haben (Position UND Breite) — sonst bricht
// der Text anders um und die ganze Notiz verrutscht (Geräte-Befund 2026-07-24).

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<Category> _setup(WidgetTester tester) async {
  final repo = InMemoryJournalRepository();
  addTearDown(repo.dispose);
  await repo.seedDefaultCategories('local');
  final arbeit = (await repo.getCategories(userId: 'local')).value
      .firstWhere((c) => c.name == 'Arbeit');
  final now = DateTime(2026, 7, 4, 9);
  await repo.saveRecording(Recording(
    id: 'r1', userId: 'local', createdAt: now, updatedAt: now,
    rawTranscript: 'roh',
    cleanedText: 'Heute war ich im Büro. Danach war ich noch joggen.',
    status: ProcessingStatus.done,
    title: 'Ein Titel',
  ));
  await repo.saveStatement(Statement(
    id: 's1', recordingId: 'r1', userId: 'local',
    text: 'Heute war ich im Büro.',
    categoryId: arbeit.id, confidence: 0.5, userConfirmed: false,
    orderIndex: 0, createdAt: now, updatedAt: now,
  ));
  await tester.pumpWidget(ProviderScope(
    overrides: [repositoryProvider.overrideWithValue(repo)],
    child: l10nApp(const DetailScreen(recordingId: 'r1')),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
  return arbeit;
}

/// Textfläche des Editierfelds: `EditableText` ist um den Cursor-Abstand
/// breiter als der Text, den es layoutet (s. `editableCaretMargin`).
Rect _fieldTextArea(WidgetTester tester) {
  final r = tester.getRect(find.descendant(
      of: find.byType(TextField), matching: find.byType(EditableText)));
  return Rect.fromLTRB(r.left, r.top, r.right - 3.0, r.bottom);
}

void main() {
  testWidgets(
      'Ansicht → Bearbeiten verschiebt den Text NUR um die Feld-Polsterung '
      '(Titelzeile, Tags und Hinweiszeile sind in beiden Modi gleich hoch)',
      (tester) async {
    await _setup(tester);
    // Ansicht: der farbige Fließtext (erstes SelectableText im Bereinigt-Tab).
    final view = tester.getRect(find.byType(SelectableText).first);

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    final edit = _fieldTextArea(tester);

    // Der Text rückt im Bearbeiten-Modus in den Feld-Rahmen — BEWUSST (der
    // Rahmen zeigt „hier kann getippt werden"). Alles darüber (Titel, Tags,
    // Hinweiszeile) ist gleich hoch; wächst dieser Abstand, hat sich oben
    // wieder etwas eingeschlichen.
    expect(edit.top - view.top, moreOrLessEquals(14, epsilon: 1),
        reason: 'nur die Polsterung des Editierfelds');
    expect(edit.left - view.left, moreOrLessEquals(18, epsilon: 1));
  });

  testWidgets('Textfläche ist in Textfeld, Pinsel und Aufgaben-Auswahl identisch',
      (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    final field = _fieldTextArea(tester);

    // Tag antippen = Pinsel an → Nur-Text-Ansicht.
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    final brush = tester.getRect(find.byKey(const ValueKey('word-mark-text')));
    expect(brush.left, moreOrLessEquals(field.left, epsilon: 0.5),
        reason: 'linke Kante');
    expect(brush.top, moreOrLessEquals(field.top, epsilon: 0.5),
        reason: 'obere Kante');
    expect(brush.width, moreOrLessEquals(field.width, epsilon: 0.5),
        reason: 'Umbruchbreite — sonst bricht der Text anders um');

    // Pinsel aus, dafür Aufgaben-Modus (Chip → Sheet → Kategorie).
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    await tester.tap(find.text('Aufgabe'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Arbeit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final task = tester.getRect(find.byKey(const ValueKey('task-select-text')));
    expect(task.left, moreOrLessEquals(field.left, epsilon: 0.5));
    expect(task.top, moreOrLessEquals(field.top, epsilon: 0.5));
    expect(task.width, moreOrLessEquals(field.width, epsilon: 0.5));
  });
}
