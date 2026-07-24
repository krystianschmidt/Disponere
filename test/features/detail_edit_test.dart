// Widget-Tests für den Bearbeiten-Modus nach Design-Mockup:
//   - Tag antippen = Pinsel → Wörter antippen markiert sie (Draft)
//   - „Fertig" committet den Draft (Statements aus Wort-Läufen)
//   - Zurück OHNE „Fertig" verwirft (Regressionstest: speicherte vorher trotzdem)
//   - Tag-× entfernt die Kategorie, „+ Kategorie" fügt eine hinzu

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Future<InMemoryJournalRepository> _setup(WidgetTester tester,
    {String? title, bool titleConfirmed = false, CleanupService? cleanup}) async {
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
    title: title, titleConfirmed: titleConfirmed,
  ));
  await repo.saveStatement(Statement(
    id: 's1', recordingId: 'r1', userId: 'local',
    text: 'Heute war ich im Büro.',
    categoryId: arbeit.id, confidence: 0.5, userConfirmed: false,
    orderIndex: 0, createdAt: now, updatedAt: now,
  ));

  await tester.pumpWidget(ProviderScope(
    overrides: [
      repositoryProvider.overrideWithValue(repo),
      // Für „Zusammenfassung neu generieren" (deterministischer Fake statt LLM).
      cleanupProvider.overrideWithValue(cleanup ?? FakeCleanupService()),
    ],
    child: l10nApp(const DetailScreen(recordingId: 'r1')),
  ));
  // Nicht pumpAndSettle: die Detail-Ansicht hat eine Dauer-Puls-Animation.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
  return repo;
}

/// Tippt auf das ERSTE Wort der Wort-Markier-Fläche (Pinsel muss aktiv sein).
Future<void> _tapFirstWord(WidgetTester tester) async {
  final rect = tester.getRect(find.byKey(const ValueKey('word-mark-text')));
  await tester.tapAt(rect.topLeft + const Offset(6, 10));
  await tester.pump();
}

