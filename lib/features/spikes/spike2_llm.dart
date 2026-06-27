import 'dart:convert';
import 'package:disponere/core/theme/app_palette.dart';

import 'package:flutter/material.dart';
import 'package:flutter_gemma/flutter_gemma.dart';

import '../../core/theme/app_colors.dart';
import 'spike_widgets.dart';

// Qwen 2.5 0.5B Instruct — 500 MB, mehrsprachig, kein Auth nötig
// Quelle: litert-community (Google LiteRT offizielle Distribution)
const _modelUrl =
    'https://huggingface.co/litert-community/Qwen2.5-0.5B-Instruct'
    '/resolve/main/Qwen2.5-0.5B-Instruct_multi-prefill-seq_q8_ekv1280.task';
const _modelId =
    'Qwen2.5-0.5B-Instruct_multi-prefill-seq_q8_ekv1280.task';

const _testTranscript =
    'Ich hab heute mit meinem Chef gesprochen, der war mal wieder total '
    'überfordert. Abends dann noch beim Sport gewesen, Knie hat wieder '
    'gezwickt. Muss nächste Woche unbedingt die Steuererklärung fertig '
    'machen, hab das schon dreimal verschoben. Mama hat angerufen, '
    'sie kommt am Wochenende.';

enum _S2State { checking, idle, downloading, ready, running, done, error }

class Spike2LlmScreen extends StatefulWidget {
  const Spike2LlmScreen({super.key});

  @override
  State<Spike2LlmScreen> createState() => _Spike2LlmScreenState();
}

class _Spike2LlmScreenState extends State<Spike2LlmScreen> {
  _S2State _state = _S2State.checking;
  double _downloadProgress = 0;
  String _status = '';
  String _output = '';
  Duration? _duration;
  bool? _jsonValid;

  @override
  void initState() {
    super.initState();
    _checkModel();
  }

