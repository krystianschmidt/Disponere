import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:disponere/core/theme/app_palette.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';
import 'package:uuid/uuid.dart';

import '../../core/audio/pending_audio.dart';
import '../../core/audio/silence_tracker.dart';
import '../../core/di/providers.dart';
import '../../core/lang/language_controller.dart';
import '../../core/result.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/pressable_scale.dart';
import '../../domain/models/category.dart';
import '../../domain/services/classifier.dart';
import '../../domain/services/transcription_service.dart';
import '../../l10n/app_localizations.dart';
import 'processing_screen.dart';
import 'recording_language_chip.dart';

/// Pegel (0..1) eines PCM16-LE-Chunks für die Wellenform: Effektivwert (RMS) der
/// Samples, LINEAR verstärkt. Rein & deterministisch → host-testbar. Weil der
/// Wert aus den ECHTEN aufgenommenen Samples kommt, reagiert die Anzeige
/// garantiert auf die Stimme.
///
/// Kennlinie am Gerät gemessen (2026-07-08, Logs `[Recording] pcm level=…`):
/// Ruhe-RMS ≈ 0,001, Sprech-RMS ≈ 0,02–0,08. Linear × 14 spreizt die Dynamik:
/// Ruhe → ~0 (die Grundwelle bildet die dünne Basislinie), Sprechen → 0,3–1,0
/// (kräftige, HOHE Ausschläge — Geräte-Feedback „dicker statt höher": zu hohe
/// Grundwelle + zu wenig Verstärkung → jetzt niedrige Basislinie, hohe Spitzen).
/// Faktor am Gerät fein justierbar.
double pcmChunkLevel(Uint8List chunk) {
  final n = chunk.length >> 1; // 2 Byte pro Sample
  if (n == 0) return 0;
  var sumSq = 0.0;
  for (var i = 0; i < n; i++) {
    var s = (chunk[i * 2 + 1] << 8) | chunk[i * 2]; // little-endian s16
    if (s >= 32768) s -= 65536;
    sumSq += s.toDouble() * s;
  }
  final rms = math.sqrt(sumSq / n) / 32768.0; // 0..1 (Effektivwert)
  return (rms * 14.0).clamp(0.0, 1.0);
}

/// Kleiner Host-Test-Seam um den nativen Recorder. Produktion delegiert ohne
/// zusätzliche Zustandslogik an [AudioRecorder].
abstract interface class RecordingAudioRecorder {
  Future<bool> hasPermission();
  Future<Stream<Uint8List>> startStream(RecordConfig config);
  Future<String?> stop();
  Future<void> pause();
  Future<void> resume();
  Future<void> dispose();
}

final class DeviceRecordingAudioRecorder implements RecordingAudioRecorder {
  final AudioRecorder _inner = AudioRecorder();

  @override
  Future<bool> hasPermission() => _inner.hasPermission();

  @override
  Future<Stream<Uint8List>> startStream(RecordConfig config) =>
      _inner.startStream(config);

  @override
  Future<String?> stop() => _inner.stop();

  @override
  Future<void> pause() => _inner.pause();

  @override
  Future<void> resume() => _inner.resume();

  @override
  Future<void> dispose() => _inner.dispose();
}

class RecordingScreen extends ConsumerStatefulWidget {
  const RecordingScreen({
    super.key,
    this.restrictCategory,
    this.restrictSubcategory,
    this.recorder,
    this.pendingAudioDirectory,
  });

  /// Optional: Aufnahme auf diese Kategorie beschränken (nur sie wird beim
  /// Sortieren berücksichtigt). Zeigt auch den „Nur X"-Chip im Header.
  final Category? restrictCategory;

  /// Optionale Unterkategorie der Beschränkung — wird den zugeordneten
  /// Textstellen gesetzt.
  final String? restrictSubcategory;

  @visibleForTesting
  final RecordingAudioRecorder? recorder;

  @visibleForTesting
  final Future<Directory> Function()? pendingAudioDirectory;

