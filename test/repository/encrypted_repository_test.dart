// AP-2 — Tests für die E2EE-Grenze (EncryptedJournalRepository), host-lauffähig
// über das In-Memory-Repo + einen reversiblen Fake-Cipher (echte libsodium-Krypto
// ist in AP-1 am Gerät verifiziert). Geprüft wird die VERDRAHTUNG:
// - Inhalt liegt „at rest" (im inneren Repo) als Chiffrat, nie als Klartext,
// - Lesen entschlüsselt zurück (Round-trip),
// - Metadaten (user_id-Filter, category_id-Aggregation) bleiben unberührt/nutzbar,
// - Alt-Klartext (ohne Schema-Präfix) wird tolerant durchgereicht (Migrationspfad),
// - Kategorien: name + subcategories verschlüsselt, description bewusst Klartext (S-2).

import 'package:disponere/core/result.dart';
import 'package:disponere/data/repository/encrypted_journal_repository.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/domain/models/statement.dart';
import 'package:disponere/domain/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_content_cipher.dart';
import '../support/in_memory_repository.dart';

const _scheme = 'enc:v1:';

Recording _rec(
  String id, {
  String user = 'u1',
  String raw = 'Büro Stress heute',
  String? cleaned = 'Heute war Stress im Büro.',
  String? title = 'Stress im Büro',
  bool titleConfirmed = false,
}) => Recording(
  id: id,
  userId: user,
  createdAt: DateTime(2026, 7, 14, 9),
  updatedAt: DateTime(2026, 7, 14, 9),
  rawTranscript: raw,
  cleanedText: cleaned,
  summary: const [SummaryBullet(text: 'Stress im Büro', categoryId: 'c1')],
  status: ProcessingStatus.done,
  title: title,
  titleConfirmed: titleConfirmed,
);

Statement _stmt(
  String id,
  String recId, {
  String user = 'u1',
  String text = 'im Büro',
  String cat = 'c1',
}) => Statement(
  id: id,
  recordingId: recId,
  userId: user,
  text: text,
  categoryId: cat,
  confidence: 0.4,
  userConfirmed: false,
  orderIndex: 0,
  createdAt: DateTime(2026, 7, 14, 9),
  updatedAt: DateTime(2026, 7, 14, 9),
);

