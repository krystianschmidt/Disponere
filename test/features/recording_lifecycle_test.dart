import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:disponere/core/di/providers.dart';
import 'package:disponere/core/widgets/pressable_scale.dart';
import 'package:disponere/features/capture/processing_screen.dart';
import 'package:disponere/features/capture/recording_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:record/record.dart';

import '../support/fakes.dart';
import '../support/in_memory_repository.dart';
import '../support/l10n_app.dart';

final class _FakeRecorder implements RecordingAudioRecorder {
  StreamController<Uint8List>? _audio;
  int startCalls = 0;
  int stopCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;
  int disposeCalls = 0;

  void addAudio(List<int> bytes) => _audio!.add(Uint8List.fromList(bytes));

  @override
  Future<bool> hasPermission() async => true;

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) async {
    startCalls++;
    _audio = StreamController<Uint8List>(sync: true, onCancel: () {});
    return _audio!.stream;
  }

  @override
  Future<String?> stop() async {
    stopCalls++;
    return null;
  }

  @override
  Future<void> pause() async => pauseCalls++;

  @override
  Future<void> resume() async => resumeCalls++;

  @override
  Future<void> dispose() async {
    disposeCalls++;
    final audio = _audio;
    if (audio != null && !audio.isClosed) await audio.close();
  }
}

List<File> _wavFiles(Directory directory) => directory
    .listSync()
    .whereType<File>()
    .where((file) => file.path.endsWith('.wav'))
    .toList();

Future<void> _pumpRecording(
  WidgetTester tester,
  _FakeRecorder recorder,
  Directory directory, {
  InMemoryJournalRepository? repository,
}) async {
  tester.view.physicalSize = const Size(1080, 1920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        transcriptionProvider.overrideWithValue(FakeTranscriptionService()),
        if (repository != null)
          repositoryProvider.overrideWithValue(repository),
      ],
      child: l10nApp(
        Builder(
          builder: (context) => Scaffold(
            body: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RecordingScreen(
                    recorder: recorder,
                    pendingAudioDirectory: () async => directory,
                  ),
                ),
              ),
              child: const Text('Aufnahme öffnen'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('Aufnahme öffnen'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 50));
  expect(recorder.startCalls, 1);
  expect(_wavFiles(directory), hasLength(1));
  expect(
    tester
        .widget<PressableScale>(find.byKey(const Key('recordingCancelButton')))
        .enabled,
    isTrue,
  );
}

void main() {
  late Directory directory;
  late _FakeRecorder recorder;

  setUp(() {
    directory = Directory.systemTemp.createTempSync(
      'disponere-recording-lifecycle-',
    );
    recorder = _FakeRecorder();
  });

  tearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  testWidgets('ungeplanter Dispose löscht die noch eigene WAV', (tester) async {
    await _pumpRecording(tester, recorder, directory);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));

    expect(_wavFiles(directory), isEmpty);
    expect(recorder.disposeCalls, 1);
  });

  testWidgets('Cancel ist idempotent und löscht die eigene WAV', (
    tester,
  ) async {
    await _pumpRecording(tester, recorder, directory);

    await tester.tap(find.byKey(const Key('recordingCancelButton')));
    for (var index = 0; index < 10; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(recorder.stopCalls, 2); // Teardown + dispose-Fallback
    expect(_wavFiles(directory), isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('System-Zurück räumt Recorder und WAV auf', (tester) async {
    await _pumpRecording(tester, recorder, directory);

    await tester.binding.handlePopRoute();
    for (var index = 0; index < 10; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(recorder.stopCalls, 2); // Teardown + dispose-Fallback
    expect(_wavFiles(directory), isEmpty);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'Sprachwechsel verwirft die alte WAV und startet genau eine neue',
    (tester) async {
      await _pumpRecording(tester, recorder, directory);
      final oldPath = _wavFiles(directory).single.path;

      await tester.tap(find.text('DE'));
      await tester.pump();
      await tester.tap(find.text('English'));
      await tester.pump();
      expect(find.text('Sprache wechseln?'), findsOneWidget);
      await tester.tap(find.text('Verwerfen'));
      for (var index = 0; index < 5; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(File(oldPath).existsSync(), isFalse);
      expect(_wavFiles(directory), hasLength(1));
      expect(recorder.startCalls, 2);
      expect(recorder.stopCalls, 1);
      expect(recorder.pauseCalls, 1);

      await tester.tap(find.byKey(const Key('recordingCancelButton')));
      for (var index = 0; index < 30; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    },
  );

  testWidgets(
    'Stop-Doppeltap übergibt genau einmal und Anchor-Err behält WAV',
    (tester) async {
      final repository = InMemoryJournalRepository(
        failMethods: {'saveRecording'},
      );
      addTearDown(repository.dispose);
      await _pumpRecording(tester, recorder, directory, repository: repository);
      recorder.addAudio(List<int>.filled(320, 1));
      await tester.pump();

      await tester.tap(find.byKey(const Key('recordingStopButton')));
      await tester.tap(find.byKey(const Key('recordingStopButton')));
      for (var index = 0; index < 30; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(ProcessingScreen), findsOneWidget);
      expect(find.text('Verarbeitung fehlgeschlagen'), findsOneWidget);
      expect(repository.callCount('saveRecording'), 1);
      expect(_wavFiles(directory), hasLength(1));

      await tester.tap(find.text('Zurück'));
      for (var index = 0; index < 10; index++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_wavFiles(directory), isEmpty);
      await tester.pump(const Duration(seconds: 1));
    },
  );
}