  @override
  ConsumerState<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends ConsumerState<RecordingScreen>
    with TickerProviderStateMixin {
  late final AnimationController _blinkCtrl;
  late final Animation<double> _blinkAnim;
  // Reine Repaint-Uhr für die Wellenform: als `repaint:` an den CustomPainter
  // übergeben → der zeichnet bei JEDEM Frame (60 fps) neu, unabhängig von
  // setState. Das ist der empfohlene Weg für Dauer-Animationen (Flutter-Docs:
  // „super(repaint: controller)") und der Grund, warum die Welle vorher stand:
  // der setState-über-Timer-Ansatz aktualisierte am Gerät nicht zuverlässig.
  late final AnimationController _waveCtrl;

  late final RecordingAudioRecorder _recorder;
  // Wir nehmen als ROHEN PCM-Stream auf (startStream) statt start(path:) und
  // schreiben die WAV-Datei selbst. Grund: die Wellenform soll SICHER auf die
  // Stimme reagieren. `onAmplitudeChanged` lieferte am Gerät wiederholt keinen
  // brauchbaren/reaktiven Pegel (mehrere Anläufe). Aus dem PCM-Stream berechnen
  // wir die Amplitude selbst (RMS pro Chunk) — das reagiert garantiert, weil es
  // aus genau den aufgenommenen Samples kommt. Transkriptions-kompatibel: der
  // STT-Decoder überspringt fix 44 Byte Header und liest S16LE-Mono-PCM
  // (sherpa_transcription_service._decode) — genau unser Format.
  StreamSubscription<Uint8List>? _pcmSub;
  RandomAccessFile?
  _raf; // offene WAV-Datei (Header + PCM), wird beim Stopp gepatcht
  String? _wavPath;
  bool _ownsWav = false;
  Future<void>? _teardownFuture;
  int _dataBytes = 0; // geschriebene PCM-Bytes (für die Header-Größen)
  bool _isStarting = true;
  bool _isStopping = false;
  bool _isPaused = false;
  int _elapsedSeconds = 0;
  static const _uuid = Uuid();

  // Rollende Pegel-Historie (0..1) für die live mitlaufende Wellenform. Sie wird
  // aus jedem PCM-Chunk direkt geschoben; der Painter liest sie live und malt
  // über _waveCtrl bei jedem Frame neu (kein setState nötig).
  static const _barCount = 40;
  // WICHTIG: growable — die Historie wird per removeAt(0)+add() geschoben. Ein
  // `List.filled` ohne growable ist FIXED-LENGTH → removeAt wirft UnsupportedError
  // in _consumePcm; genau das ließ die Wellenform nur die Grundwelle zeigen, nie
  // die Stimme (Geräte-Log 2026-07-07: „E flutter … _consumePcm:131").
  final List<double> _levels = List<double>.filled(
    _barCount,
    0.05,
    growable: true,
  );
  double _micLevel = 0; // geglätteter Pegel (0..1)
  int _ampEvents = 0; // Diagnose: wie viele PCM-Chunks kamen an?

  // ── Live-Vorschau (Pseudo-Live, Silence-segmentiert, wegwerfbar) ──────────
  // Whisper läuft in kurzen Intervallen im STT-Worker-Isolate (→ UI bleibt
  // flüssig). Der Puffer seit der letzten Sprechpause wird jeden Tick als Ganzes
  // dekodiert (beginnt an Start/Pause = an einer Wortgrenze → gute Erkennung).
  // An einer erkannten Sprechpause wird die fertige Phrase festgeschrieben und
  // der Puffer geleert — KEIN Mid-Word-Schnitt, kein Wortverlust. NICHTS wird
  // persistiert — die maßgebliche raw_transcript entsteht beim Stopp über die WAV.
  LivePreviewTranscriber? _liveStt; // null → Service kann keine Vorschau
  String _language = 'de'; // Verarbeitungssprache (aus Settings, s. initState)
  final BytesBuilder _audio =
      BytesBuilder(); // PCM seit letztem Commit (Pause/Start)
  // Schwelle 0,10 (Sprech-Lulls liegen am Gerät bei ~0,13–0,22, echte Pausen
  // darunter); 300 ms Pause reicht als Schnittgrenze. Am Gerät justierbar.
  final SilenceTracker _silence = SilenceTracker(
    levelThreshold: 0.10,
    pauseMs: 300,
  );
  String _committed = ''; // festgeschriebene Phrasen (an Pausen)
  Timer? _previewTimer;
  bool _previewBusy = false; // ein Tick gleichzeitig
  int _lastDecodeBytes = 0; // Puffer-Bytes beim letzten Decode (Throttle)
  String _previewText = ''; // committed + Tail (Anzeige)
  static const _previewInterval = Duration(milliseconds: 1200);
  static const _minNewBytes = 16000; // ~0,5 s neues Audio vor nächstem Decode
  // Halluzinations-Guard: Puffer < ~1,5 s gar nicht dekodieren (Whisper
  // halluziniert auf kurzen/fast-stillen Segmenten).
  static const _minSpeechBytes = 16000 * 2 * 3 ~/ 2; // ~1,5 s
  // Periodischer Commit / Kappung: greift die Pausen-Erkennung NICHT (Dauerreden,
  // sehr schnelles Sprechen ohne Atempausen, durchgehende Hintergrundgeräusche/
  // Musik → nie „Stille"), wird der Puffer trotzdem regelmäßig festgeschrieben.
  // Sonst wüchse er bis zum Cap und JEDER Vorschau-Tick müsste den ganzen langen
  // Puffer neu dekodieren → der Decode dauert länger als das Intervall, die
  // Vorschau wirkt „eingefroren"/„läuft nicht" (Geräte-Befund bei pausenlosem
  // Reden). Kleiner = responsiver, aber häufiger ein Mid-Word-Schnitt; da die
  // Vorschau wegwerfbar ist, gewinnt Responsivität. ~5 s ist der Kompromiss
  // (am Gerät fein justierbar). WICHTIG: betrifft NUR die Vorschau — die
  // maßgebliche raw_transcript entsteht beim Stopp aus der vollständigen WAV.
  static const _maxPhraseBytes = 16000 * 2 * 5; // ~5 s

  // ── Stufe B: Live-Kategorie-Chips (gegatet, s. kLivePreviewCategories) ────
  Classifier? _liveClassifier;
  List<Category> _liveCategories = const [];
  bool _classifierReady = false;
  int _lastClassifiedLen =
      0; // Länge des zuletzt klassifizierten Confirm-Textes
  final Set<String> _detectedCategoryIds = <String>{};

  @override
  void initState() {
    super.initState();
    _recorder = widget.recorder ?? DeviceRecordingAudioRecorder();
    _blinkCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _blinkAnim = Tween(begin: 1.0, end: 0.25).animate(_blinkCtrl);
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    // Denselben (warmen) STT-Singleton nutzen wie die Pipeline beim Stopp.
    // Kann der Service keine Vorschau (kein LivePreviewTranscriber), bleibt es
    // beim Platzhalter — die Aufnahme funktioniert unverändert.
    final stt = ref.read(transcriptionProvider);
    _liveStt = stt is LivePreviewTranscriber
        ? stt as LivePreviewTranscriber
        : null;
    if (kLivePreviewCategories) _liveClassifier = ref.read(classifierProvider);
    // Verarbeitungssprache dieser Aufnahme — einmal beim Start gelesen
    // (innerhalb einer Aufnahme konstant; der Stopp-Lauf nutzt dieselbe).
    _language = ref.read(languageProvider);

    WidgetsBinding.instance.addPostFrameCallback((_) => _initRecording());
    _startTimer();
  }

  void _startTimer() async {
    while (mounted) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (mounted && !_isPaused && !_isStarting) {
        setState(() => _elapsedSeconds++);
      }
    }
  }

