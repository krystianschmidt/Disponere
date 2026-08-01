// Pipeline-Korpus-Test: fährt die ECHTE JournalPipeline (mit Fakes für die
// Modelle) über realistische Randfall-Roh-Transkripte und prüft die
// Orchestrierungs-Invarianten, die die Happy-Path-Tests nicht abdecken:
//   - neutrale/leere Aufnahme → keine Kategorie, aber IMMER eine Zusammenfassung
//   - STT-Platzhalter/Abbrüche mitten drin → der klare Satz zählt trotzdem
//   - „Auf Kategorie beschränken" (Treffer + erzwungen)
//   - 1:1-Zuordnung Bullet ↔ Kategorie (Kern des Design-Prinzips: Bullet i trägt
//     die Kategorie/Farbe von Satz i)
//
// Der Cleanup/Classifier ist gefaked (deterministisch), aber die
// PIPELINE-LOGIK ist die echte — dieselbe, die am Gerät läuft. Nur die
// Modell-QUALITÄT (Qwen/e5) bleibt Gerät bzw. Ollama-Proxy.

import 'dart:io';

import 'package:disponere/pipeline/pipeline.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/test_data.dart';

JournalPipeline _pipeline(
  InMemoryJournalRepository repo,
  String raw, {
  List<int> taskIndices = const [],
}) => JournalPipeline(
  transcription: FakeTranscriptionService.single(raw),
  cleanup: FakeCleanupService(taskIndices: taskIndices),
  classifier: KeywordClassifier(),
  repository: repo,
);

