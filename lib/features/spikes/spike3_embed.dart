import 'dart:io';
import 'package:disponere/core/theme/app_palette.dart';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_sentencepiece_tokenizer/dart_sentencepiece_tokenizer.dart';
import 'package:flutter/material.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_colors.dart';
import 'spike_widgets.dart';

// ── Modell ───────────────────────────────────────────────────────────────────
// multilingual-e5-small (ONNX int8) — mehrsprachig (inkl. Deutsch), 384 Dim,
// MIT-Lizenz, KEIN Token/Auth. Quelle: intfloat/multilingual-e5-small (Original-
// Autor, Microsoft-Research). Läuft über onnxruntime (libonnxruntime.so ist via
// sherpa bereits auf allen Zielgeräten, auch Android 10 / Galaxy S9).
// Bewusst NICHT EmbeddingGemma/LiteRT: dessen libLiteRtLm.so braucht Android 12+.
const _modelUrl =
    'https://huggingface.co/intfloat/multilingual-e5-small'
    '/resolve/main/onnx/model_qint8_avx512_vnni.onnx';
const _tokenizerUrl =
    'https://huggingface.co/intfloat/multilingual-e5-small'
    '/resolve/main/onnx/tokenizer.json';
const _modelFile = 'e5_small_int8.onnx';
const _tokenizerFile = 'e5_tokenizer.json';

// e5 erwartet Präfixe: "query:" für Suchanfragen, "passage:" für Dokumente.
// Klassifikation = Aussage (query) gegen Kategorie-Beschreibung (passage).
String _asQuery(String t) => 'query: $t';
String _asPassage(String t) => 'passage: $t';

// ── Architektur (docs/Implementierung Teil 7) ────────────────────────────────
// 1. Kategorie-Beschreibung einbetten → Prototyp-Vektor (passage).
// 2. Aussage einbetten (query).
// 3. Höchste Cosine-Ähnlichkeit = Zuordnung. Confidence = Gap Top-1↔Top-2.
// Embeddings sind deterministisch & pro Text unabhängig → kein LLM-Bias.

const _categories = [
  'Beruf & Arbeit',
  'Familie',
  'Finanzen',
  'Körper & Gesundheit',
  'Mentale Gesundheit',
  'Beziehungen',
  'Alltag & Sonstiges',
];

const _categoryDescriptions = {
  'Beruf & Arbeit':
      'Arbeit und Beruf: Job, Chef, Vorgesetzte, Kollegen, Meetings, Projekte, '
      'Deadlines, Büro, Karriere, beruflicher Druck am Arbeitsplatz.',
  'Familie':
      'Familie: Eltern, Mutter, Vater, Geschwister, Kinder, Großeltern, '
      'Verwandte, Familienbesuche, das Zuhause bei der Familie.',
  'Finanzen':
      'Finanzen und Geld: Konto, Kontostand, Rechnungen, Steuern, Schulden, '
      'Miete, Sparen, Ausgaben, finanzielle Sorgen.',
  'Körper & Gesundheit':
      'Körperliche Gesundheit: Schlaf, Müdigkeit, Schmerzen, Rücken, Sport, '
      'Bewegung, Krankheit, Arztbesuch, körperliche Energie und Fitness.',
  'Mentale Gesundheit':
      'Mentale und seelische Verfassung: Stimmung, Gefühle, Traurigkeit, '
      'Weinen, innere Leere, Antriebslosigkeit, Angst, Stress, psychisches Befinden.',
  'Beziehungen':
      'Partnerschaft und Beziehungen: Partner, Partnerin, Freund, Freundin, '
      'Liebe, Streit in der Beziehung, Dating, Freundschaften.',
  'Alltag & Sonstiges':
      'Alltag und Erledigungen: Haushalt, Wäsche, Aufräumen, Einkaufen, '
      'Putzen, Termine, alltägliche Aufgaben, Sonstiges.',
};

const _catColors = {
  'Beruf & Arbeit': AppColors.catWork,
  'Körper & Gesundheit': AppColors.catBody,
  'Familie': AppColors.catFamily,
  'Finanzen': AppColors.catFinance,
  'Alltag & Sonstiges': AppColors.catMisc,
  'Mentale Gesundheit': AppColors.catMentalHealth,
  'Beziehungen': AppColors.catRelations,
};