  // Verarbeitet einen rohen PCM-Chunk (S16LE, Mono, 16 kHz): 1) in die WAV-Datei
  // schreiben, 2) Amplitude (RMS) für die Wellenform berechnen. Läuft aus den
  // ECHTEN Samples → die Anzeige reagiert garantiert auf die Stimme.
  void _consumePcm(Uint8List chunk) {
    // Bei Pause NICHTS aufnehmen — weder schreiben noch messen (falls der
    // Stream trotz pause() noch einen gepufferten Chunk liefert, gehört er nicht
    // in die Aufnahme).
    if (!mounted || _isPaused) return;
    // INVARIANTE: JEDER Chunk wird geschrieben — unabhängig vom Pegel. Stille,
    // Hintergrundmusik oder Dauergeräusche beenden die Aufnahme NIE; sie fließen
    // nur (über den SilenceTracker) in die Segmentierung der wegwerfbaren
    // Live-Vorschau ein. Einzige Ausnahme oben: der Nutzer hat pausiert.
    final raf = _raf;
    if (raf != null) {
      try {
        raf.writeFromSync(chunk);
        _dataBytes += chunk.length; // nur nach erfolgreichem Write hochzählen
      } catch (_) {
        /* Datei-Schreibfehler soll die Aufnahme nicht abbrechen */
      }
    }

    // Denselben Chunk der Live-Vorschau zuführen (S16LE, Mono, 16 kHz — genau
    // was der Decoder erwartet). Der Timer dekodiert den Puffer in Intervallen.
    _audio.add(chunk);

    final level = pcmChunkLevel(chunk);
    // Pegel + Chunk-Dauer (ms) an die Pausen-Erkennung für die Segmentierung.
    _silence.add(level, (chunk.length ~/ 2) * 1000 ~/ 16000);
    _micLevel = _micLevel * 0.5 + level * 0.5;
    _levels
      ..removeAt(0)
      ..add(_micLevel);
    if (_ampEvents < 8 || _ampEvents % 40 == 0) {
      vlog(
        '[Recording] pcm #$_ampEvents level=${level.toStringAsFixed(2)} bytes=$_dataBytes',
      );
    }
    _ampEvents++;
  }

  // ── Live-Vorschau-Loop ─────────────────────────────────────────────────────

  void _startPreviewLoop() {
    if (_liveStt == null) return; // Service kann keine Vorschau → Platzhalter
    _previewTimer?.cancel();
    _previewTimer = Timer.periodic(_previewInterval, (_) => _tickPreview());
  }

  void _stopPreviewLoop() {
    _previewTimer?.cancel();
    _previewTimer = null;
  }

  // Ein Intervall (ein Decode): den Puffer seit der letzten Pause dekodieren,
  // anzeigen und — an einer Sprechpause (oder der Sicherheits-Kappung) — die
  // fertige Phrase festschreiben. Robust — jeder Fehler ist ein stiller no-op
  // (die Vorschau ist wegwerfbar und darf die Aufnahme niemals stören).
  Future<void> _tickPreview() async {
    final stt = _liveStt;
    if (stt == null ||
        !mounted ||
        _isPaused ||
        _isStopping ||
        _isStarting ||
        _previewBusy) {
      return;
    }
    // Erst arbeiten, wenn genug NEUES Audio da ist (spart Rechenzeit).
    if (_audio.length - _lastDecodeBytes < _minNewBytes) return;
    // Halluzinations-Guard: zu kurze oder noch sprachlose Puffer NICHT dekodieren
    // (Whisper halluziniert sonst auf Stille/Kürze).
    if (_audio.length < _minSpeechBytes || !_silence.hadSpeech) return;

    _previewBusy = true;
    try {
      final bytes = _audio.toBytes();
      _lastDecodeBytes = _audio.length;
      final res = await stt.transcribePreviewWindow(bytes, language: _language);
      if (!mounted || res.isErr) return;
      final tail = res.value.trim();

      // Commit an einer Sprechpause (Puffer endet in Stille → Phrase endet an
      // einer Wortgrenze) oder an der Sicherheits-Kappung.
      final atCap = _audio.length >= _maxPhraseBytes;
      if ((_silence.atPause || atCap) && tail.isNotEmpty) {
        _committed = _committed.isEmpty ? tail : '$_committed $tail';
        // NUR den tatsächlich dekodierten Teil entfernen. Der Decode dauert bei
        // schnellem Reden mehrere Sekunden — in dieser Zeit ist NEUES Audio
        // hereingekommen (steckt jetzt in _audio hinter dem Snapshot `bytes`).
        // Ein pauschales _audio.clear() würde genau dieses frisch Gesprochene
        // verwerfen → es ginge verloren („holt schnelles Reden nicht mehr nach",
        // Geräte-Befund). Also behalten wir alles ab `bytes.length`.
        final all = _audio.toBytes();
        _audio.clear();
        if (all.length > bytes.length) _audio.add(all.sublist(bytes.length));
        _silence.reset();
        _lastDecodeBytes = 0;
        setState(() => _previewText = _committed);
        if (kLivePreviewCategories) unawaited(_maybeClassify());
        vlog(
          '[LivePreview] COMMIT (${atCap ? 'cap' : 'pause'}) '
          'phrase=${bytes.length}B committedChars=${_committed.length}',
        );
      } else {
        final display = _committed.isEmpty
            ? tail
            : (tail.isEmpty ? _committed : '$_committed $tail');
        setState(() => _previewText = display);
        vlog(
          '[LivePreview] tail=${bytes.length}B committedChars=${_committed.length}',
        );
      }
    } catch (_) {
      // wegwerfbar — ignorieren
    } finally {
      _previewBusy = false;
    }
  }

