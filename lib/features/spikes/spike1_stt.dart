import 'dart:io';
import 'package:disponere/core/theme/app_palette.dart';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../../core/theme/app_colors.dart';
import 'spike_widgets.dart';

// Offizielles Archiv — einzige Distributionsform laut GitHub-Release API
const _tarballUrl =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models'
    '/sherpa-onnx-whisper-tiny.tar.bz2';

// Mapping: Basename im tar-Archiv → Dateiname auf Disk
// (tar hat Präfixe wie ./ oder Unterverzeichnisse — Basename ist robuster)
const _archiveBasenames = {
  'tiny-encoder.int8.onnx': 'encoder.int8.onnx',
  'tiny-decoder.int8.onnx': 'decoder.int8.onnx',
  'tiny-tokens.txt': 'tokens.txt',  // im Archiv heißt die Datei tiny-tokens.txt
};

const _minFileSizes = {
  'encoder.int8.onnx': 5 * 1024 * 1024,
  'decoder.int8.onnx': 1 * 1024 * 1024,
  'tokens.txt': 1 * 1024,
};

enum _S1State { idle, downloading, extracting, ready, recording, transcribing, done, error }

// Top-level für compute() — läuft in separatem Isolate
// Gibt {'files': Map<String,Uint8List>, 'debug': List<String>} zurück
Map<String, dynamic> _decompressAndExtract(Uint8List tarBz2Bytes) {
  final tarBytes = BZip2Decoder().decodeBytes(tarBz2Bytes);
  final archive = TarDecoder().decodeBytes(tarBytes);

  // Erster Durchlauf: alle Datei-Inhalte nach Basename sammeln
  // Kein isFile-Check → erkennt auch Symlinks, deren Inhalt das Archiv enthält
  final contentByBasename = <String, Uint8List>{};
  final debugLines = <String>[];

  for (final entry in archive) {
    final basename = entry.name.replaceAll('\\', '/').split('/').last;
    final typeChar = entry.isSymbolicLink ? 'S' : (entry.isFile ? 'F' : '?');
    final rawDyn = entry.content;
    int size = 0;
    try { size = (rawDyn as List?)?.length ?? 0; } catch (_) {}
    debugLines.add('$typeChar  $basename  (${size}B)');

    if (basename.isEmpty || entry.name.endsWith('/')) continue;
    if (rawDyn == null) continue;
    final bytes = rawDyn is Uint8List
        ? rawDyn
        : Uint8List.fromList(rawDyn as List<int>);
    if (bytes.isEmpty) continue;
    contentByBasename[basename] = bytes;
  }

  // Zweiter Durchlauf: gewünschte Dateien aus Basename-Map holen
  final files = <String, Uint8List>{};
  for (final kv in _archiveBasenames.entries) {
    final content = contentByBasename[kv.key];
    if (content != null) files[kv.value] = content;
  }

  return {'files': files, 'debug': debugLines};
}

class Spike1SttScreen extends StatefulWidget {
  const Spike1SttScreen({super.key});

  @override
  State<Spike1SttScreen> createState() => _Spike1SttState();
}

class _Spike1SttState extends State<Spike1SttScreen> {
  _S1State _state = _S1State.idle;
  String _status = '';
  String _transcript = '';
  double _downloadProgress = 0;
  Duration? _transcribeDuration;
  String? _audioPath;
  List<String> _archiveDebug = [];
  late final AudioRecorder _recorder;

  @override
  void initState() {
    super.initState();
    _recorder = AudioRecorder();
    _checkModelExists();
  }

  @override
  void dispose() {
    _recorder.dispose();
    super.dispose();
  }