const _testCases = [
  (text: 'Mein Chef hat mich heute richtig unter Druck gesetzt.', expected: 'Beruf & Arbeit'),
  (text: 'Ich hab kaum geschlafen, bin total gerädert.', expected: 'Körper & Gesundheit'),
  (text: 'Mama ruft schon wieder dreimal täglich an.', expected: 'Familie'),
  (text: 'Der Kontostand macht mir langsam echt Sorgen.', expected: 'Finanzen'),
  (text: 'Muss noch Wäsche waschen und Küche aufräumen.', expected: 'Alltag & Sonstiges'),
  (text: 'Hab heute viel geweint, ohne wirklichen Grund.', expected: 'Mentale Gesundheit'),
  (text: 'Meine Freundin und ich streiten uns die ganze Zeit.', expected: 'Beziehungen'),
  (text: 'Das Projekt läuft super, Präsentation war top.', expected: 'Beruf & Arbeit'),
  (text: 'Rücken tut weh seit dem Umzug letztes Wochenende.', expected: 'Körper & Gesundheit'),
  (text: 'Ich fühle mich seit Wochen leer und antriebslos.', expected: 'Mentale Gesundheit'),
];

double _cosine(List<double> a, List<double> b) {
  var dot = 0.0;
  final n = math.min(a.length, b.length);
  for (var i = 0; i < n; i++) {
    dot += a[i] * b[i];
  }
  return dot; // Vektoren sind bereits L2-normalisiert → Dot = Cosine
}

class _Scored {
  const _Scored(this.category, this.confidence);
  final String category;
  final double confidence;
}

enum _S3State { idle, downloading, ready, running, done, error }

class Spike3EmbedScreen extends StatefulWidget {
  const Spike3EmbedScreen({super.key});

  @override
  State<Spike3EmbedScreen> createState() => _Spike3EmbedScreenState();
}

class _Spike3EmbedScreenState extends State<Spike3EmbedScreen> {
  _S3State _state = _S3State.idle;
  String _status = '';
  double _modelProgress = 0;
  double _tokenizerProgress = 0;

  final List<String?> _detected = List.filled(10, null);
  final List<double?> _confidences = List.filled(10, null);
  int? _hits;
  Duration? _totalDuration;

  static bool _ortInitialized = false;
  OrtSession? _session;
  SentencePieceTokenizer? _tokenizer;
  Map<String, List<double>>? _prototypes;