  // Stufe B: den committeten Text grob klassifizieren und erkannte Kategorien als
  // VORLÄUFIGE Chips anzeigen. Gedrosselt (erst ab genug neuem Text) und nur wenn
  // kLivePreviewCategories. Die maßgebliche Klassifikation bleibt der Stopp-Lauf.
  Future<void> _maybeClassify() async {
    final clf = _liveClassifier;
    final text = _committed.trim();
    if (clf == null || text.isEmpty) return;
    if (text.length - _lastClassifiedLen < 40) return; // genug neuer Text?
    _lastClassifiedLen = text.length;
    try {
      if (!_classifierReady) {
        _liveCategories = await ref.read(categoriesListProvider.future);
        if (_liveCategories.isEmpty) return;
        await clf.warmUp(_liveCategories, language: _language);
        _classifierReady = true;
      }
      final res = await clf.classify(
        text,
        _liveCategories,
        language: _language,
      );
      if (!mounted || res.isErr) return;
      final r = res.value;
      if (r.assign && r.categoryId.isNotEmpty) {
        setState(() => _detectedCategoryIds.add(r.categoryId));
      }
    } catch (_) {
      // wegwerfbar — ignorieren
    }
  }

  List<Category> get _detectedCategories => _liveCategories
      .where((c) => _detectedCategoryIds.contains(c.id))
      .toList(growable: false);

  // Standard-44-Byte-WAV-Header (PCM, 16 kHz, Mono, 16 Bit). Wird beim Start als
  // Platzhalter geschrieben und beim Stopp mit den echten Größen überschrieben.
  Uint8List _wavHeader(int dataLength) {
    const sampleRate = 16000, channels = 1, bits = 16;
    const byteRate = sampleRate * channels * bits ~/ 8;
    const blockAlign = channels * bits ~/ 8;
    final b = BytesBuilder();
    void str(String s) => b.add(s.codeUnits);
    void u32(int v) =>
        b.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
    void u16(int v) => b.add([v & 0xff, (v >> 8) & 0xff]);
    str('RIFF');
    u32(36 + dataLength);
    str('WAVE');
    str('fmt ');
    u32(16);
    u16(1);
    u16(channels);
    u32(sampleRate);
    u32(byteRate);
    u16(blockAlign);
    u16(bits);
    str('data');
    u32(dataLength);
    return b.toBytes(); // exakt 44 Byte
  }