  Future<Directory> get _modelDir async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/spike1_model');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  bool _fileValid(String path, String name) {
    final f = File(path);
    if (!f.existsSync()) return false;
    return f.lengthSync() >= (_minFileSizes[name] ?? 0);
  }

  Future<void> _checkModelExists() async {
    final dir = await _modelDir;
    final allValid = _minFileSizes.keys
        .every((f) => _fileValid('${dir.path}/$f', f));
    if (allValid) {
      _setStateIfMounted(() {
        _state = _S1State.ready;
        _status = _modelSizes(dir.path);
      });
    }
  }

  String _modelSizes(String dirPath) => _minFileSizes.keys.map((f) {
        final file = File('$dirPath/$f');
        final kb = file.existsSync() ? (file.lengthSync() ~/ 1024) : 0;
        return '$f: $kb KB';
      }).join('\n');

  Future<void> _resetAndDownload() async {
    final dir = await _modelDir;
    for (final f in _minFileSizes.keys) {
      final file = File('${dir.path}/$f');
      if (file.existsSync()) file.deleteSync();
    }
    await _downloadAndExtract();
  }

  void _setStateIfMounted(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Future<void> _downloadAndExtract() async {
    _setStateIfMounted(() {
      _state = _S1State.downloading;
      _downloadProgress = 0;
      _status = 'Verbinde …';
    });

    final dir = await _modelDir;
    final tarball = File('${dir.path}/model.tar.bz2');

    try {
      // ── Download (streaming, kein Blockieren) ────────────────────────────
      final client = HttpClient();
      final req = await client.getUrl(Uri.parse(_tarballUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'disponere/0.1');
      final res = await req.close();
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }

      final total = res.contentLength;
      var received = 0;
      final sink = tarball.openWrite();
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          _setStateIfMounted(() {
            _downloadProgress = received / total;
            _status = '${(received / 1024 / 1024).toStringAsFixed(1)} / '
                '${(total / 1024 / 1024).toStringAsFixed(1)} MB';
          });
        }
      }
      await sink.close();
      client.close();

      // ── Entpacken in eigenem Isolate (verhindert UI-Freeze) ──────────────
      _setStateIfMounted(() {
        _state = _S1State.extracting;
        _status = 'Entpacke Archiv … (kann etwas dauern)';
      });

      final tarballBytes = await tarball.readAsBytes();
      // compute() läuft in separatem Dart-Isolate → Main-Thread bleibt frei
      final resultMap = await compute(_decompressAndExtract, tarballBytes);
      final extracted = resultMap['files'] as Map<String, Uint8List>;
      final debugLines = (resultMap['debug'] as List).cast<String>();
      _setStateIfMounted(() => _archiveDebug = debugLines);

      if (extracted.isEmpty) {
        throw Exception(
            'Keine Modelldateien im Archiv gefunden.\n'
            'Einträge:\n${debugLines.take(15).join('\n')}');
      }

      // Dateien auf Disk schreiben (IO, aber schnell)
      for (final entry in extracted.entries) {
        final outFile = File('${dir.path}/${entry.key}');
        await outFile.writeAsBytes(entry.value);
        _setStateIfMounted(() =>
            _status = '${entry.key} ✓ (${entry.value.length ~/ 1024} KB)');
      }

      if (tarball.existsSync()) tarball.deleteSync();

      // ── Validieren ────────────────────────────────────────────────────────
      for (final f in _minFileSizes.keys) {
        if (!_fileValid('${dir.path}/$f', f)) {
          throw Exception('$f fehlt oder zu klein nach Extraktion');
        }
      }

      _setStateIfMounted(() {
        _state = _S1State.ready;
        _status = _modelSizes(dir.path);
      });
    } catch (e) {
      if (tarball.existsSync()) tarball.deleteSync();
      _setStateIfMounted(() {
        _state = _S1State.error;
        _status = 'Fehler: $e';
      });
    }
  }

  Future<void> _startRecording() async {
    if (!await _recorder.hasPermission()) {
      setState(() { _state = _S1State.error; _status = 'Mikrofon-Berechtigung fehlt.'; });
      return;
    }
    final docs = await getApplicationDocumentsDirectory();
    _audioPath = '${docs.path}/spike1_rec.wav';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1),
      path: _audioPath!,
    );
    setState(() { _state = _S1State.recording; _status = 'Sprich jetzt auf Deutsch …'; _transcript = ''; });
  }

  Future<void> _stopAndTranscribe() async {
    await _recorder.stop();
    setState(() { _state = _S1State.transcribing; _status = 'Transkribiere …'; });
    final start = DateTime.now();
    try {
      final dir = await _modelDir;
      for (final f in _minFileSizes.keys) {
        if (!_fileValid('${dir.path}/$f', f)) {
          throw Exception('$f ungültig — bitte Modell zurücksetzen');
        }
      }
      final text = await _transcribe(dir.path);
      final elapsed = DateTime.now().difference(start);
      setState(() {
        _state = _S1State.done;
        _transcript = text;
        _transcribeDuration = elapsed;
        _status = 'Fertig in ${elapsed.inMilliseconds} ms';
      });
    } catch (e) {
      setState(() { _state = _S1State.error; _status = 'Fehler: $e'; });
    }
  }

  Future<String> _transcribe(String modelDir) async {
    final config = sherpa.OfflineRecognizerConfig(
      feat: sherpa.FeatureConfig(sampleRate: 16000, featureDim: 80),
      model: sherpa.OfflineModelConfig(
        whisper: sherpa.OfflineWhisperModelConfig(
          encoder: '$modelDir/encoder.int8.onnx',
          decoder: '$modelDir/decoder.int8.onnx',
          language: 'de',
          task: 'transcribe',
        ),
        tokens: '$modelDir/tokens.txt',
        modelType: 'whisper',
        numThreads: 2,
      ),
    );
    final recognizer = sherpa.OfflineRecognizer(config);
    final stream = recognizer.createStream();

    final bytes = await File(_audioPath!).readAsBytes();
    final pcm = bytes.sublist(44); // WAV-Header überspringen
    final samples = Float32List(pcm.length ~/ 2);
    for (var i = 0; i < samples.length; i++) {
      final s16 = (pcm[i * 2 + 1] << 8) | pcm[i * 2];
      samples[i] = (s16 > 32767 ? s16 - 65536 : s16) / 32768.0;
    }

    stream.acceptWaveform(samples: samples, sampleRate: 16000);
    recognizer.decode(stream);
    final text = recognizer.getResult(stream).text.trim();
    stream.free();
    recognizer.free();
    return text;
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SpikeHeader(
            title: 'Spike 1 — Speech-to-Text',
            subtitle: 'sherpa_onnx · Whisper tiny · ~50 MB',
          ),
          const SizedBox(height: 20),
          _ModelCard(
            state: _state,
            progress: _downloadProgress,
            status: _status,
            onDownload: _downloadAndExtract,
            onReset: _resetAndDownload,
          ),
          if (_state == _S1State.error) ...[
            const SizedBox(height: 16),
            SpikeStatusBox(text: _status),
            if (_archiveDebug.isNotEmpty) ...[
              const SizedBox(height: 8),
              SpikeStatusBox(
                text: 'Archiv-Einträge:\n${_archiveDebug.take(20).join('\n')}',
              ),
            ],
            const SizedBox(height: 12),
            SpikeDangerButton(
              label: 'Zurücksetzen & neu laden',
              icon: Icons.refresh_rounded,
              onTap: _resetAndDownload,
            ),
          ],
          if (_state == _S1State.ready || _state == _S1State.recording ||
              _state == _S1State.transcribing || _state == _S1State.done) ...[
            const SizedBox(height: 20),
            _RecordCard(state: _state, onStart: _startRecording, onStop: _stopAndTranscribe),
          ],
          if (_state == _S1State.done) ...[
            const SizedBox(height: 20),
            _ResultCard(transcript: _transcript, duration: _transcribeDuration),
            const SizedBox(height: 20),
            _ChecklistCard(),
          ],
        ],
      ),
    );
  }
}