void main() {
  group('JournalPipeline – Randfälle (Korpus)', () {
    for (final s in pipelineEdgeScenarios) {
      test('„${s.label}"', () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);

        final events = await _pipeline(repo, s.rawTranscript)
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
              restrictCategoryId: s.restrictCategory == null
                  ? null
                  : categoryIdByName(s.restrictCategory!),
            )
            .toList();

        // Invariante 1: immer ein fertiges Eintrag-Paket, Rohtranskript erhalten.
        expect(events.last, isA<PipelineDone>());
        expect(repo.recordings, hasLength(1));
        final rec = repo.recordings.single;
        expect(rec.status, ProcessingStatus.ready);
        expect(rec.rawTranscript, s.rawTranscript);
        expect(rec.cleanedText, isNotNull);

        // Invariante 2: es gibt IMMER eine Zusammenfassung (auch neutral-only).
        expect(
          rec.summary,
          isNotEmpty,
          reason: 'jede Aufnahme muss eine Zusammenfassung haben',
        );

        // Invariante 3: die eingeordneten Kategorien sind genau die erwarteten.
        final gotIds = repo.statements.map((s) => s.categoryId).toSet();
        final wantIds = s.expectCategories.map(categoryIdByName).toSet();
        expect(gotIds, wantIds, reason: 'falsche Kategorie-Zuordnung');

        // Neutral-only: kein Statement, aber Summary aus dem Text.
        if (s.expectCategories.isEmpty) {
          expect(repo.statements, isEmpty);
        }
      });
    }
  });

  group('JournalPipeline – langer Eintrag (viele Segmente)', () {
    test(
      '7 Themen → alle als Statements, Summary auf max. 5 begrenzt, Rohtext erhalten',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);

        await _pipeline(repo, longSpokenTranscript)
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        final rec = repo.recordings.single;
        expect(rec.status, ProcessingStatus.ready);
        // Ganzes Rohtranskript bleibt unversehrt (nichts geht über Segmente verloren).
        expect(rec.rawTranscript, longSpokenTranscript);

        // Alle sieben Aussagen wurden eingeordnet (keine verschluckt).
        final stmts = repo.statements;
        expect(stmts, hasLength(7));
        expect(
          stmts
              .map(
                (s) =>
                    testCategories.firstWhere((c) => c.id == s.categoryId).name,
              )
              .toSet(),
          {
            'Arbeit',
            'Familie',
            'Beziehungen',
            'Gesundheit',
            'Finanzen',
            'Alltag',
            'Gefühle',
          },
        );

        // Zusammenfassung ist auf max. 5 Bullets gedeckelt (nicht 7) …
        expect(rec.summary, hasLength(5));
        // … und jeder Bullet trägt eine echte, eingeordnete Kategorie.
        final keptCats = stmts.map((s) => s.categoryId).toSet();
        for (final b in rec.summary) {
          expect(b.categoryId, isNotNull);
          expect(keptCats, contains(b.categoryId));
        }
      },
    );
  });

  group('JournalPipeline – Aufgaben-Erkennung (Phase 2)', () {
    test(
      'To-do-Satz wird als Aufgabe gespeichert (wörtlich, mit Herkunft)',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw =
            'Ich war heute beim Arzt. '
            'Ich muss diese Woche noch die Stromrechnung zahlen.';

        await _pipeline(repo, raw, taskIndices: [1])
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        final tasks = await repo.watchTasks(userId: 'local').first;
        expect(tasks, hasLength(1));
        expect(
          tasks.single.text,
          'Ich muss diese Woche noch die Stromrechnung zahlen.',
        );
        expect(tasks.single.done, isFalse);
        expect(
          tasks.single.recordingId,
          repo.recordings.single.id,
          reason: 'Herkunft des Eintrags bleibt nachvollziehbar',
        );
      },
    );

    test('Eintrag ohne To-do-Satz erzeugt keine Aufgabe', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      const raw = 'Heute war im Büro viel Stress. Danach war ich joggen.';

      await _pipeline(repo, raw)
          .run(audioPath: 'x.wav', userId: 'local', categories: testCategories)
          .toList();

      expect(await repo.watchTasks(userId: 'local').first, isEmpty);
    });

    test(
      'To-do in Run-on-Klausel wird nach dem Klausel-Split erkannt',
      () async {
        // Gesprochene Realität: die Aufgabe hängt hinten an einem langen Satz.
        // Der Klausel-Split trennt sie ab → das (kleingeschriebene) Teil-Segment
        // muss trotzdem als Aufgabe erkannt werden.
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw =
            'Abends war ich noch eine große Runde joggen im Park, '
            'und ich muss unbedingt noch die Stromrechnung zahlen.';

        await _pipeline(repo, raw, taskIndices: [1])
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        final tasks = await repo.watchTasks(userId: 'local').first;
        expect(tasks, hasLength(1));
        expect(tasks.single.text, contains('Stromrechnung'));
      },
    );

    test('Tipp-Eingabe (runFromText) erzeugt ebenfalls Aufgaben', () async {
      // Der Handy-Testpfad ohne Mikro: getippter Text → Pipeline → Aufgabe.
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final pipeline = JournalPipeline(
        transcription: FakeTranscriptionService(
          failWith: 'STT darf nicht laufen',
        ),
        cleanup: FakeCleanupService(taskIndices: [1]),
        classifier: KeywordClassifier(),
        repository: repo,
      );

      await pipeline
          .runFromText(
            rawText:
                'Heute war viel los im Büro. '
                'Ich muss morgen noch die Stromrechnung zahlen.',
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      final tasks = await repo.watchTasks(userId: 'local').first;
      expect(tasks, hasLength(1));
      expect(
        tasks.single.text,
        'Ich muss morgen noch die Stromrechnung zahlen.',
      );
      expect(tasks.single.recordingId, repo.recordings.single.id);
    });

    test(
      'Negation und Vergangenheit erzeugen KEINE Aufgabe (Ende-zu-Ende)',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        const raw =
            'Ich musste heute lange arbeiten. '
            'Ich muss zum Glück nicht mehr so früh aufstehen. '
            'Ich habe auch nicht vergessen, die Blumen zu gießen.';

        await _pipeline(repo, raw)
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        expect(await repo.watchTasks(userId: 'local').first, isEmpty);
      },
    );
  });

  group('JournalPipeline – runFromText (Tipp-Eingabe)', () {
    test(
      'getippter Text durchläuft Stufe 2–4 wie eine Aufnahme (ohne STT)',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        final pipeline = JournalPipeline(
          // STT dürfte NIE aufgerufen werden — failWith würde es sofort verraten.
          transcription: FakeTranscriptionService(
            failWith: 'STT darf nicht laufen',
          ),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repository: repo,
        );

        final events = await pipeline
            .runFromText(
              rawText:
                  '  Heute war im Büro viel Stress. Danach war ich joggen.  ',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        expect(events.last, isA<PipelineDone>());
        final stages = events
            .whereType<PipelineStage>()
            .map((e) => e.stage)
            .toList();
        // Kein STT-Schritt — Stufe 1 entfällt bei Text-Eingabe.
        expect(stages, isNot(contains(ProcessingStatus.transcribing)));
        expect(
          stages,
          containsAllInOrder([
            ProcessingStatus.cleaning,
            ProcessingStatus.classifying,
            ProcessingStatus.summarizing,
          ]),
        );

        final rec = repo.recordings.single;
        expect(
          rec.rawTranscript,
          'Heute war im Büro viel Stress. Danach war ich joggen.',
        );
        expect(
          rec.audioPath ?? '',
          isEmpty,
          reason: 'kein Audio bei Tipp-Eingabe',
        );
        expect(rec.summary, isNotEmpty);
        expect(repo.statements.map((s) => s.categoryId).toSet(), {
          categoryIdByName('Arbeit'),
          categoryIdByName('Gesundheit'),
        });
      },
    );

    test('leerer Text → fataler Fehler, nichts gespeichert', () async {
      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final pipeline = JournalPipeline(
        transcription: FakeTranscriptionService.single('unbenutzt'),
        cleanup: FakeCleanupService(),
        classifier: KeywordClassifier(),
        repository: repo,
      );

      final events = await pipeline
          .runFromText(
            rawText: '   ',
            userId: 'local',
            categories: testCategories,
          )
          .toList();

      expect(events.whereType<PipelineDone>(), isEmpty);
      expect(
        events.whereType<PipelineError>().single.stage,
        ProcessingStatus.transcribing,
      );
      expect(repo.recordings, isEmpty);
    });
  });

  group('JournalPipeline – Audio-Hygiene (Klartext-Regel)', () {
    test(
      'löscht die WAV-Datei nach erfolgreicher Transkript-Persistierung',
      () async {
        // Harte Regel „niemals unverschlüsselt speichern": die temp-WAV muss weg,
        // sobald das Rohtranskript sicher in der (verschlüsselten) DB liegt.
        final tmp = File(
          '${Directory.systemTemp.path}/disponere_test_${DateTime.now().microsecondsSinceEpoch}.wav',
        );
        tmp.writeAsBytesSync(List.filled(64, 0));
        addTearDown(() {
          if (tmp.existsSync()) tmp.deleteSync();
        });

        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        final pipeline = JournalPipeline(
          transcription: FakeTranscriptionService.single(
            'Ich war heute joggen.',
          ),
          cleanup: FakeCleanupService(),
          classifier: KeywordClassifier(),
          repository: repo,
        );

        await pipeline
            .run(
              audioPath: tmp.path,
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        expect(
          tmp.existsSync(),
          isFalse,
          reason: 'Audio-Klartext darf nicht liegen bleiben',
        );
        expect(
          repo.recordings.single.audioPath,
          isEmpty,
          reason: 'audioPath wird nach dem Löschen geleert',
        );
        expect(repo.recordings.single.rawTranscript, 'Ich war heute joggen.');
      },
    );

    test('behält WAV und Anker bei Transkriptions-Fehler für Retry', () async {
      final tmp = File(
        '${Directory.systemTemp.path}/disponere_test_${DateTime.now().microsecondsSinceEpoch}.wav',
      );
      tmp.writeAsBytesSync(List.filled(64, 0));
      addTearDown(() {
        if (tmp.existsSync()) tmp.deleteSync();
      });

      final repo = InMemoryJournalRepository();
      addTearDown(repo.dispose);
      final pipeline = JournalPipeline(
        transcription: FakeTranscriptionService(failWith: 'STT kaputt'),
        cleanup: FakeCleanupService(),
        classifier: KeywordClassifier(),
        repository: repo,
      );

      await pipeline
          .run(audioPath: tmp.path, userId: 'local', categories: testCategories)
          .toList();

      expect(tmp.existsSync(), isTrue);
      expect(repo.recordings, hasLength(1));
      expect(repo.recordings.single.status, ProcessingStatus.transcribing);
      expect(repo.recordings.single.audioPath, tmp.path);
    });
  });

  group('JournalPipeline – 1:1 Bullet ↔ Kategorie', () {
    test(
      'jeder Summary-Bullet trägt die Kategorie seines Satzes, in Reihenfolge',
      () async {
        final repo = InMemoryJournalRepository();
        addTearDown(repo.dispose);
        // Zwei klar getrennte Themen (Arbeit, Familie), beide „meaty".
        const raw =
            'Also ähm heute war im Büro echt voll der Stress mit dem Projekt. '
            'Und danach hab ich lange mit meiner Mutter telefoniert.';

        await _pipeline(repo, raw)
            .run(
              audioPath: 'x.wav',
              userId: 'local',
              categories: testCategories,
            )
            .toList();

        final rec = repo.recordings.single;
        final kept = repo.statements.toList()
          ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

        // Gleiche Anzahl wie eingeordnete Sätze (beide meaty → keiner fällt raus).
        expect(rec.summary, hasLength(kept.length));
        expect(kept, hasLength(2));

        // Jeder Bullet hat eine Kategorie, und die Menge deckt sich exakt mit den
        // eingeordneten Statements (keine Kategorie geht verloren/verrutscht).
        final bulletCats = rec.summary.map((b) => b.categoryId).toList();
        expect(bulletCats, everyElement(isNotNull));
        expect(bulletCats.toSet(), kept.map((s) => s.categoryId).toSet());
        expect(bulletCats.toSet(), {
          categoryIdByName('Arbeit'),
          categoryIdByName('Familie'),
        });
      },
    );
  });
}