  void _setStateIfMounted(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  void dispose() {
    _session?.release();
    super.dispose();
  }

  // ── Download (ungated, kein Token) ─────────────────────────────────────────
  Future<File> _download(
    String url,
    String filename,
    void Function(double) onProgress,
  ) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/$filename');
    if (await file.exists() && await file.length() > 0) {
      onProgress(1.0);
      return file; // schon lokal — überspringen
    }
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close(); // folgt Redirects (HF → CDN) automatisch
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode} für $filename');
      }
      final total = resp.contentLength;
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in resp) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress(received / total);
      }
      await sink.flush();
      await sink.close();
      return file;
    } finally {
      client.close();
    }
  }

  Future<void> _prepareModel() async {
    _setStateIfMounted(() {
      _state = _S3State.downloading;
      _modelProgress = 0;
      _tokenizerProgress = 0;
      _status = 'Lade Tokenizer …';
    });
    try {
      final tokFile = await _download(_tokenizerUrl, _tokenizerFile,
          (p) => _setStateIfMounted(() => _tokenizerProgress = p));
      _setStateIfMounted(() => _status = 'Lade Modell (~118 MB) …');
      final modelFile = await _download(_modelUrl, _modelFile,
          (p) => _setStateIfMounted(() {
                _modelProgress = p;
                _status = 'Modell ${(p * 100).round()} %';
              }));

      _setStateIfMounted(() => _status = 'Initialisiere Tokenizer & ONNX …');
      _tokenizer = await TokenizerJsonLoader.fromJsonFile(tokFile.path);

      if (!_ortInitialized) {
        OrtEnv.instance.init();
        _ortInitialized = true;
      }
      final opts = OrtSessionOptions()..setIntraOpNumThreads(2);
      _session = OrtSession.fromFile(modelFile, opts);

      _setStateIfMounted(() {
        _state = _S3State.ready;
        _status = 'Bereit · e5-small (384 Dim)';
      });
    } catch (e) {
      _setStateIfMounted(() {
        _state = _S3State.error;
        _status = 'Fehler: $e';
      });
    }
  }

  // ── Embedding: tokenisieren → ONNX → Mean-Pooling → L2-Norm ─────────────────
  List<double> _embed(String text) {
    final enc = _tokenizer!.encode(text, addSpecialTokens: true);
    final len = enc.ids.length;
    final ids = Int64List.fromList(enc.ids);
    final maskInts = List<int>.generate(len, (i) => enc.attentionMask[i]);
    final mask = Int64List.fromList(maskInts);

    final idsT = OrtValueTensor.createTensorWithDataList(ids, [1, len]);
    final maskT = OrtValueTensor.createTensorWithDataList(mask, [1, len]);
    final inputs = <String, OrtValue>{
      'input_ids': idsT,
      'attention_mask': maskT,
    };
    OrtValueTensor? typeT;
    if (_session!.inputNames.contains('token_type_ids')) {
      typeT = OrtValueTensor.createTensorWithDataList(Int64List(len), [1, len]);
      inputs['token_type_ids'] = typeT;
    }

    final runOpts = OrtRunOptions();
    final outputs = _session!.run(runOpts, inputs);
    try {
      // last_hidden_state: [1, len, dim]
      final out = outputs[0]!.value as List;
      final seq = out[0] as List; // [len, dim]
      final dim = (seq[0] as List).length;
      final pooled = List<double>.filled(dim, 0.0);
      var count = 0;
      for (var t = 0; t < seq.length; t++) {
        if (maskInts[t] == 0) continue;
        final row = seq[t] as List;
        for (var d = 0; d < dim; d++) {
          pooled[d] += (row[d] as num).toDouble();
        }
        count++;
      }
      if (count == 0) count = 1;
      var norm = 0.0;
      for (var d = 0; d < dim; d++) {
        pooled[d] /= count;
        norm += pooled[d] * pooled[d];
      }
      norm = math.sqrt(norm) + 1e-12;
      for (var d = 0; d < dim; d++) {
        pooled[d] /= norm;
      }
      return pooled;
    } finally {
      idsT.release();
      maskT.release();
      typeT?.release();
      runOpts.release();
      for (final o in outputs) {
        o?.release();
      }
    }
  }

  Future<void> _buildPrototypes() async {
    final map = <String, List<double>>{};
    for (final cat in _categories) {
      _setStateIfMounted(() => _status = 'Bette Kategorie ein: $cat');
      await Future<void>.delayed(Duration.zero); // UI atmen lassen
      map[cat] = _embed(_asPassage(_categoryDescriptions[cat]!));
    }
    _prototypes = map;
  }

  _Scored _classify(List<double> v) {
    final scored = _prototypes!.entries
        .map((e) => (e.key, _cosine(v, e.value)))
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final gap = scored.length > 1 ? scored[0].$2 - scored[1].$2 : 1.0;
    return _Scored(scored.first.$1, gap);
  }

  Future<void> _runAll() async {
    _setStateIfMounted(() {
      _state = _S3State.running;
      _status = 'Bilde Kategorie-Prototypen …';
      for (var i = 0; i < 10; i++) {
        _detected[i] = null;
        _confidences[i] = null;
      }
      _hits = null;
      _totalDuration = null;
    });

    try {
      final start = DateTime.now();
      if (_prototypes == null) await _buildPrototypes();

      var hits = 0;
      for (var i = 0; i < _testCases.length; i++) {
        _setStateIfMounted(() => _status = 'Klassifiziere ${i + 1}/10 …');
        await Future<void>.delayed(Duration.zero);
        final v = _embed(_asQuery(_testCases[i].text));
        final result = _classify(v);
        if (result.category == _testCases[i].expected) hits++;
        _setStateIfMounted(() {
          _detected[i] = result.category;
          _confidences[i] = result.confidence;
        });
      }

      final elapsed = DateTime.now().difference(start);
      _setStateIfMounted(() {
        _state = _S3State.done;
        _hits = hits;
        _totalDuration = elapsed;
        _status = '$hits/10 richtig';
      });
    } catch (e) {
      _setStateIfMounted(() {
        _state = _S3State.error;
        _status = 'Fehler: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _state == _S3State.ready ||
        _state == _S3State.running ||
        _state == _S3State.done;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SpikeHeader(
            title: 'Spike 3 — Sortierung',
            subtitle: 'multilingual-e5-small (ONNX) · Cosine → Kategorie',
          ),
          const SizedBox(height: 16),
          const SpikeInfoBanner(
            text: 'Klassifikation = Embeddings + Cosine-Ähnlichkeit (Doc Teil 7).\n'
                'e5-small int8 (MIT, kein Token) über onnxruntime — läuft auch auf '
                'Android 10. Confidence = Abstand Top-1↔Top-2 → klein = „nachfragen".',
          ),
          const SizedBox(height: 20),

          if (!ready) ...[
            _DownloadCard(
              state: _state,
              modelProgress: _modelProgress,
              tokenizerProgress: _tokenizerProgress,
              status: _status,
              onDownload: _prepareModel,
            ),
            if (_state == _S3State.error) ...[
              const SizedBox(height: 12),
              SpikeStatusBox(text: _status),
            ],
          ],

          if (_state == _S3State.ready) ...[
            SpikeStatusBox(text: _status),
            const SizedBox(height: 12),
            SpikePrimaryButton(
              label: 'Alle 10 klassifizieren',
              icon: Icons.label_rounded,
              onTap: _runAll,
            ),
          ],

          if (_state == _S3State.running) ...[
            SpikeCard(
              child: Row(children: [
                SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2,
                        color: context.colors.accent)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_status,
                      style: TextStyle(fontSize: 13, color: context.colors.textMut)),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ],

          if (_hits != null) ...[
            _HitSummary(hits: _hits!, total: 10, duration: _totalDuration),
            const SizedBox(height: 12),
            SpikePrimaryButton(
              label: 'Erneut testen',
              icon: Icons.refresh_rounded,
              onTap: _runAll,
            ),
            const SizedBox(height: 12),
          ],

          if (ready) ...[
            const SizedBox(height: 4),
            ..._testCases.asMap().entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TestCaseRow(
                text: e.value.text,
                expected: e.value.expected,
                detected: _detected[e.key],
                confidence: _confidences[e.key],
              ),
            )),
          ],
        ],
      ),
    );
  }
}