void main() {
  testWidgets('Bearbeiten-Modus: an/aus, Banner erklärt Pinsel-Geste',
      (tester) async {
    await _setup(tester);

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    expect(find.text('Fertig'), findsOneWidget);
    expect(find.textContaining('Tag antippen zum Markieren'), findsOneWidget);

    // Tag antippen → Pinsel aktiv → Hinweis wechselt auf die Wisch-Erklärung.
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);

    await tester.tap(find.text('Fertig'));
    await tester.pump();
    expect(find.text('Bearbeiten'), findsOneWidget);
  });

  testWidgets('Rausklicken (Tippen daneben) beendet den Pinsel', (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Arbeit')); // Pinsel an
    await tester.pump();
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);

    // Daneben tippen (Datumszeile — kein eigener Tap-Handler) → Pinsel aus.
    await tester.tap(find.textContaining('2026'));
    await tester.pump();
    expect(find.textContaining('antippen oder wischen'), findsNothing);
    expect(find.textContaining('Tag antippen zum Markieren'), findsOneWidget);
    expect(find.text('Fertig'), findsOneWidget, reason: 'bleibt im Edit-Modus');
  });

  testWidgets(
      'REGRESSION: Zurück ohne „Fertig" verwirft die Änderungen (speichert NICHT)',
      (tester) async {
    final repo = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Pinsel aktivieren + erstes Wort umschalten (war markiert → entfernen).
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    await _tapFirstWord(tester);

    // Zurück (← Journal) → Rückfrage → Verwerfen.
    await tester.tap(find.text('Journal'));
    await tester.pump();
    expect(find.text('Änderungen verwerfen?'), findsOneWidget);
    await tester.tap(find.text('Verwerfen'));
    await tester.pump();

    // Edit-Modus beendet, NICHTS gespeichert: Original-Statement unverändert.
    expect(find.text('Bearbeiten'), findsOneWidget);
    final stmts = repo.statementsFor('r1');
    expect(stmts.single.id, 's1');
    expect(stmts.single.userConfirmed, isFalse);
  });

  testWidgets('Wort abwählen + „Fertig" → Statement-Text schrumpft',
      (tester) async {
    final repo = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Arbeit'));
    await tester.pump();

    // Erstes Wort („Heute") aus der Arbeit-Markierung entfernen → Lauf beginnt
    // danach bei „war".
    await _tapFirstWord(tester);
    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final stmts = repo.statementsFor('r1');
    expect(stmts, hasLength(1));
    expect(stmts.single.text, 'war ich im Büro.');
    expect(stmts.single.userConfirmed, isTrue);
  });

  testWidgets('Tag-× entfernt die Kategorie beim „Fertig" komplett',
      (tester) async {
    final repo = await _setup(tester);
    final arbeitId = repo.statementsFor('r1').single.categoryId;
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    await tester.tap(find.byKey(ValueKey('remove-tag-$arbeitId')));
    await tester.pump();
    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(repo.statementsFor('r1'), isEmpty);
  });

  testWidgets('„+ Kategorie" → Picker → neue Kategorie wird Pinsel',
      (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    await tester.tap(find.text('Kategorie')); // „+ Kategorie"-Chip
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350)); // Sheet einfahren
    expect(find.text('Kategorie hinzufügen'), findsOneWidget);

    await tester.tap(find.text('Gesundheit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350)); // Sheet schließt

    // Neue Kategorie ist als Tag da UND direkt Pinsel (Hinweis zeigt sie).
    expect(find.text('Gesundheit'), findsOneWidget);
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);
  });

  testWidgets('Bearbeiten: „+ Kategorie" außerhalb von „Bereinigt" springt '
      'dorthin (die neue Kategorie wird sofort Pinsel)', (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Aus dem Zusammenfassungs-Tab heraus eine Kategorie hinzufügen.
    await tester.tap(find.text('Zusammenfassung'));
    await tester.pump();
    expect(find.byKey(const ValueKey('word-mark-text')), findsNothing);

    await tester.tap(find.text('Kategorie')); // „+ Kategorie"-Chip
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Gesundheit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // → Bereinigt-Tab, damit der frische Pinsel auch benutzbar ist.
    expect(find.byKey(const ValueKey('word-mark-text')), findsOneWidget);
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);
  });

  testWidgets(
      'REGRESSION: Übermalen ÜBERSCHREIBT die alte Kategorie (eine Färbung pro '
      'Wort — vorher blieben beide Marks → überlappende Statements)',
      (tester) async {
    final repo = await _setup(tester);
    final arbeitId = repo.statementsFor('r1').single.categoryId;
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Gesundheit als neuen Tag holen (wird direkt Pinsel) …
    await tester.tap(find.text('Kategorie'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('Gesundheit').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // … und über das erste Wort („Heute", bisher Arbeit) malen.
    await _tapFirstWord(tester);
    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // „Heute" gehört jetzt NUR Gesundheit; Arbeit behält den Rest — keine
    // Überlappung, kein Wort doppelt.
    final stmts = repo.statementsFor('r1');
    expect(stmts, hasLength(2));
    final gesundheit = stmts.firstWhere((s) => s.categoryId != arbeitId);
    final arbeit = stmts.firstWhere((s) => s.categoryId == arbeitId);
    expect(gesundheit.text, 'Heute');
    expect(arbeit.text, 'war ich im Büro.');
  });

  testWidgets(
      '„Neu generieren" im Zusammenfassungs-Tab → Draft-Summary sichtbar, '
      '„Fertig" speichert sie am Eintrag', (tester) async {
    final repo = await _setup(tester);
    final arbeitId = repo.statementsFor('r1').single.categoryId;
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Regen-Button lebt jetzt IM Zusammenfassungs-Tab.
    await tester.tap(find.text('Zusammenfassung'));
    await tester.pump();
    await tester.tap(find.text('Neu generieren'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // Fake-Verdichtung = Satz ohne Endpunkt.
    expect(find.text('Heute war ich im Büro'), findsOneWidget);
    expect(find.text('Danach war ich noch joggen'), findsOneWidget);

    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final rec = (await repo.getRecording('r1')).value;
    expect(rec.summary, hasLength(2));
    // Satz 1 enthält das markierte Arbeit-Statement → Bullet trägt die Kategorie.
    expect(rec.summary[0].text, 'Heute war ich im Büro');
    expect(rec.summary[0].categoryId, arbeitId);
    expect(rec.summary[1].categoryId, isNull);
  });

  testWidgets('Zurück ohne „Fertig" verwirft auch die neu generierte Summary',
      (tester) async {
    final repo = await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();
    await tester.tap(find.text('Zusammenfassung'));
    await tester.pump();
    await tester.tap(find.text('Neu generieren'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.text('Journal'));
    await tester.pump();
    await tester.tap(find.text('Verwerfen'));
    await tester.pump();

    final rec = (await repo.getRecording('r1')).value;
    expect(rec.summary, isEmpty); // Original hatte keine Summary
  });

  // Die Kategorie-Auswahl wirkt nur im Bereinigt-Tab (dort wird markiert/
  // hervorgehoben) — deshalb ist sie an den Tab gekoppelt (Nutzerwunsch).
  testWidgets('Bearbeiten: Tag antippen außerhalb von „Bereinigt" springt dorthin',
      (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Auf den Roh-Tab wechseln — die Wort-Markier-Fläche ist dort nicht da.
    await tester.tap(find.text('Roh'));
    await tester.pump();
    expect(find.byKey(const ValueKey('word-mark-text')), findsNothing);

    // Tag antippen (Pinsel) → springt zurück auf „Bereinigt".
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    expect(find.byKey(const ValueKey('word-mark-text')), findsOneWidget);
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);
  });

  testWidgets('Bearbeiten: Tab-Wechsel weg von „Bereinigt" hebt die '
      'Kategorie-Auswahl auf', (tester) async {
    await _setup(tester);
    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // Pinsel aktiv (Hinweis zeigt die Wisch-Erklärung).
    await tester.tap(find.text('Arbeit'));
    await tester.pump();
    expect(find.textContaining('antippen oder wischen'), findsOneWidget);

    // Weg von „Bereinigt" → Auswahl aufgehoben (Hinweis wieder neutral).
    await tester.tap(find.text('Zusammenfassung'));
    await tester.pump();
    await tester.tap(find.text('Bereinigt'));
    await tester.pump();
    expect(find.textContaining('antippen oder wischen'), findsNothing);
    expect(find.textContaining('Tag antippen zum Markieren'), findsOneWidget);
  });

  // ── Notiz-Titel ────────────────────────────────────────────────────────────

  testWidgets('Titel wird im Detail-Kopf angezeigt (unbestätigt kursiv)',
      (tester) async {
    await _setup(tester, title: 'Büro und joggen');
    final text = tester.widget<Text>(find.text('Büro und joggen'));
    expect(text.style?.fontStyle, FontStyle.italic);
  });

  testWidgets('kein Titel-Text im Anzeige-Modus, wenn title leer', (tester) async {
    await _setup(tester); // ohne Titel
    // Die Datums-/Zeit-Zeile ist da, aber keine separate Titel-Zeile.
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('Tap auf den Titel → editieren → Commit setzt titleConfirmed '
      '(nicht mehr kursiv)', (tester) async {
    final repo = await _setup(tester, title: 'Alter Titel');

    await tester.tap(find.text('Alter Titel'));
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Neuer Titel');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final rec = (await repo.getRecording('r1')).value;
    expect(rec.title, 'Neuer Titel');
    expect(rec.titleConfirmed, isTrue);

    final text = tester.widget<Text>(find.text('Neuer Titel'));
    expect(text.style?.fontStyle, FontStyle.normal);
  });

  testWidgets('Bearbeiten-Modus: „Titel neu generieren" schreibt einen '
      'unbestätigten Vorschlag in den Draft, „Fertig" speichert', (tester) async {
    final repo = await _setup(tester,
        title: 'Alt', titleConfirmed: true,
        cleanup: FakeCleanupService(scriptedTitle: 'Frisch generiert'));

    await tester.tap(find.text('Bearbeiten'));
    await tester.pump();

    // ↻-Icon neben der Titel-Zeile (kein Label — per Tooltip/Semantics „Titel").
    await tester.tap(find.byIcon(Icons.refresh_rounded).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Frisch generiert'), findsOneWidget);

    await tester.tap(find.text('Fertig'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final rec = (await repo.getRecording('r1')).value;
    expect(rec.title, 'Frisch generiert');
    expect(rec.titleConfirmed, isFalse); // Regeneration = wieder Vorschlag
  });
}