// ── Shared sub-widgets ──────────────────────────────────────────────────────

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.state, required this.progress, required this.status,
    required this.onDownload, required this.onReset,
  });
  final _S1State state;
  final double progress;
  final String status;
  final VoidCallback onDownload;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final isReady = state == _S1State.ready || state == _S1State.recording ||
        state == _S1State.transcribing || state == _S1State.done;
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(isReady ? Icons.check_circle_rounded : Icons.download_rounded,
              size: 18, color: isReady ? AppColors.offlineGreen : context.colors.accent),
          const SizedBox(width: 8),
          Text(isReady ? 'Modell bereit' : 'Modell herunterladen',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text)),
          if (isReady) ...[
            const Spacer(),
            GestureDetector(
              onTap: onReset,
              child: Text('zurücksetzen',
                  style: TextStyle(fontSize: 11, color: context.colors.textDim,
                      decoration: TextDecoration.underline)),
            ),
          ],
        ]),
        const SizedBox(height: 4),
        Text('Quelle: github.com/k2-fsa/sherpa-onnx · Release asr-models',
            style: TextStyle(fontSize: 11, color: context.colors.textDim)),
        if (state == _S1State.downloading) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
                value: progress > 0 ? progress : null,
                backgroundColor: context.colors.border, color: context.colors.accent, minHeight: 6),
          ),
          const SizedBox(height: 6),
          Text(status, style: TextStyle(fontSize: 11, color: context.colors.textMut)),
        ],
        if (state == _S1State.extracting) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(backgroundColor: context.colors.border, color: context.colors.accent),
          const SizedBox(height: 6),
          Text(status, style: TextStyle(fontSize: 11, color: context.colors.textMut)),
        ],
        if (isReady && status.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(status, style: TextStyle(fontSize: 10, color: context.colors.textDim, fontFamily: 'monospace')),
        ],
        if (state == _S1State.idle) ...[
          const SizedBox(height: 14),
          SpikePrimaryButton(label: 'Herunterladen (~50 MB)', onTap: onDownload),
        ],
      ]),
    );
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.state, required this.onStart, required this.onStop});
  final _S1State state;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Aufnahme',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text)),
        const SizedBox(height: 6),
        Text('Auf Deutsch sprechen. Normales Tempo, Alltagssätze.',
            style: TextStyle(fontSize: 13, height: 1.5, color: context.colors.textMut)),
        const SizedBox(height: 14),
        if (state == _S1State.ready)
          SpikePrimaryButton(label: 'Aufnahme starten', icon: Icons.mic_rounded, onTap: onStart),
        if (state == _S1State.recording)
          SpikeDangerButton(label: 'Stoppen & Transkribieren', icon: Icons.stop_rounded, onTap: onStop),
        if (state == _S1State.transcribing)
          Row(children: [
            SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: context.colors.accent)),
            const SizedBox(width: 12),
            Text('Transkribiere …', style: TextStyle(fontSize: 14, color: context.colors.textMut)),
          ]),
      ]),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.transcript, required this.duration});
  final String transcript;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Transkript',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text)),
          const Spacer(),
          if (duration != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.colors.greenSurf, border: Border.all(color: context.colors.greenBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('${duration!.inMilliseconds} ms',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                      color: AppColors.offlineGreen)),
            ),
        ]),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.colors.inset, border: Border.all(color: context.colors.border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: SelectableText(
            transcript.isEmpty ? '(kein Text erkannt)' : transcript,
            style: TextStyle(fontSize: 15, height: 1.6,
              color: transcript.isEmpty ? context.colors.textFaint : context.colors.textSoft,
              fontStyle: transcript.isEmpty ? FontStyle.italic : FontStyle.normal),
          ),
        ),
      ]),
    );
  }
}

class _ChecklistCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Was notieren?',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: context.colors.text)),
        const SizedBox(height: 12),
        ...[
          'Text lesbar und sinnvoll?',
          'Wörter falsch (grob schätzen)?',
          'Latenz: < 5 Sek / 5–15 Sek / > 15 Sek?',
          'Gerät wird warm?',
          'App flüssig während Transkription?',
        ].map((t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('□  ', style: TextStyle(color: context.colors.textDim, fontSize: 14)),
            Expanded(child: Text(t,
                style: TextStyle(fontSize: 13, height: 1.4, color: context.colors.text2))),
          ]),
        )),
      ]),
    );
  }
}
