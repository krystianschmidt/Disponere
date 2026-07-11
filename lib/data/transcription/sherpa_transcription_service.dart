import 'dart:io';
import 'dart:isolate';

import 'package:disponere/core/audio/pcm_utils.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/services/transcription_service.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

// Whisper-small via sherpa_onnx — Einzeldateien direkt von HuggingFace gestreamt
// (NICHT das tar.bz2: dessen In-Memory-Dekompression von ~358 MB sprengt den RAM
// → OOM). Streaming auf Platte ist speichersicher für jede Modellgröße.
// Quelle-Spiegel: csukuangfj/sherpa-onnx-whisper-small (k2-fsa), kein Token.
const _hfBase =
    'https://huggingface.co/csukuangfj/sherpa-onnx-whisper-small/resolve/main';

// Remote-Dateiname (HF) → lokaler Dateiname
const _remoteFiles = {
  'small-encoder.int8.onnx': 'encoder.int8.onnx',
  'small-decoder.int8.onnx': 'decoder.int8.onnx',
  'small-tokens.txt': 'tokens.txt',
};

// Mindestgrößen als Truncation-Check (echte Größen: enc ~107 MB, dec ~250 MB).
const _minFileSizes = {
  'encoder.int8.onnx': 80 * 1024 * 1024,
  'decoder.int8.onnx': 200 * 1024 * 1024,
  'tokens.txt': 100 * 1024,
};

// Lokaler Modellordner — bei Modellwechsel ändern; cleanupOldModels() löscht
// alle anderen whisper_*-Ordner.
const _modelDirName = 'whisper_small';