  void _setStateIfMounted(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  Future<void> _checkModel() async {
    try {
      final installed = await FlutterGemma.isModelInstalled(_modelId);
      _setStateIfMounted(() {
        _state = installed ? _S2State.ready : _S2State.idle;
        _status = installed ? 'Modell bereit (500 MB)' : '';
      });
    } catch (_) {
      _setStateIfMounted(() => _state = _S2State.idle);
    }
  }

  Future<void> _downloadModel() async {
    _setStateIfMounted(() {
      _state = _S2State.downloading;
      _downloadProgress = 0;
      _status = 'Verbinde …';
    });
    try {
      await FlutterGemma.installModel(modelType: ModelType.qwen)
          .fromNetwork(_modelUrl)
          .withProgress((int p) => _setStateIfMounted(() {
                _downloadProgress = p / 100.0;
                _status = '$p %';
              }))
          .install();
      _setStateIfMounted(() {
        _state = _S2State.ready;
        _status = 'Modell bereit (500 MB)';
      });
    } catch (e) {
      _setStateIfMounted(() {
        _state = _S2State.error;
        _status = 'Download-Fehler: $e';
      });
    }
  }

  Future<void> _runTest() async {
    _setStateIfMounted(() {
      _state = _S2State.running;
      _output = '';
      _jsonValid = null;
      _status = 'Modell wird geladen …';
    });

    final start = DateTime.now();
    InferenceModelSession? session;

    try {
      final model = await FlutterGemma.getActiveModel(
        maxTokens: 512,
        preferredBackend: PreferredBackend.cpu,
      );
      session = await model.createSession();

      _setStateIfMounted(() => _status = 'Generiere …');

      const prompt =
          'Bereinige diesen deutschen Sprachtranskript und teile ihn in '
          'einzelne, abgeschlossene Aussagen auf.\n'
          'Gib NUR valides JSON zurück, kein Text davor oder danach:\n'
          '{"statements": ["Aussage 1", "Aussage 2", ...]}\n\n'
          'Transkript: $_testTranscript';

      await session.addQueryChunk(Message.text(text: prompt, isUser: true));
      final stream = session.getResponseAsync();

      await for (final chunk in stream) {
        _setStateIfMounted(() => _output += chunk);
      }

      final elapsed = DateTime.now().difference(start);
      var jsonOk = false;
      try {
        final raw = _output.trim();
        // LLM könnte JSON in Markdown-Codeblock einwickeln — extrahieren
        final jsonStr = raw.contains('```')
            ? RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```').firstMatch(raw)?.group(1) ?? raw
            : raw;
        final parsed = jsonDecode(jsonStr);
        jsonOk = parsed is Map && parsed.containsKey('statements') &&
            (parsed['statements'] as List).isNotEmpty;
      } catch (_) {}

      _setStateIfMounted(() {
        _state = _S2State.done;
        _duration = elapsed;
        _jsonValid = jsonOk;
        _status = 'Fertig in ${elapsed.inMilliseconds} ms';
      });
    } catch (e) {
      _setStateIfMounted(() {
        _state = _S2State.error;
        _status = 'Fehler: $e';
      });
    } finally {
      await session?.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SpikeHeader(
            title: 'Spike 2 — LLM Cleanup',
            subtitle: 'Qwen 2.5 0.5B · flutter_gemma · Transkript → JSON',
          ),
          const SizedBox(height: 16),
          const SpikeInfoBanner(
            text: 'Modell: Qwen 2.5 0.5B Instruct (~500 MB)\n'
                'Quelle: litert-community (Googles offizielle LiteRT-Distribution)',
          ),
          const SizedBox(height: 20),
          _ModelCard(
            state: _state,
            progress: _downloadProgress,
            status: _status,
            onDownload: _downloadModel,
          ),
          if (_state == _S2State.error) ...[
            const SizedBox(height: 12),
            SpikeStatusBox(text: _status),
          ],
          if (_state == _S2State.ready || _state == _S2State.running ||
              _state == _S2State.done) ...[
            const SizedBox(height: 20),
            SpikeCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Test-Transkript',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                        color: context.colors.textMut)),
                const SizedBox(height: 8),
                Text(_testTranscript,
                    style: TextStyle(fontSize: 13, height: 1.5, color: context.colors.text2)),
              ]),
            ),
          ],
          if (_state == _S2State.ready)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: SpikePrimaryButton(
                label: 'Cleanup starten',
                icon: Icons.auto_fix_high_rounded,
                onTap: _runTest,
              ),
            ),
          if (_state == _S2State.running) ...[
            const SizedBox(height: 20),
            SpikeCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2,
                          color: context.colors.accent)),
                  const SizedBox(width: 10),
                  Text('Generiert …',
                      style: TextStyle(fontSize: 13, color: context.colors.textMut)),
                ]),
                if (true) ...[
                  const SizedBox(height: 12),
                  Builder(builder: (ctx) {
                    // nur anzeigen wenn Ausgabe vorhanden
                    if (_output.isEmpty) return const SizedBox.shrink();
                    return SelectableText(_output,
                        style: TextStyle(fontSize: 11, height: 1.5,
                            color: context.colors.textSoft, fontFamily: 'monospace'));
                  }),
                ],
              ]),
            ),
          ],
          if (_state == _S2State.done) ...[
            const SizedBox(height: 20),
            _ResultCard(
              output: _output,
              jsonValid: _jsonValid ?? false,
              duration: _duration,
            ),
            const SizedBox(height: 12),
            SpikePrimaryButton(
              label: 'Erneut testen',
              icon: Icons.refresh_rounded,
              onTap: _runTest,
            ),
            const SizedBox(height: 20),
            _ChecklistCard(),
          ],
        ],
      ),
    );
  }
}

// ── Sub-Widgets ─────────────────────────────────────────────────────────────

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.state,
    required this.progress,
    required this.status,
    required this.onDownload,
  });
  final _S2State state;
  final double progress;
  final String status;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final isReady = state == _S2State.ready || state == _S2State.running ||
        state == _S2State.done;
    final isChecking = state == _S2State.checking;

    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(
            isReady ? Icons.check_circle_rounded
                : isChecking ? Icons.hourglass_empty_rounded
                : Icons.download_rounded,
            size: 18,
            color: isReady ? AppColors.offlineGreen : context.colors.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isChecking ? 'Prüfe Modell …'
                  : isReady ? 'Modell bereit'
                  : 'Modell herunterladen',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                  color: context.colors.text),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          'huggingface.co/litert-community/Qwen2.5-0.5B-Instruct',
          style: TextStyle(fontSize: 11, color: context.colors.textDim),
        ),
        if (state == _S2State.downloading) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress > 0 ? progress : null,
              backgroundColor: context.colors.border,
              color: context.colors.accent,
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),
          Text(status,
              style: TextStyle(fontSize: 11, color: context.colors.textMut)),
        ],
        if (isReady && status.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(status,
              style: TextStyle(fontSize: 11, color: context.colors.textDim)),
        ],
        if (state == _S2State.idle) ...[
          const SizedBox(height: 14),
          SpikePrimaryButton(
            label: 'Herunterladen (~500 MB)',
            onTap: onDownload,
          ),
        ],
      ]),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.output,
    required this.jsonValid,
    required this.duration,
  });
  final String output;
  final bool jsonValid;
  final Duration? duration;

  @override
  Widget build(BuildContext context) {
    return SpikeCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Ergebnis',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                  color: context.colors.text)),
          const Spacer(),
          if (duration != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: context.colors.greenSurf,
                border: Border.all(color: context.colors.greenBorder),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('${duration!.inMilliseconds} ms',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                      color: AppColors.offlineGreen)),
            ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Icon(
            jsonValid ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 16,
            color: jsonValid ? AppColors.offlineGreen : AppColors.coral,
          ),
          const SizedBox(width: 6),
          Text(
            jsonValid ? 'JSON valide & statements vorhanden' : 'JSON ungültig oder kein statements-Key',
            style: TextStyle(
              fontSize: 13,
              color: jsonValid ? AppColors.offlineGreen : AppColors.coral,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.colors.inset,
            border: Border.all(color: context.colors.border),
            borderRadius: BorderRadius.circular(10),
          ),
          child: SelectableText(
            output.isEmpty ? '(keine Ausgabe)' : output,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: output.isEmpty ? context.colors.textFaint : context.colors.textSoft,
              fontFamily: 'monospace',
            ),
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
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600,
                color: context.colors.text)),
        const SizedBox(height: 12),
        ...[
          'JSON parsebar ohne try/catch?',
          'Aussagen sinnvoll getrennt (1 Gedanke = 1 Aussage)?',
          'Keine Halluzinationen / erfundene Inhalte?',
          'Latenz: < 10 Sek / 10–30 Sek / > 30 Sek?',
          'RAM-Anstieg akzeptabel?',
          'Gerät warm während Inferenz?',
        ].map((t) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('□  ', style: TextStyle(color: context.colors.textDim, fontSize: 14)),
            Expanded(child: Text(t,
                style: TextStyle(fontSize: 13, height: 1.4,
                    color: context.colors.text2))),
          ]),
        )),
      ]),
    );
  }
}
