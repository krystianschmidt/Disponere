import 'package:disponere/core/di/active_job_provider.dart';
import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/processing_status.dart';
import 'package:disponere/domain/models/recording.dart';
import 'package:disponere/features/bootstrap/bootstrap_screen.dart';
import 'package:disponere/features/capture/result_screen.dart';
import 'package:disponere/features/journal/detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

Recording _ready(String id) {
  final now = DateTime(2026, 8, 1, 12);
  return Recording(
    id: id,
    userId: 'local',
    createdAt: now,
    updatedAt: now,
    rawTranscript: 'Persistierter Testtext.',
    cleanedText: 'Persistierter Testtext.',
    status: ProcessingStatus.ready,
  );
}

void main() {
  testWidgets(
    'Result-Speichern räumt Job erst nach erfolgreichem done-Write ab',
    (tester) async {
      final failures = <String>{};
      final repo = InMemoryJournalRepository(failMethods: failures);
      addTearDown(repo.dispose);
      final recording = _ready('result-save');
      await repo.saveRecording(recording);
      failures.add('saveRecording');
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final jobId = container
          .read(activeJobProvider.notifier)
          .enqueueReadyForReview(recording);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: l10nApp(
            ResultScreen(
              jobId: jobId,
              recording: recording,
              statements: const [],
              categories: const [],
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Im Journal speichern'));
      await tester.pump();

      expect(find.byType(ResultScreen), findsOneWidget);
      expect(container.read(activeJobProvider), hasLength(1));
      expect(
        (await repo.getRecording(recording.id)).value.status,
        ProcessingStatus.ready,
      );
      expect(find.textContaining('fehlgeschlagen'), findsOneWidget);

      failures.clear();
      await tester.tap(find.text('Im Journal speichern'));
      await tester.pump();
      expect(container.read(activeJobProvider), isEmpty);
      expect(
        (await repo.getRecording(recording.id)).value.status,
        ProcessingStatus.done,
      );
    },
  );

  testWidgets(
    'Result-Verwerfen behält Screen und Job bei deleteRecording-Err',
    (tester) async {
      final failures = <String>{};
      final repo = InMemoryJournalRepository(failMethods: failures);
      addTearDown(repo.dispose);
      final recording = _ready('result-discard');
      await repo.saveRecording(recording);
      failures.add('deleteRecording');
      final container = ProviderContainer(
        overrides: [repositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final jobId = container
          .read(activeJobProvider.notifier)
          .enqueueReadyForReview(recording);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: l10nApp(
            ResultScreen(
              jobId: jobId,
              recording: recording,
              statements: const [],
              categories: const [],
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Verwerfen'));
      await tester.pump();
      await tester.tap(find.text('Verwerfen').last);
      await tester.pump();

      expect(find.byType(ResultScreen), findsOneWidget);
      expect(container.read(activeJobProvider), hasLength(1));
      expect((await repo.getRecording(recording.id)).isOk, isTrue);
      expect(find.textContaining('fehlgeschlagen'), findsOneWidget);
    },
  );

  testWidgets('Detail-Löschen bleibt bei deleteRecording-Err im Screen', (
    tester,
  ) async {
    final failures = <String>{};
    final repo = InMemoryJournalRepository(failMethods: failures);
    addTearDown(repo.dispose);
    final recording = _ready(
      'detail-delete',
    ).copyWith(status: ProcessingStatus.done);
    await repo.saveRecording(recording);
    failures.add('deleteRecording');
    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: l10nApp(const DetailScreen(recordingId: 'detail-delete')),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pump();
    await tester.tap(find.text('Löschen'));
    await tester.pump();

    expect(find.byType(DetailScreen), findsOneWidget);
    expect((await repo.getRecording(recording.id)).isOk, isTrue);
    expect(find.textContaining('fehlgeschlagen'), findsOneWidget);
  });

  test('Bootstrap stoppt bei Migrations-Err vor dem Seed', () async {
    final repo = InMemoryJournalRepository(failMethods: {'migrateLocalUserId'});
    addTearDown(repo.dispose);

    await expectLater(
      performRequiredBootstrapWrites(
        repository: repo,
        userId: 'user-new',
        seedLanguage: 'de',
      ),
      throwsA(isA<StateError>()),
    );
    expect(repo.callCount('migrateLocalUserId'), 1);
    expect(repo.callCount('seedDefaultCategories'), 0);
  });

  test('Bootstrap stoppt bei Seed-Err und ist nach Retry idempotent', () async {
    final failures = <String>{'seedDefaultCategories'};
    final repo = InMemoryJournalRepository(failMethods: failures);
    addTearDown(repo.dispose);

    await expectLater(
      performRequiredBootstrapWrites(
        repository: repo,
        userId: 'user-new',
        seedLanguage: 'de',
      ),
      throwsA(isA<StateError>()),
    );
    expect(repo.callCount('migrateLocalUserId'), 1);
    expect(repo.callCount('seedDefaultCategories'), 1);

    failures.clear();
    await performRequiredBootstrapWrites(
      repository: repo,
      userId: 'user-new',
      seedLanguage: 'de',
    );
    await performRequiredBootstrapWrites(
      repository: repo,
      userId: 'user-new',
      seedLanguage: 'de',
    );
    expect((await repo.getCategories(userId: 'user-new')).value, hasLength(7));
  });
}