class SherpaTranscriptionService
    implements TranscriptionService, LivePreviewTranscriber {
  @override
  Future<bool> isAvailable() async {
    try {
      final dir = await _modelDir();
      return _minFileSizes.keys
          .every((f) => _fileValid('${dir.path}/$f', f));
    } catch (_) {
      return false;
    }
  }

  /// Lädt das Modell herunter und entpackt es, falls noch nicht vorhanden.
  Future<void> ensureReady() => _ensureModel();

  /// Löscht alte Whisper-Modellordner (z.B. von früheren Varianten tiny/base),
  /// behält nur den aktuellen. Gibt Gerätespeicher frei nach einem Modellwechsel.
  Future<void> cleanupOldModels() async {
    try {
      final base = await getApplicationSupportDirectory();
      for (final e in base.listSync()) {
        if (e is Directory) {
          final name = e.path.split(Platform.pathSeparator).last;
          if (name.startsWith('whisper_') && name != _modelDirName) {
            e.deleteSync(recursive: true);
            debugPrint('[Cleanup] alter Whisper-Ordner gelöscht: $name');
          }
        }
      }
    } catch (_) {/* Aufräumen ist best-effort */}
  }

  @override
  Future<Result<String>> transcribe(String audioPath,
      {String language = 'de'}) async {
    try {
      await _ensureModel();
      final dir = await _modelDir();
      final text = await _transcribeInWorker(dir.path, audioPath, language);
      vlog('[SherpaSTT] raw (${text.length} chars): '
          '${text.length > 300 ? text.substring(0, 300) : text}');
      return Ok(text);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  // ── Live-Vorschau (Pseudo-Live, wegwerfbar) ────────────────────────────────
  // Dekodiert EIN ≤30-s-PCM-Fenster im SELBEN Worker/Recognizer wie der finale
  // Lauf: (a) UI bleibt flüssig (Decode off-main), (b) der Recognizer ist beim
  // Stopp schon warm. Der Worker verarbeitet seriell → keine Reentrancy mit dem
  // finalen Decode. Ergebnis wird NIE persistiert (Pipeline-Kontrakt Stufe 0).
  @override
  Future<Result<String>> transcribePreviewWindow(Uint8List pcm16le,
      {String language = 'de'}) async {
    try {
      await _ensureModel();
      final dir = await _modelDir();
      final text = await _previewInWorker(dir.path, pcm16le, language);
      return Ok(text);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  // ── Worker-Isolate ────────────────────────────────────────────────────────
  // Whisper-Decoding lief auf dem MAIN-Isolate → die UI fror ein (der
  // Ladekreis stand, bis das Transkript fertig war — Geräte-Befund 2026-07-06).
  // Jetzt läuft es in einem PERSISTENTEN Worker-Isolate: die UI bleibt flüssig,
  // und der Recognizer (Modell-Load ~350 MB) wird nur EINMAL erzeugt statt pro
  // Aufnahme — Folgeaufnahmen starten dadurch deutlich schneller.

  SendPort? _workerPort;

  Future<SendPort> _ensureWorker() async {
    final existing = _workerPort;
    if (existing != null) return existing;
    final ready = ReceivePort();
    await Isolate.spawn(_workerMain, ready.sendPort,
        debugName: 'sherpa-stt-worker');
    final port = await ready.first as SendPort;
    _workerPort = port;
    return port;
  }

  Future<String> _transcribeInWorker(
      String modelDir, String audioPath, String language) async {
    final worker = await _ensureWorker();
    final reply = ReceivePort();
    worker.send(['file', modelDir, audioPath, reply.sendPort, language]);
    final result = await reply.first;
    if (result is String) return result;
    throw StateError('STT-Worker: $result');
  }

  Future<String> _previewInWorker(
      String modelDir, Uint8List pcm, String language) async {
    final worker = await _ensureWorker();
    final reply = ReceivePort();
    worker.send(['pcm', modelDir, pcm, reply.sendPort, language]);
    final result = await reply.first;
    if (result is String) return result;
    throw StateError('STT-Worker: $result');
  }

  // Einstieg des Worker-Isolates: eigene FFI-Bindings, Recognizer lazy und
  // dauerhaft. Getaggte Nachrichten:
  //   ['file', modelDir, audioPath, reply, lang] → voller Datei-Decode
  //   ['pcm',  modelDir, Uint8List, reply, lang] → ein Fenster-Decode (Vorschau)
  // Antworten: String = Transkript, [err, message] = Fehler.
  // Das Whisper-MODELL ist mehrsprachig (eine Datei); nur das language-Flag im
  // Recognizer-Config wechselt. Der Recognizer bleibt pro Sprache gecacht —
  // wechselt die Sprache (Settings), wird er EINMAL neu aufgebaut (Modell-Load
  // ~350 MB, selten, akzeptabel); innerhalb einer Aufnahme ist sie konstant.
  static void _workerMain(SendPort ready) {
    sherpa.initBindings();
    sherpa.OfflineRecognizer? recognizer;
    String? recognizerLang;
    final commands = ReceivePort();
    ready.send(commands.sendPort);
    commands.listen((msg) {
      final list = msg as List;
      final tag = list[0] as String;
      final modelDir = list[1] as String;
      final reply = list[3] as SendPort;
      final lang = list.length > 4 ? list[4] as String : 'de';
      try {
        if (recognizer == null || recognizerLang != lang) {
          recognizer?.free();
          recognizer = _createRecognizer(modelDir, lang);
          recognizerLang = lang;
        }
        final text = tag == 'pcm'
            ? _decodePreview(recognizer!, list[2] as Uint8List)
            : _decode(recognizer!, list[2] as String);
        reply.send(text);
      } catch (e) {
        reply.send(['err', e.toString()]);
      }
    });
  }

  static sherpa.OfflineRecognizer _createRecognizer(
      String modelDirPath, String language) {
    final config = sherpa.OfflineRecognizerConfig(
      feat: sherpa.FeatureConfig(sampleRate: 16000, featureDim: 80),
      model: sherpa.OfflineModelConfig(
        whisper: sherpa.OfflineWhisperModelConfig(
          encoder: '$modelDirPath/encoder.int8.onnx',
          decoder: '$modelDirPath/decoder.int8.onnx',
          language: language,
          task: 'transcribe',
        ),
        tokens: '$modelDirPath/tokens.txt',
        modelType: 'whisper',
        // 4 Threads statt 2: Whisper-Decode ist auf dem Gerät ~0,6× Echtzeit
        // (Geräte-Log: 36 s Audio → 23 s Decode). Mehr Threads beschleunigen den
        // Live-Vorschau-Decode UND den finalen Stopp-Lauf spürbar. Läuft im
        // Worker-Isolate → keine UI-Last. Geräte-Floor (2021+, 6–8 Kerne) trägt das.
        numThreads: 4,
      ),
    );
    return sherpa.OfflineRecognizer(config);
  }

  // ── Private ──────────────────────────────────────────────────────────────────

  Future<void> _ensureModel() async {
    if (await isAvailable()) return;
    await _downloadModel();
  }

  // Lädt jede Modelldatei einzeln per Stream auf die Platte — kein Archiv,
  // keine In-Memory-Dekompression → speichersicher. Download in eine .part-Datei,
  // erst nach Erfolg + Größenprüfung umbenennen (kein halber „gültiger" Stand).
  Future<void> _downloadModel() async {
    final dir = await _modelDir();
    for (final entry in _remoteFiles.entries) {
      final local = File('${dir.path}/${entry.value}');
      if (_fileValid(local.path, entry.value)) continue; // schon vollständig da
      final tmp = File('${local.path}.part');
      final client = HttpClient();
      try {
        final req = await client.getUrl(Uri.parse('$_hfBase/${entry.key}'));
        req.headers.set(HttpHeaders.userAgentHeader, 'disponere/0.1');
        final res = await req.close();
        if (res.statusCode != 200) {
          throw Exception('HTTP ${res.statusCode}: ${entry.key}');
        }
        final sink = tmp.openWrite();
        await res.forEach(sink.add);
        await sink.flush();
        await sink.close();
      } finally {
        client.close();
      }
      if (local.existsSync()) local.deleteSync();
      tmp.renameSync(local.path);
      if (!_fileValid(local.path, entry.value)) {
        if (local.existsSync()) local.deleteSync();
        throw Exception('${entry.value} unvollständig nach Download');
      }
    }
  }

  // Identisch zur verifizierten Implementierung in features/spikes/spike1_stt.dart.
  // WAV-Header ist fix 44 Byte (PCM, 16 kHz, Mono — so nimmt record auf).
  // Läuft im Worker-Isolate; der Recognizer bleibt dort dauerhaft geladen.
  static String _decode(sherpa.OfflineRecognizer recognizer, String audioPath) {
    final bytes = File(audioPath).readAsBytesSync();
    // WAV-Header ist 44 Byte. Zu kurze/leere Aufnahmen (nur Header oder weniger)
    // liefern kein Audio → leeres Transkript statt Range-Crash bei sublist(44).
    if (bytes.length <= 44) return '';
    final pcm = bytes.sublist(44); // WAV-Header (44 Byte) überspringen
    final samples = pcm16leToFloat32(pcm);
    final total = samples.length;

    // Whispers Encoder ist auf 30 s fixiert — längere Audios würden sonst
    // abgeschnitten. Daher in ≤30-s-Fenster (mit 0,5 s Überlappung gegen
    // Wort-Abschnitte an der Grenze) zerlegen und einzeln transkribieren.
    const window = 16000 * 30;
    const overlap = 16000 ~/ 2;
    final parts = <String>[];
    var start = 0;
    while (start < total) {
      final end = (start + window < total) ? start + window : total;
      final chunk = Float32List.sublistView(samples, start, end);
      final stream = recognizer.createStream();
      stream.acceptWaveform(samples: chunk, sampleRate: 16000);
      recognizer.decode(stream);
      final t = recognizer.getResult(stream).text.trim();
      stream.free();
      if (t.isNotEmpty) parts.add(_deduplicateRepetitions(t));
      if (end >= total) break;
      start = end - overlap;
    }

    return parts.join(' ').trim();
  }

  // Live-Vorschau: EIN Fenster rohes PCM (S16LE, Mono, 16 kHz, OHNE WAV-Header,
  // ≤30 s — der Aufrufer beschneidet den Puffer an Sprechpausen). Kein Chunking,
  // ein einziger Decode → niedrige Latenz. `_deduplicateRepetitions` als
  // Whisper-Halluzinations-Schutz (looping-Wiederholungen). Ergebnis ist
  // wegwerfbar (nicht persistieren).
  static String _decodePreview(
      sherpa.OfflineRecognizer recognizer, Uint8List pcm) {
    if (pcm.length < 2) return '';
    final samples = pcm16leToFloat32(pcm);
    final stream = recognizer.createStream();
    stream.acceptWaveform(samples: samples, sampleRate: 16000);
    recognizer.decode(stream);
    final text = recognizer.getResult(stream).text.trim();
    stream.free();
    return text.isEmpty ? '' : _deduplicateRepetitions(text);
  }

  Future<Directory> _modelDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/$_modelDirName');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  static bool _fileValid(String path, String name) {
    final f = File(path);
    if (!f.existsSync()) return false;
    return f.lengthSync() >= (_minFileSizes[name] ?? 0);
  }

  // Whisper halluziniert bei kurzen/leisen Inputs gerne Wiederholungen
  // (z.B. "Test Test Test …"). Läuft ein Wort mehr als 3× hintereinander,
  // werden die überzähligen Vorkommen (ab dem 4.) verworfen.
  static String _deduplicateRepetitions(String text) {
    if (text.isEmpty) return text;
    final words = text.split(RegExp(r'\s+'));
    final result = <String>[];
    var run = 1;
    for (var i = 0; i < words.length; i++) {
      if (i > 0 && words[i].toLowerCase() == words[i - 1].toLowerCase()) {
        run++;
        if (run > 3) continue; // mehr als 3× → überspringen
      } else {
        run = 1;
      }
      result.add(words[i]);
    }
    return result.join(' ');
  }
}