  Future<void> _initRecording() async {
    _teardownFuture = null;
    try {
      if (!await _recorder.hasPermission()) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.micDenied)),
        );
        Navigator.of(context).pop();
        return;
      }
      // Durables Verzeichnis (nicht temp): überlebt einen App-Neustart, damit
      // eine beim Verarbeiten abgebrochene Aufnahme wiederaufgesetzt werden kann.
      final dir = await (widget.pendingAudioDirectory ?? pendingAudioDir)();
      _wavPath = '${dir.path}/${_uuid.v4()}.wav';
      _ownsWav = true;
      // WAV-Datei anlegen + Platzhalter-Header schreiben; PCM hängen wir an.
      _raf = File(_wavPath!).openSync(mode: FileMode.write);
      _raf!.writeFromSync(_wavHeader(0));
      _dataBytes = 0;

      // ROHEN PCM-Stream aufnehmen (nicht start(path:)) → wir berechnen die
      // Amplitude selbst und schreiben die WAV-Datei selbst.
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
        ),
      );
      _pcmSub = stream.listen(_consumePcm);
      if (mounted) setState(() => _isStarting = false);
      _startPreviewLoop();
    } catch (e) {
      // Datei-Handle schließen + verwaiste (nur-Header) Temp-WAV löschen —
      // sonst bliebe bei einem startStream-Fehler ein offenes Handle + Datei.
      try {
        _raf?.closeSync();
      } catch (_) {}
      _raf = null;
      final p = _wavPath;
      if (p != null) {
        try {
          final f = File(p);
          if (f.existsSync()) f.deleteSync();
        } catch (_) {}
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.recordingError('$e')),
        ),
      );
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _stopPreviewLoop();
    unawaited(_pcmSub?.cancel());
    _pcmSub = null;
    _blinkCtrl.dispose();
    _waveCtrl.dispose();
    // Falls die Datei noch offen ist (z.B. Screen-Abbau ohne Stop/Cancel):
    // best-effort schließen, damit kein Handle offen bleibt.
    try {
      _raf?.closeSync();
    } catch (_) {}
    _raf = null;
    if (_ownsWav) {
      final path = _wavPath;
      if (path != null) {
        try {
          final file = File(path);
          if (file.existsSync()) file.deleteSync();
        } catch (_) {
          /* Bootstrap-Orphan-Cleanup bleibt letzter Fallback */
        }
      }
    }
    _wavPath = null;
    _ownsWav = false;
    unawaited(_recorder.stop());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  // Temporäre Aufnahmesprache (nur für diese Aufnahme) gewählt. Weil die
  // maßgebliche Transkription beim Stopp die GANZE WAV mit EINEM Sprach-Flag
  // dekodiert, kann eine Sprache nicht rückwirkend für schon aufgenommenes Audio
  // gelten (der frühere Teil würde falsch erkannt). Darum IMMER rückfragen: bei
  // „Verwerfen" wird die bisherige Aufnahme weggeworfen und in der neuen Sprache
  // NEU begonnen („eine Notiz = eine Sprache" bleibt sauber). Bei Abbruch bleibt
  // die alte Sprache (der Chip zeigt sie weiter, weil er `_language` spiegelt) —
  // die Aufnahme ist noch pausiert (Popover-Öffnen pausiert), der Nutzer setzt
  // selbst fort. (Ein früherer „nahtlos, solange _dataBytes==0"-Sonderfall ist
  // entfernt: die Aufnahme läuft ab dem Start sofort mit, der Fall griff also
  // praktisch nie — immer-rückfragen ist einfacher und vorhersehbar.)
  Future<void> _onLanguageChanged(String code) async {
    if (code == _language || _isStopping) return;
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: context.colors.inset,
        title: Text(l10n.switchLanguageTitle),
        content: Text(l10n.switchLanguageBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              l10n.cancel,
              style: TextStyle(color: context.colors.text2),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.discard, style: TextStyle(color: AppColors.coral)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _restartInLanguage(code);
  }

  // Bricht die laufende Aufnahme ab und wirft die WAV weg (ohne den Screen zu
  // verlassen) — gemeinsame Basis von Abbrechen und Sprachwechsel-Neustart.
  Future<void> _teardownRecording() =>
      _teardownFuture ??= _performTeardownRecording();

  Future<void> _performTeardownRecording() async {
    _stopPreviewLoop();
    try {
      await _recorder.stop();
    } catch (_) {
      /* wir verwerfen die Datei ohnehin */
    }
    final streamCleanup = _pcmSub?.cancel();
    _pcmSub = null;
    try {
      _raf?.closeSync();
    } catch (_) {}
    _raf = null;
    final path = _wavPath;
    if (_ownsWav && path != null) {
      try {
        final f = File(path);
        if (f.existsSync()) {
          f.deleteSync(); // unverschlüsselte WAV nicht liegen lassen
        }
      } catch (_) {}
    }
    _wavPath = null;
    _ownsWav = false;
    if (streamCleanup != null) {
      try {
        await streamCleanup.timeout(const Duration(seconds: 1));
      } catch (_) {
        // Recorder ist gestoppt und die WAV bereits gelöscht; ein hängender
        // Plattform-Cancel darf weder Navigation noch Sprachwechsel blockieren.
      }
    }
  }

  // Verwirft die bisherige Aufnahme und startet frisch in [code] — der ganze
  // Aufnahme-/Vorschau-Zustand wird zurückgesetzt, danach läuft _initRecording
  // wie beim ersten Start (neue WAV, neuer Stream, neue Sprache).
  Future<void> _restartInLanguage(String code) async {
    await _teardownRecording();
    if (!mounted) return;
    setState(() {
      _language = code;
      _isStarting = true;
      _isPaused = false;
      _dataBytes = 0;
      _elapsedSeconds = 0;
      _ampEvents = 0;
      _previewText = '';
      _previewBusy = false;
      _lastDecodeBytes = 0;
      _committed = '';
      _audio.clear();
      _silence.reset();
      for (var i = 0; i < _levels.length; i++) {
        _levels[i] = 0.05;
      }
      _micLevel = 0;
      _detectedCategoryIds.clear();
      _liveCategories = const [];
      _classifierReady = false;
      _lastClassifiedLen = 0;
    });
    await _initRecording();
  }

  // Vorgabe: Sobald der Nutzer die Sprache wählt (Popover offen), pausiert die
  // Aufnahme — er setzt danach SELBST über den Pause/Fortsetzen-Knopf fort.
  void _onLanguageMenuOpened() {
    if (_isStarting || _isStopping || _isPaused) return;
    unawaited(_togglePause());
  }

  Future<void> _togglePause() async {
    if (_isStarting || _isStopping) return;
    try {
      if (_isPaused) {
        await _recorder.resume();
      } else {
        await _recorder.pause();
      }
      if (mounted) setState(() => _isPaused = !_isPaused);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context)!.pauseFailed('$e')),
        ),
      );
    }
  }

  String get _elapsed {
    final m = _elapsedSeconds ~/ 60;
    final s = _elapsedSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  void _stopRecording() {
    if (_isStopping || _isStarting) return;
    setState(() => _isStopping = true);
    _doStop();
  }

  // Beendet die Aufnahme sauber: Stream stoppen, WAV-Header mit echten Größen
  // patchen, Datei schließen. Gibt den fertigen WAV-Pfad zurück (oder null).
  Future<String?> _finalizeWav() async {
    _stopPreviewLoop();
    // 1) NACHLAUF vor dem Stop: Der native Record-Thread liest den AudioRecord-
    //    Ringpuffer in einer Schleife; `AudioRecord.stop()` verwirft ungelesene
    //    Samples. Klickt man direkt nach dem letzten Wort auf Stopp, steckt
    //    dessen Audio noch im Ringpuffer → ohne Nachlauf ginge das Ende verloren
    //    (Geräte-Befund: schnelles, pausenloses Sprechen, Ende abgeschnitten).
    //    Während dieser Zeit läuft die Aufnahme normal weiter (Chunks werden
    //    geschrieben), der Loop liest den Puffer leer. ~300 ms sind unmerklich.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    // 2) Recorder stoppen — kehrt erst zurück, wenn der native Record-Thread die
    //    letzten Samples encodet und über den EventChannel abgeschickt hat (der
    //    stop-Callback läuft ganz am Ende). Erst DANACH die Subscription abbauen
    //    (vorher wurde sie zuerst gecancelt → der native onCancel nullte den
    //    EventSink und verwarf die letzten Chunks).
    try {
      await _recorder.stop();
    } catch (_) {
      /* egal — wir haben die Datei selbst */
    }
    // 3) Der Record-Stream wird nativ beim Stop NICHT geschlossen (kein onDone),
    //    und die Chunk-Events treffen per uiThreadHandler.post erst ASYNCHRON bei
    //    _consumePcm ein — unter UI-Last gebündelt/verzögert. Drainen, bis
    //    _dataBytes über ein längeres Fenster (3×25 ms) STABIL bleibt, gedeckelt
    //    auf ~1 s. So landet auch ein verzögert nachgereichtes Ende in der WAV.
    var lastBytes = -1;
    var stable = 0;
    for (var i = 0; i < 40 && stable < 3; i++) {
      if (_dataBytes == lastBytes) {
        stable++;
      } else {
        stable = 0;
        lastBytes = _dataBytes;
      }
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    final streamCleanup = _pcmSub?.cancel();
    _pcmSub = null;
    if (streamCleanup != null) {
      try {
        await streamCleanup.timeout(const Duration(seconds: 1));
      } catch (_) {
        // Der Recorder ist gestoppt und alle nativen Chunks wurden gedraint;
        // ein hängender EventChannel-Cancel darf die Übergabe nicht blockieren.
      }
    }
    final raf = _raf;
    final path = _wavPath;
    _raf = null;
    if (raf == null || path == null) return null;
    try {
      // Header (44 Byte) mit den echten Größen überschreiben.
      raf.setPositionSync(0);
      raf.writeFromSync(_wavHeader(_dataBytes));
      raf.closeSync();
    } catch (_) {
      try {
        raf.closeSync();
      } catch (_) {}
    }
    return _dataBytes > 0 ? path : null;
  }

  Future<void> _doStop() async {
    String? transferredPath;
    try {
      final path = await _finalizeWav();
      if (!mounted) return;
      if (path == null) {
        setState(() => _isStopping = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context)!.noAudioRecorded),
          ),
        );
        return;
      }
      // Besitz exakt einmal an den ProcessingScreen übergeben. Der folgende
      // pushReplacement baut diesen Screen regulär ab; sein dispose darf die
      // nun recoveryrelevante Datei deshalb nicht mehr löschen.
      transferredPath = path;
      _ownsWav = false;
      _wavPath = null;
      unawaited(
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ProcessingScreen(
              audioPath: path,
              language: _language,
              restrictCategoryId: widget.restrictCategory?.id,
              restrictSubcategory: widget.restrictSubcategory,
            ),
          ),
        ),
      );
    } catch (e) {
      // Konnte die Route die Übergabe nicht annehmen, besitzt niemand die WAV.
      // Darum hier synchron zurückräumen statt einen Orphan zu hinterlassen.
      if (transferredPath != null) {
        try {
          final file = File(transferredPath);
          if (file.existsSync()) file.deleteSync();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _isStopping = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.stopFailed('$e'))),
      );
    }
  }

  void _cancelRecording() {
    if (_isStopping) return;
    setState(() => _isStopping = true);
    _doCancel();
  }

  Future<void> _doCancel() async {
    await _teardownRecording();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // System-Back (Geste/Taste) = Abbrechen: Recorder stoppen + WAV löschen.
    // Ohne das würde die Route poppen, während der Recorder weiterläuft und
    // die unverschlüsselte Audio-Datei im temp-Verzeichnis liegen bliebe.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancelRecording();
      },
      child: Scaffold(
        backgroundColor: context.colors.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
            child: Column(
              children: [
                _RecordingHeader(
                  elapsed: _elapsed,
                  blinkAnim: _blinkAnim,
                  isStarting: _isStarting,
                  isPaused: _isPaused,
                  restrictCategory: widget.restrictCategory,
                  language: _language,
                  languageEnabled: !_isStarting && !_isStopping,
                  onLanguageChanged: _onLanguageChanged,
                  onLanguageMenuOpened: _onLanguageMenuOpened,
                ),
                const SizedBox(height: 18),
                _LiveTranscriptArea(
                  isStarting: _isStarting,
                  previewText: _previewText,
                  available: _liveStt != null,
                ),
                const SizedBox(height: 16),
                _DetectedCategories(categories: _detectedCategories),
                const SizedBox(height: 18),
                _Waveform(
                  controller: _waveCtrl,
                  levels: _levels,
                  paused: _isPaused,
                ),
                const SizedBox(height: 18),
                _RecordingControls(
                  onCancel: _cancelRecording,
                  onStop: _stopRecording,
                  onPause: _togglePause,
                  isPaused: _isPaused,
                  disabled: _isStarting || _isStopping,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Sub-Widgets ───────────────────────────────────────────────────────────────

class _RecordingHeader extends StatelessWidget {
  const _RecordingHeader({
    required this.elapsed,
    required this.blinkAnim,
    required this.isStarting,
    this.isPaused = false,
    this.restrictCategory,
    required this.language,
    required this.languageEnabled,
    required this.onLanguageChanged,
    required this.onLanguageMenuOpened,
  });
  final String elapsed;
  final Animation<double> blinkAnim;
  final bool isStarting;
  final bool isPaused;
  final Category? restrictCategory;
  final String language;
  final bool languageEnabled;
  final ValueChanged<String> onLanguageChanged;
  final VoidCallback onLanguageMenuOpened;

  @override
  Widget build(BuildContext context) {
    final restrict = restrictCategory;
    final dot = Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        color: isPaused ? context.colors.textDim : AppColors.coral,
        shape: BoxShape.circle,
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          if (isStarting)
            const SizedBox(width: 9, height: 9)
          else if (isPaused)
            dot // Pause: statischer Punkt, kein Blinken
          else
            FadeTransition(opacity: blinkAnim, child: dot),
          const SizedBox(width: 8),
          Text(
            isStarting
                ? AppLocalizations.of(context)!.recStarting
                : isPaused
                ? AppLocalizations.of(context)!.recPaused
                : AppLocalizations.of(context)!.recRecording,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: context.colors.textMut,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          RecordingLanguageChip(
            language: language,
            scopeLabel: AppLocalizations.of(
              context,
            )!.recordingLangScopeRecording,
            enabled: languageEnabled,
            onChanged: onLanguageChanged,
            onOpened: onLanguageMenuOpened,
          ),
          if (restrict != null) ...[
            const SizedBox(width: 8),
            _RestrictChip(category: restrict),
          ],
          const Spacer(),
          Text(
            elapsed,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: context.colors.text2,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// „Nur X"-Chip im Aufnahme-Header, wenn die Aufnahme auf eine Kategorie
/// beschränkt ist (Design-Mockup: restrictActive).
class _RestrictChip extends StatelessWidget {
  const _RestrictChip({required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 3, 9, 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            AppLocalizations.of(context)!.onlyCategory(category.name),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// Live-Transkript-Vorschau (Pseudo-Live): zeigt den wachsenden Vorschau-Text,
// solange noch keiner da ist den Platzhalter. Der Text ist WEGWERFBAR — die
// maßgebliche raw_transcript entsteht beim Stopp. Scrollt automatisch ans Ende,
// weil der Text während der Aufnahme wächst.
class _LiveTranscriptArea extends StatefulWidget {
  const _LiveTranscriptArea({
    this.isStarting = false,
    this.previewText = '',
    this.available = true,
  });
  final bool isStarting;
  final String previewText;

  /// Ob der STT-Service überhaupt eine Live-Vorschau kann. Wenn nicht, bleibt es
  /// beim ehrlichen Platzhalter (kein Vorgaukeln einer Funktion).
  final bool available;

  @override
  State<_LiveTranscriptArea> createState() => _LiveTranscriptAreaState();
}

class _LiveTranscriptAreaState extends State<_LiveTranscriptArea> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(_LiveTranscriptArea old) {
    super.didUpdateWidget(old);
    if (widget.previewText != old.previewText) {
      // nach dem Frame ans Ende scrollen (neuer Text steht unten)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.previewText.trim().isNotEmpty;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                AppLocalizations.of(context)!.liveTranscriptLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: context.colors.textDim,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  color: AppColors.offlineGreen,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                AppLocalizations.of(context)!.onDeviceLabel,
                style: TextStyle(fontSize: 12, color: context.colors.textFaint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: context.colors.inset,
                border: Border.all(color: context.colors.surface2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: hasText
                  ? SingleChildScrollView(
                      controller: _scroll,
                      child: Text(
                        widget.previewText,
                        style: TextStyle(
                          fontSize: 17,
                          height: 1.7,
                          color: context.colors.text2,
                        ),
                      ),
                    )
                  : Text(
                      widget.isStarting
                          ? AppLocalizations.of(context)!.preparingRecording
                          : widget.available
                          ? AppLocalizations.of(context)!.listening
                          : AppLocalizations.of(context)!.transcriptOnStop,
                      style: TextStyle(
                        fontSize: 17,
                        height: 1.7,
                        color: context.colors.textFaint,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

// Live erkannte Kategorien (Mockup: „WIRD ERKANNT"). Chips erscheinen nur, wenn
// die gegatete Stufe-B-Live-Klassifikation läuft (kLivePreviewCategories) und
// etwas erkannt hat — sie sind VORLÄUFIG; die maßgebliche Einordnung passiert
// beim Stopp. Ohne Live-Klassifikation der ehrliche Hinweis.
class _DetectedCategories extends StatelessWidget {
  const _DetectedCategories({this.categories = const []});
  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.detectedLabel,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: context.colors.textDim,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 9),
        if (categories.isEmpty)
          Text(
            l10n.sortsOnStop,
            style: TextStyle(fontSize: 14, color: context.colors.textFaint),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in categories) _CategoryChip(category: c),
              Text(
                l10n.provisionalLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: context.colors.textFaint,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.category});
  final Category category;

  @override
  Widget build(BuildContext context) {
    final color = Color(category.colorValue);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 10, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            category.name,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// Live-Wellenform aus dem echten Mikrofon-Pegel: jede Säule ist ein vergangener
// Pegel-Wert, die Historie schiebt sich nach links → sie „tanzt" zum Sprechen.
// Gezeichnet per CustomPainter, der über [controller] JEDEN Frame neu malt
// (`super(repaint: controller)`) und `levels` live liest — so bewegt sich die
// Anzeige zuverlässig, ohne setState-Flut. Bei Pause eingefroren und gedimmt.
class _Waveform extends StatelessWidget {
  const _Waveform({
    required this.controller,
    required this.levels,
    this.paused = false,
  });
  final AnimationController controller;
  final List<double> levels;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    const maxH = 34.0;
    return SizedBox(
      height: maxH,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavePainter(
          controller: controller,
          levels: levels,
          paused: paused,
          color: context.colors.accent,
        ),
        size: const Size(double.infinity, maxH),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.controller,
    required this.levels,
    required this.paused,
    required this.color,
  }) : super(repaint: controller);
  final AnimationController controller;
  final List<double> levels;
  final bool paused;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final n = levels.length;
    if (n == 0) return;
    const gap = 2.4;
    final barW = ((size.width - gap * (n - 1)) / n).clamp(1.0, size.width);
    final phase = controller.value * 2 * math.pi;
    final paint = Paint()
      ..color = color.withValues(alpha: paused ? 0.28 : 0.75)
      ..style = PaintingStyle.fill;
    for (var i = 0; i < n; i++) {
      // Dünne, sanft laufende Grundwelle als Basislinie (Mockup) + echter Pegel
      // dominiert. Bewusst NIEDRIG (0,03–0,06), damit die Sprech-Spitzen klar
      // herausragen statt in einem dicken Grundband zu verschwinden
      // (Geräte-Feedback 2026-07-08 „dicker statt höher").
      final idle = paused
          ? 0.0
          : 0.03 + 0.03 * (0.5 + 0.5 * math.sin(phase + i * 0.5));
      final lvl = math.max(idle, levels[i]).clamp(0.0, 1.0);
      final h = (3 + lvl * (size.height - 3)).clamp(3.0, size.height);
      final x = i * (barW + gap);
      final y = (size.height - h) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barW, h),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.paused != paused || old.levels != levels;
}

class _RecordingControls extends StatelessWidget {
  const _RecordingControls({
    required this.onCancel,
    required this.onStop,
    required this.onPause,
    this.isPaused = false,
    this.disabled = false,
  });
  final VoidCallback onCancel;
  final VoidCallback onStop;
  final VoidCallback onPause;
  final bool isPaused;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // cancel
        PressableScale(
          key: const Key('recordingCancelButton'),
          scale: 0.9,
          enabled: !disabled,
          onTap: disabled ? null : onCancel,
          child: Opacity(
            opacity: disabled ? 0.4 : 1.0,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: context.colors.surface,
                shape: BoxShape.circle,
                border: Border.all(color: context.colors.border2),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 22,
                color: context.colors.textMut,
              ),
            ),
          ),
        ),
        const SizedBox(width: 34),
        // stop
        PressableScale(
          key: const Key('recordingStopButton'),
          scale: 0.92,
          enabled: !disabled,
          onTap: disabled ? null : onStop,
          child: Opacity(
            opacity: disabled ? 0.5 : 1.0,
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: disabled ? context.colors.surface2 : AppColors.coral,
                shape: BoxShape.circle,
                boxShadow: disabled
                    ? null
                    : const [
                        BoxShadow(
                          color: Color(0x80CF6A5C),
                          blurRadius: 30,
                          offset: Offset(0, 10),
                        ),
                      ],
              ),
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: context.colors.bg,
                    borderRadius: BorderRadius.circular(7),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 34),
        // Pause / Fortsetzen
        PressableScale(
          key: const Key('recordingPauseButton'),
          scale: 0.9,
          enabled: !disabled,
          onTap: disabled ? null : onPause,
          child: Opacity(
            opacity: disabled ? 0.4 : 1.0,
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: isPaused
                    ? context.colors.accent.withValues(alpha: 0.16)
                    : context.colors.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isPaused
                      ? context.colors.accent.withValues(alpha: 0.5)
                      : context.colors.border2,
                ),
              ),
              child: Icon(
                isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                size: 24,
                color: isPaused
                    ? context.colors.accent
                    : context.colors.textMut,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