void main() {
  late InMemoryJournalRepository inner;
  late EncryptedJournalRepository repo;
  // Derselbe Cipher, den das Repo benutzt — nötig, um einen teilmigrierten
  // Bestand realistisch nachzustellen.
  late FakeContentCipher cipher;

  setUp(() {
    inner = InMemoryJournalRepository();
    cipher = FakeContentCipher();
    repo = EncryptedJournalRepository(inner, cipher);
  });
  tearDown(() => inner.dispose());

  test(
    'Recording: Inhalt at-rest verschlüsselt, Lesen entschlüsselt (Round-trip)',
    () async {
      await repo.saveRecording(_rec('r1'));

      // At rest (inneres Repo) = Chiffrat mit Schema-Präfix, KEIN Klartext.
      final stored = inner.recordings.single;
      expect(stored.rawTranscript, startsWith(_scheme));
      expect(stored.rawTranscript, isNot(contains('Büro')));
      expect(stored.cleanedText, startsWith(_scheme));
      expect(stored.summary.single.text, startsWith(_scheme));
      // Titel ist inhaltstragend → auch verschlüsselt; titleConfirmed Klartext.
      expect(stored.title, startsWith(_scheme));
      expect(stored.title, isNot(contains('Büro')));
      expect(stored.titleConfirmed, isFalse);
      // Metadaten bleiben Klartext.
      expect(stored.userId, 'u1');
      expect(stored.summary.single.categoryId, 'c1');
      expect(stored.status, ProcessingStatus.done);

      // Lesen über den Decorator → Klartext zurück.
      final read = (await repo.getRecording('r1')).value;
      expect(read.rawTranscript, 'Büro Stress heute');
      expect(read.cleanedText, 'Heute war Stress im Büro.');
      expect(read.title, 'Stress im Büro');
      expect(read.summary.single.text, 'Stress im Büro');
      expect(read.summary.single.categoryId, 'c1');
    },
  );

  test('null cleanedText bleibt null (kein leeres Chiffrat)', () async {
    await repo.saveRecording(_rec('r1', cleaned: null));
    expect(inner.recordings.single.cleanedText, isNull);
    expect((await repo.getRecording('r1')).value.cleanedText, isNull);
  });

  test(
    'Statement: text at-rest verschlüsselt, category_id bleibt Klartext',
    () async {
      await repo.saveStatement(_stmt('s1', 'r1'));
      final stored = inner.statements.single;
      expect(stored.text, startsWith(_scheme));
      expect(stored.categoryId, 'c1'); // Metadatum, unverschlüsselt

      final read = (await repo.getStatementsForRecording('r1')).value.single;
      expect(read.text, 'im Büro');
      expect(read.categoryId, 'c1');
    },
  );

  test('Task: text at-rest verschlüsselt, watchTasks entschlüsselt', () async {
    await repo.saveTask(
      Task(
        id: 't1',
        userId: 'u1',
        text: 'Stromrechnung bezahlen',
        done: false,
        categoryId: 'c1',
        createdAt: DateTime(2026, 7, 14),
        updatedAt: DateTime(2026, 7, 14),
      ),
    );
    expect(inner.tasks.single.text, startsWith(_scheme));

    final read = await repo.watchTasks(userId: 'u1').first;
    expect(read.single.text, 'Stromrechnung bezahlen');
    expect(read.single.categoryId, 'c1');
  });

  test(
    'watchJournalEntries: Recording entschlüsselt, Kategorie-Aggregation intakt',
    () async {
      await repo.saveRecording(_rec('r1'));
      await repo.saveStatement(_stmt('s1', 'r1', cat: 'c1'));
      await repo.saveStatement(_stmt('s2', 'r1', text: 'Meeting', cat: 'c2'));

      final entry = (await repo.watchJournalEntries(userId: 'u1').first).single;
      expect(entry.recording.rawTranscript, 'Büro Stress heute');
      // category_id ist Klartext → Aggregation über die Metadaten funktioniert.
      expect(entry.categoryIds.toSet(), {'c1', 'c2'});
    },
  );

  test('user_id-Filter (Metadatum) funktioniert durch den Decorator', () async {
    await repo.saveRecording(_rec('r1', user: 'u1'));
    await repo.saveRecording(_rec('r2', user: 'u2'));
    final onlyU1 = await repo.watchRecordings(userId: 'u1').first;
    expect(onlyU1.map((r) => r.id), ['r1']);
    expect(onlyU1.single.rawTranscript, 'Büro Stress heute'); // entschlüsselt
  });

  test(
    'Alt-Klartext (ohne Präfix) wird tolerant durchgereicht (Migrationspfad)',
    () async {
      // Direkt ins innere Repo geschrieben = Klartext OHNE Schema-Präfix.
      await inner.saveRecording(_rec('r-old', raw: 'alter Klartext'));
      final read = (await repo.getRecording('r-old')).value;
      expect(
        read.rawTranscript,
        'alter Klartext',
      ); // unverändert, kein Krypto-Fehler
    },
  );

  test(
    'applyEntryEdit: neue Statements/Tasks at-rest verschlüsselt, atomar',
    () async {
      // Ausgangsstand: ein Recording + Alt-Statement + Alt-Task im inneren Repo.
      await repo.saveRecording(_rec('r1'));
      await repo.saveStatement(_stmt('s-old', 'r1', text: 'alt', cat: 'c1'));
      await repo.saveTask(
        Task(
          id: 't-old',
          userId: 'u1',
          text: 'alte Aufgabe',
          done: false,
          recordingId: 'r1',
          categoryId: 'c1',
          createdAt: DateTime(2026, 7, 14),
          updatedAt: DateTime(2026, 7, 14),
        ),
      );

      await repo.applyEntryEdit(
        recordingId: 'r1',
        statements: [_stmt('s-new', 'r1', text: 'neu bearbeitet', cat: 'c2')],
        newTasks: [
          Task(
            id: 't-new',
            userId: 'u1',
            text: 'neue Aufgabe',
            done: false,
            recordingId: 'r1',
            categoryId: 'c2',
            sourceText: 'neu bearbeitet',
            createdAt: DateTime(2026, 7, 14),
            updatedAt: DateTime(2026, 7, 14),
          ),
        ],
        removedTaskIds: ['t-old'],
      );

      // At rest: neuer Statement-Text ist Chiffrat, Kategorie bleibt Klartext.
      final storedStmt = inner.statements.single; // Altes ersetzt (delete-all)
      expect(storedStmt.id, 's-new');
      expect(storedStmt.text, startsWith(_scheme));
      expect(storedStmt.text, isNot(contains('bearbeitet')));
      expect(storedStmt.categoryId, 'c2');

      // Alt-Task entfernt, neuer Task at-rest verschlüsselt.
      expect(inner.tasks.map((t) => t.id), ['t-new']);
      expect(inner.tasks.single.text, startsWith(_scheme));
      expect(inner.tasks.single.text, isNot(contains('Aufgabe')));

      // Lesen über den Decorator → alles wieder Klartext.
      final readStmt = (await repo.getStatementsForRecording(
        'r1',
      )).value.single;
      expect(readStmt.text, 'neu bearbeitet');
      final readTask = await repo.watchTasks(userId: 'u1').first;
      expect(readTask.single.text, 'neue Aufgabe');
      expect(readTask.single.categoryId, 'c2');
    },
  );

  test('completeProcessing verschlüsselt das gesamte atomare Paket', () async {
    await repo.saveRecording(_rec('r1', raw: 'früher Anker'));

    final result = await repo.completeProcessing(
      recording: _rec('r1', raw: 'Rohtext').copyWith(
        cleanedText: 'Bereinigter Text',
        status: ProcessingStatus.ready,
      ),
      statements: [_stmt('s-new', 'r1', text: 'Sensible Aussage', cat: 'c2')],
    );

    expect(result.isOk, isTrue);
    expect(inner.callCount('completeProcessing'), 1);
    final storedRecording = (await inner.getRecording('r1')).value;
    expect(storedRecording.rawTranscript, startsWith(_scheme));
    expect(storedRecording.cleanedText, startsWith(_scheme));
    final storedStatement = inner.statementsFor('r1').single;
    expect(storedStatement.text, startsWith(_scheme));
    expect(storedStatement.text, isNot(contains('Sensible')));

    final clearRecording = (await repo.getRecording('r1')).value;
    expect(clearRecording.rawTranscript, 'Rohtext');
    expect(clearRecording.cleanedText, 'Bereinigter Text');
    expect(
      (await repo.getStatementsForRecording('r1')).value.single.text,
      'Sensible Aussage',
    );
  });

  // ── Kategorien (Gate S-2) ──────────────────────────────────────────────────
  // Bis `.89` stand hier „Kategorien bleiben Klartext". Der Test prüfte das
  // allerdings NIE: seine At-rest-Zusicherung war `expect(..., completes)` —
  // wahr, solange der Aufruf überhaupt zurückkehrt. Er wäre auch grün geblieben,
  // nachdem die Verschlüsselung eingebaut war. Die Tests unten prüfen jetzt das
  // innere Repo direkt, also den Zustand, den ein Server tatsächlich sähe.

  test(
    'Kategorie: name + subcategories at-rest verschlüsselt, description NICHT',
    () async {
      await repo.saveCategory(
        Category(
          id: 'k1',
          userId: 'u1',
          name: 'Therapie',
          colorValue: 0xFF00FF00,
          description: '',
          sortOrder: 9,
          subcategories: const ['Sitzungen'],
        ),
      );

      final stored = (await inner.getCategories(userId: 'u1')).value.single;
      expect(stored.name, startsWith(_scheme));
      expect(stored.name, isNot(contains('Therapie')));
      expect(stored.subcategories.single, startsWith(_scheme));
      expect(stored.subcategories.single, isNot(contains('Sitzungen')));
      // Anzeige-/Config-Metadaten bleiben unangetastet.
      expect(stored.colorValue, 0xFF00FF00);
      expect(stored.sortOrder, 9);
      expect(stored.description, '');
    },
  );

  test('Kategorie: Round-trip liefert Klartext zurück', () async {
    await repo.saveCategory(
      Category(
        id: 'k1',
        userId: 'u1',
        name: 'Scheidung',
        colorValue: 1,
        description: '',
        sortOrder: 0,
        subcategories: const ['Anwalt', 'Termine'],
      ),
    );

    final read = (await repo.getCategories(userId: 'u1')).value.single;
    expect(read.name, 'Scheidung');
    expect(read.subcategories, ['Anwalt', 'Termine']);
  });

  test(
    'gleiche Namen → VERSCHIEDENES Chiffrat (frische Nonce), beide lesbar',
    () async {
      await repo.saveCategory(
        Category(
          id: 'k1',
          userId: 'u1',
          name: 'Gesundheit',
          colorValue: 1,
          description: '',
          sortOrder: 0,
        ),
      );
      await repo.saveCategory(
        Category(
          id: 'k2',
          userId: 'u1',
          name: 'Gesundheit',
          colorValue: 2,
          description: '',
          sortOrder: 1,
        ),
      );

      final stored = (await inner.getCategories(userId: 'u1')).value;
      // Deterministische Chiffrierung würde hier Gleichheit verraten („diese beiden
      // heißen gleich") — genau das soll nicht passieren.
      expect(stored[0].name, isNot(stored[1].name));

      final read = (await repo.getCategories(userId: 'u1')).value;
      expect(read.map((c) => c.name), ['Gesundheit', 'Gesundheit']);
    },
  );

  test(
    'Seeding schreibt Namen als Chiffrat, description bleibt lesbar',
    () async {
      await repo.seedDefaultCategories('u1');

      final stored = (await inner.getCategories(userId: 'u1')).value;
      expect(stored, isNotEmpty);
      for (final c in stored) {
        expect(
          c.name,
          startsWith(_scheme),
          reason: 'Default-Namen dürfen nicht unterhalb der Grenze entstehen',
        );
      }
      expect(stored.any((c) => c.name.contains('Arbeit')), isFalse);
      // Der Classifier-Prototyp bleibt Klartext — sonst bräche der Refresh-Vergleich.
      expect(stored.first.description, isNotEmpty);
      expect(stored.first.description, isNot(startsWith(_scheme)));

      // Und von außen liest es sich normal.
      final read = (await repo.getCategories(userId: 'u1')).value;
      expect(read.any((c) => c.name == 'Arbeit'), isTrue);
    },
  );

  test(
    'Seeding bleibt seed-once und idempotent (durch den Decorator)',
    () async {
      await repo.seedDefaultCategories('u1');
      final afterFirst = (await repo.getCategories(userId: 'u1')).value;

      // Nutzer benennt um …
      final arbeit = afterFirst.firstWhere((c) => c.name == 'Arbeit');
      await repo.saveCategory(arbeit.copyWith(name: 'Job'));

      // … zweiter Start darf weder doppeln noch überschreiben.
      await repo.seedDefaultCategories('u1');
      final afterSecond = (await repo.getCategories(userId: 'u1')).value;

      expect(afterSecond.length, afterFirst.length);
      expect(afterSecond.any((c) => c.name == 'Job'), isTrue);
      expect(afterSecond.any((c) => c.name == 'Arbeit'), isFalse);
    },
  );

  test(
    'Alt-Klartext-Kategorie wird tolerant gelesen (Bestand ohne Präfix)',
    () async {
      // Direkt ins innere Repo = wie eine Zeile von vor der Umstellung.
      await inner.saveCategory(
        Category(
          id: 'alt',
          userId: 'u1',
          name: 'Finanzen',
          colorValue: 1,
          description: '',
          sortOrder: 0,
          subcategories: const ['Miete'],
        ),
      );

      final read = (await repo.getCategories(userId: 'u1')).value.single;
      expect(read.name, 'Finanzen');
      expect(read.subcategories, ['Miete']);
    },
  );

  test(
    'Name, der wörtlich mit `enc:v1:` beginnt, macht die Liste nicht kaputt',
    () async {
      // Ein Kategorie-Name ist frei tippbar — das Präfix ist eine Heuristik, kein
      // Beweis. Ohne Rückfall auf den Rohwert wäre die Liste hier unlesbar.
      await inner.saveCategory(
        Category(
          id: 'boes',
          userId: 'u1',
          name: '${_scheme}kein-echtes-chiffrat',
          colorValue: 1,
          description: '',
          sortOrder: 0,
        ),
      );

      final res = await repo.getCategories(userId: 'u1');
      expect(res.isOk, isTrue);
      expect(res.value.single.name, '${_scheme}kein-echtes-chiffrat');
    },
  );

  test(
    'Migration: Bestand → Chiffrat, Werte gleich, zweiter Lauf ist No-op',
    () async {
      await inner.saveCategory(
        Category(
          id: 'a',
          userId: 'u1',
          name: 'Therapie',
          colorValue: 1,
          description: 'proto',
          sortOrder: 0,
          subcategories: const ['Sitzungen'],
        ),
      );
      await inner.saveCategory(
        Category(
          id: 'b',
          userId: 'u1',
          name: 'Alltag',
          colorValue: 2,
          description: '',
          sortOrder: 1,
        ),
      );

      final first = await repo.migrateCategoriesToCiphertext(userId: 'u1');
      expect(first.value, 2);

      final stored = (await inner.getCategories(userId: 'u1')).value;
      for (final c in stored) {
        expect(c.name, startsWith(_scheme));
      }
      expect(
        stored.firstWhere((c) => c.id == 'a').subcategories.single,
        startsWith(_scheme),
      );
      // description war und bleibt Klartext.
      expect(stored.firstWhere((c) => c.id == 'a').description, 'proto');

      // Klartext-Sicht unverändert.
      final read = (await repo.getCategories(userId: 'u1')).value;
      expect(read.map((c) => c.name).toSet(), {'Therapie', 'Alltag'});

      // Zweiter Lauf: nichts mehr zu tun, nichts doppelt verschlüsselt.
      final second = await repo.migrateCategoriesToCiphertext(userId: 'u1');
      expect(second.value, 0);
      final again = (await repo.getCategories(userId: 'u1')).value;
      expect(again.map((c) => c.name).toSet(), {'Therapie', 'Alltag'});
    },
  );

  test(
    'Migration: teilmigrierte Zeile wird nicht doppelt verschlüsselt',
    () async {
      // Abbruch mitten in der Migration: Name schon chiffriert, Unterkategorie nicht.
      await inner.saveCategory(
        Category(
          id: 'halb',
          userId: 'u1',
          name: '$_scheme${cipher.encrypt('Therapie')}',
          colorValue: 1,
          description: '',
          sortOrder: 0,
          subcategories: const ['Sitzungen'],
        ),
      );

      final res = await repo.migrateCategoriesToCiphertext(userId: 'u1');
      expect(res.value, 1);

      final read = (await repo.getCategories(userId: 'u1')).value.single;
      expect(read.name, 'Therapie', reason: 'nicht doppelt chiffriert');
      expect(read.subcategories, ['Sitzungen']);
    },
  );
}