// ── Sub-Widgets ──────────────────────────────────────────────────────────────

class _DownloadCard extends StatelessWidget {
  const _DownloadCard({
    required this.state,
    required this.modelProgress,
    required this.tokenizerProgress,
    required this.status,
    required this.onDownload,
  });
  final _S3State state;
  final double modelProgress;
  final double tokenizerProgress;
  final String status;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final downloading = state == _S3State.downloading;
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.download_rounded, size: 18, color: context.colors.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text('multilingual-e5-small (ONNX int8) · ~123 MB',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                    color: context.colors.text)),
          ),
        ]),
        const SizedBox(height: 4),
        Text('huggingface.co/intfloat/multilingual-e5-small · MIT, kein Token',
            style: TextStyle(fontSize: 11, color: context.colors.textDim)),
        if (downloading) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: modelProgress > 0 ? modelProgress : null,
              backgroundColor: context.colors.border,
              color: context.colors.accent,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Text(status, style: TextStyle(fontSize: 11, color: context.colors.textMut)),
        ] else ...[
          const SizedBox(height: 14),
          SpikePrimaryButton(
            label: 'Herunterladen & laden',
            icon: Icons.download_rounded,
            onTap: onDownload,
          ),
        ],
      ]),
    );
  }
}

class _HitSummary extends StatelessWidget {
  const _HitSummary({required this.hits, required this.total, this.duration});
  final int hits;
  final int total;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    final pct = (hits / total * 100).round();
    final ok = pct >= 70;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: ok ? context.colors.greenSurf : context.colors.coralSurf,
        border: Border.all(color: ok ? context.colors.greenBorder : context.colors.coralBorder),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Icon(ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
            color: ok ? AppColors.offlineGreen : AppColors.coral),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$hits/$total richtig ($pct%)',
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600,
                    color: ok ? AppColors.offlineGreen : AppColors.coral)),
            Text(
              '${ok ? 'Embeddings tragen für Phase 1' : 'Schwellen / Beschreibungen anpassen'}'
              '${duration != null ? ' · ${duration!.inMilliseconds} ms gesamt' : ''}',
              style: TextStyle(fontSize: 12, color: context.colors.textMut)),
          ]),
        ),
      ]),
    );
  }
}

class _TestCaseRow extends StatelessWidget {
  const _TestCaseRow({
    required this.text,
    required this.expected,
    required this.detected,
    required this.confidence,
  });
  final String text;
  final String expected;
  final String? detected;
  final double? confidence;

  @override
  Widget build(BuildContext context) {
    final isCorrect = detected != null && detected == expected;
    final isPending = detected == null;
    final expectedColor = _catColors[expected] ?? context.colors.textDim;
    final lowConf = confidence != null && confidence! < 0.05;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border.all(
          color: isPending
              ? context.colors.border
              : isCorrect ? context.colors.greenBorder : context.colors.coralBorder,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(text,
            style: TextStyle(fontSize: 14, height: 1.4, color: context.colors.text)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          _CatBadge(label: expected, color: expectedColor, prefix: 'Soll'),
          if (detected != null && !isPending)
            _CatBadge(
              label: detected!,
              color: isCorrect ? AppColors.offlineGreen : AppColors.coral,
              prefix: isCorrect ? '✓' : '✗',
            ),
          if (confidence != null)
            _ConfBadge(gap: confidence!, low: lowConf),
          if (isPending)
            SizedBox(width: 12, height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.5,
                    color: context.colors.textDim)),
        ]),
      ]),
    );
  }
}

class _CatBadge extends StatelessWidget {
  const _CatBadge({required this.label, required this.color, required this.prefix});
  final String label;
  final Color color;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$prefix $label',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

class _ConfBadge extends StatelessWidget {
  const _ConfBadge({required this.gap, required this.low});
  final double gap;
  final bool low;

  @override
  Widget build(BuildContext context) {
    final color = low ? AppColors.coral : context.colors.textDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.colors.inset,
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('${low ? '⚠ ' : ''}Δ ${gap.toStringAsFixed(3)}',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
    );
  }
}
