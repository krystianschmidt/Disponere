import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dart_sentencepiece_tokenizer/dart_sentencepiece_tokenizer.dart';
import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/services/classifier.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:onnxruntime/onnxruntime.dart';
import 'package:path_provider/path_provider.dart';

// multilingual-e5-BASE (ONNX int8) — MIT-Lizenz, kein Token, mehrsprachig inkl.
// Deutsch, 768 Dim. Quelle: intfloat/multilingual-e5-base (HuggingFace). (Der
// Phase-0-Spike nutzte e5-small; Phase 1 auf base hochskaliert — s. Kommentar unten.)
// Bewusst NICHT EmbeddingGemma/LiteRT: dessen libLiteRtLm.so braucht Android
// 12+ (_Unwind_Resume@LIBC_R) — crasht auf Galaxy S9 (Android 10). Details:
// docs/konzept/Spike-Ergebnisse_Phase0.md § Modell-Pivot.
// e5-base (768 Dim). e5-large (1024) wurde am Gold-Set gemessen und war SCHLECHTER
// (73 % vs 80 % Treffer) bei +270 MB — daher bewusst base. small (384) trennte zu
// schwach. Gleiche int8-Variante, XLM-R-Tokenizer, dimensionsunabhängiger Code.
const _modelUrl = 'https://huggingface.co/intfloat/multilingual-e5-base'
    '/resolve/main/onnx/model_qint8_avx512_vnni.onnx';
const _tokenizerUrl = 'https://huggingface.co/intfloat/multilingual-e5-base'
    '/resolve/main/onnx/tokenizer.json';
const _modelFile = 'e5_base_int8.onnx';
const _tokenizerFile = 'e5_base_tokenizer.json';

// Mindestgrößen — fängt abgebrochene/korrupte Downloads ab (sonst „Protobuf
// parsing failed" beim Laden). e5-base int8 ≈ 266 MB, tokenizer.json ≈ 17 MB.
const _minSizes = <String, int>{
  _modelFile: 200 * 1024 * 1024,
  _tokenizerFile: 1 * 1024 * 1024,
};

// e5 erwartet Präfixe: "query:" für Suchanfragen, "passage:" für Dokumente.
String _q(String t) => 'query: $t';
String _p(String t) => 'passage: $t';

// „Neutral"-Referenz: typische Floskeln/Begrüßungen/Füllsätze. Daraus bildet
// warmUp einen Centroid. Ein Satz wird nur einer Kategorie zugeordnet, wenn er
// dieser Kategorie ÄHNLICHER ist als der neutralen Referenz (relative
// Entscheidung statt absoluter Schwelle — die hat bei e5 nicht getrennt).
// Bewusst ANDERE Formulierungen als die Test-Neutralfälle (faire Generalisierung).
// Enthält auch Tagebuch-Rahmung/Meta-Narration (Begrüßung, „ich spreche jetzt
// ins Mikro" …) — diese trugen keine Kategorie, rutschten aber ohne Referenz
// knapp über die Marge auf Zufalls-Kategorien. Paraphrasen der echten
// Geräte-Sätze; Originale im Neutral-Testset (test_data.dart).
// Die Sätze leben pro Sprache in core/lang/language_config.dart
// (neutralExamples) — die deutschen dort byte-identisch zum früheren Stand.

// Mindest-Vorsprung (score − neutralScore) der besten Kategorie gegenüber der
// neutralen Referenz, ab dem eingeordnet wird. Am Gold-Set per Margen-Sweep
// kalibriert (Stand: entschärfter Finanzen-Prototyp + Meta-Neutral-Beispiele).
// Bewusst niedrig (mehr Recall): auch bedeutungsvolle Sätze OHNE Kategorie-Wort
// sollen eingeordnet werden (z.B. „Heute fühle ich mich sehr schlecht" → Mentale
// Gesundheit, Vorsprung nur 0.0047). Bei ~0.003–0.006 bleibt die neutrale
// Ablehnung bei 100 %; darunter fallen neutrale Sätze durch. 0.004 = Recall-nah
// mit Sicherheitsabstand zum Neutral-Cliff. Re-validierbar via
// integration_test/classifier_real_test.dart (Sweep-Tabelle im Report).
const kNeutralMargin = 0.004;

/// Höhere Neutral-Marge NUR für Finanzen. Finanzen ist eine ENGE, konkrete
/// Kategorie (Geld/Rechnung/Konto/Gehalt). Abstrakte „Ich muss … [Verpflichtung]"-
/// Reflexionssätze teilen die Verpflichtungsstruktur mit Finanzens Geld-Sätzen und
/// kippten am Gerät (int8-ONNX-Drift) knapp auf Finanzen, obwohl kein Geldbezug da
/// war (Geräte-Log-Befund 2026-07-08: 9 Fehltreffer, Margen 0,004–0,019). Echte
/// Geldsätze schlagen Neutral am Gerät klar deutlicher (≈0,015+), abstrakte
/// Fehltreffer meist nur 0,004–0,009 → dieser Boden fängt das Gros ab, ohne echte
/// Geld-Einordnungen zu verlieren. NUR Finanzen — kein globaler Eingriff (der
/// würde Recall in allen Kategorien kosten). Vom Nutzer bewusst gewählt (0,009).
const kFinanzenNeutralMargin = 0.009;

/// Die Finanz-Kategorie in allen App-Sprachen (lokalisierte Default-Seeds) —
/// für die strengere Finanzen-Marge. Nutzer-Umbenennungen hebeln den Boden aus
/// (bewusst: die Marge gehört zur DEFAULT-Kategorie, nicht zum Namen an sich).
const kFinanceCategoryNames = {
  'Finanzen', 'Finances', 'Finanzas', 'Finanze', 'Finanças',
};

/// Neutral-Vorsprung, den [categoryName] mindestens braucht, um eingeordnet zu
/// werden. Finanzen strenger (siehe [kFinanzenNeutralMargin]); sonst der
/// optionale Sprach-Override ([LanguageConfig.neutralMargin]) bzw. die globale
/// [kNeutralMargin]. Für Deutsch ist der Override null → unverändert.
double neutralMarginFor(String categoryName, [String language = 'de']) =>
    kFinanceCategoryNames.contains(categoryName)
        ? kFinanzenNeutralMargin
        : (languageConfigFor(language).neutralMargin ?? kNeutralMargin);

/// Prototyp-Text einer Kategorie. Für die App-Defaults ist das die handgetunte
/// [Category.description] (mehrere Beispielsätze). **Nutzer-angelegte** Kategorien
/// haben keine solche Beschreibung (`description == ''`) → der Prototyp wird aus
/// **Name + Unterkategorien** abgeleitet. Dadurch klassifiziert eine neue
/// Kategorie sofort, und das Bearbeiten von Name/Subs verschiebt ihren Prototyp.
/// Rein & deterministisch → host-testbar (kein ONNX nötig).
String prototypeTextFor(Category c) {
  if (c.description.trim().isNotEmpty) return c.description;
  return [c.name, ...c.subcategories]
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .join('. ');
}

/// Prototyp-Text in der AUFNAHME-Sprache [language]. Ist [c] eine unveränderte
/// Default-Kategorie, wird ihr **nativer** Prototyp in [language] genutzt
/// ([nativeDefaultDescription]) → e5 klassifiziert gleichsprachig (Query + Prototyp
/// + Neutral in einer Sprache), was die non-de-Über-Ablehnung behebt (WP-1).
/// Umbenannte/eigene Kategorien fallen auf den bisherigen (cross-lingualen)
/// Prototyp zurück. Für [language] == Seed-Sprache ist das Ergebnis IDENTISCH zu
/// [prototypeTextFor] → Deutsch (de-Seed, de-Aufnahme) bleibt byte-identisch.
///
/// TODO(phase3): Der Fallback ist die bekannte Lücke — für EIGENE/umbenannte
/// Kategorien (und deren Unterkategorien) bleibt der Prototyp in der App-Sprache,
/// während Query+Neutral in der Aufnahme-Sprache liegen → dieselbe
/// Same-Language-Asymmetrie wie im Geräte-Befund 2026-07-11 (Über-Ablehnung/
/// Fehltreffer). Sobald Kategorien dynamisch/frei anlegbar sind (Mockup „Themen"),
/// brauchen auch sie NATIVE Prototypen pro Sprache (LLM-generierte Beispielsätze
/// oder übersetzte Beschreibung, pro Sprache gecacht). Plan + Skizze:
/// docs/phase2/Mehrsprachigkeit_Plan.md § „Backlog (Phase 3) — dynamische Kategorien".
String prototypeTextForLanguage(Category c, String language) =>
    nativeDefaultDescription(c.description, language) ?? prototypeTextFor(c);

class EmbeddingClassifier implements Classifier {
  // OrtEnv darf über die gesamte App-Laufzeit nur einmal initialisiert werden.
  // sherpa_onnx nutzt dieselbe libonnxruntime.so (1.24.3, via jniLibs).
  static bool _ortInitialized = false;

  OrtSession? _session;
  SentencePieceTokenizer? _tokenizer;

  // category.id → L2-normalisierter Prototyp-Vektor (384 Dim)
  final Map<String, List<double>> _prototypes = {};

  // Centroid neutraler Floskeln — Referenz für „nicht einordnen".
  List<double>? _neutralProto;

  // Signatur der Kategorien, für die _prototypes gebaut wurden — erkennt
  // veralteten Cache. Enthält Name/Beschreibung/Unterkategorien, nicht nur die
  // ID-Menge, damit eine bearbeitete oder neue Kategorie neu eingebettet wird.
  String? _protoSig;

  static String _signature(List<Category> cats) => cats
      .map((c) => '${c.id}|${c.name}|${c.description.hashCode}|${c.subcategories.join(",")}')
      .join('¶');

  /// Prüft ob beide Modelldateien lokal (und vollständig) vorhanden sind.
  Future<bool> isAvailable() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return _fileValid('${dir.path}/$_modelFile', _modelFile) &&
          _fileValid('${dir.path}/$_tokenizerFile', _tokenizerFile);
    } catch (_) {
      return false;
    }
  }

  /// Lädt nur die Modelldateien herunter, ohne ONNX-Session zu initialisieren.
  /// Die Session wird beim ersten warmUp() lazily gestartet.
  Future<void> ensureDownloaded() async {
    await _download(_modelUrl, _modelFile);
    await _download(_tokenizerUrl, _tokenizerFile);
  }

  /// Löscht alte e5-Modell-/Tokenizer-Dateien (z.B. small/large von früher),
  /// behält nur die aktuellen. Gibt Speicher frei nach einem Modellwechsel.
  Future<void> cleanupOldModels() async {
    try {
      final dir = await getApplicationSupportDirectory();
      const keep = {_modelFile, _tokenizerFile};
      for (final e in dir.listSync()) {
        if (e is File) {
          final name = e.path.split(Platform.pathSeparator).last;
          if (name.startsWith('e5_') && !keep.contains(name)) {
            e.deleteSync();
            debugPrint('[Cleanup] alte e5-Datei gelöscht: $name');
          }
        }
      }
    } catch (_) {/* best-effort */}
  }

  static bool _fileValid(String path, String name) {
    final f = File(path);
    if (!f.existsSync()) return false;
    return f.lengthSync() >= (_minSizes[name] ?? 1);
  }

  @override
  Future<void> warmUp(List<Category> categories,
      {String language = 'de'}) async {
    await _ensureLoaded();

    // Sprache in der Signatur: ein Sprachwechsel baut die (sprach-spezifische)
    // Neutral-Referenz UND die nativen Kategorie-Prototypen neu — sonst bliebe der
    // alte Centroid gecacht. Prototyp-Text = f(Beschreibung [im _signature],
    // language) → beide sind im Schlüssel, Cache bleibt korrekt.
    final sig = '$language¶${_signature(categories)}';
    if (sig == _protoSig) return; // aktuell (inkl. Name/Subs/Beschreibung + Sprache)

    _prototypes.clear();
    for (final cat in categories) {
      // NATIV (WP-1): Default-Kategorien werden mit ihrem Prototyp in der
      // AUFNAHME-Sprache eingebettet → gleichsprachig zu Query + Neutral.
      _prototypes[cat.id] =
          _embedPrototype(prototypeTextForLanguage(cat, language));
      // Mikro-Yield: hält den Event-Loop während des CPU-intensiven Bettenens offen
      await Future<void>.delayed(Duration.zero);
    }
    _neutralProto =
        _embedPrototype(languageConfigFor(language).neutralExamples);
    await Future<void>.delayed(Duration.zero);
    _protoSig = sig;
  }

  @override
  Future<Result<ClassificationResult>> classify(
    String statement,
    List<Category> categories, {
    String language = 'de',
  }) async {
    try {
      // Immer warmUp: baut die Prototypen nur neu, wenn sich die Kategorien
      // (Name/Beschreibung/Subs) geändert haben — sonst früher Return. So greift
      // eine neu angelegte/bearbeitete Kategorie ohne separaten Aufruf.
      await warmUp(categories, language: language);
      if (_prototypes.isEmpty) {
        return Err(StateError('Keine Kategorie-Prototypen — warmUp() aufrufen'));
      }

      final v = _embed(_q(statement));

      final scored = _prototypes.entries
          .map((e) => (e.key, _dot(v, e.value)))
          .toList()
        ..sort((a, b) => b.$2.compareTo(a.$2));

      final topScore = scored.first.$2;
      final neutralScore =
          _neutralProto == null ? 0.0 : _dot(v, _neutralProto!);

      // Diagnose: Top-3-Kategorien + neutrale Referenz.
      final top3 = scored.take(3).map((e) {
        final name = categories.where((c) => c.id == e.$1).firstOrNull?.name ?? e.$1;
        return '$name=${e.$2.toStringAsFixed(4)}';
      }).join(' | ');
      debugPrint('[Classify] $top3 | NEUTRAL=${neutralScore.toStringAsFixed(4)}');

      final gap = scored.length > 1 ? scored[0].$2 - scored[1].$2 : 1.0;
      // Nur einordnen, wenn die beste Kategorie der neutralen Referenz
      // hinreichend voraus ist. Neutrale Floskeln sind dem Neutral-Centroid
      // ähnlicher als jeder Kategorie → bleiben unkategorisiert. Finanzen braucht
      // einen größeren Vorsprung (siehe neutralMarginFor / kFinanzenNeutralMargin).
      final topName =
          categories.where((c) => c.id == scored.first.$1).firstOrNull?.name ?? '';
      return Ok(ClassificationResult(
        categoryId: scored.first.$1,
        confidence: gap,
        score: topScore,
        neutralScore: neutralScore,
        assign: (topScore - neutralScore) >= neutralMarginFor(topName, language),
      ));
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  // ── Interne Hilfsmethoden ────────────────────────────────────────────────────

  Future<void> _ensureLoaded() async {
    if (_session != null && _tokenizer != null) return;

    final tokFile = await _download(_tokenizerUrl, _tokenizerFile);
    final modelFile = await _download(_modelUrl, _modelFile);

    _tokenizer = await TokenizerJsonLoader.fromJsonFile(tokFile.path);

    if (!_ortInitialized) {
      OrtEnv.instance.init();
      _ortInitialized = true;
    }
    final opts = OrtSessionOptions()..setIntraOpNumThreads(2);
    try {
      _session = OrtSession.fromFile(modelFile, opts);
    } catch (e) {
      // Beschädigte Modelldatei (z.B. abgebrochener Download → „Protobuf parsing
      // failed") → löschen und genau einmal neu herunterladen.
      debugPrint('[EmbeddingClassifier] Modell-Laden fehlgeschlagen ($e) — neu laden');
      if (modelFile.existsSync()) modelFile.deleteSync();
      final fresh = await _download(_modelUrl, _modelFile);
      _session = OrtSession.fromFile(fresh, opts);
    }
  }

  Future<File> _download(String url, String filename) async {
    final dir = await getApplicationSupportDirectory();
    final file = File('${dir.path}/$filename');
    final minSize = _minSizes[filename] ?? 1;
    if (await file.exists() && await file.length() >= minSize) return file;
    if (await file.exists()) await file.delete(); // unvollständige Datei verwerfen

    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(url));
      final resp = await req.close();
      if (resp.statusCode != 200) {
        throw Exception('HTTP ${resp.statusCode}: $filename');
      }
      final sink = file.openWrite();
      await resp.forEach(sink.add);
      await sink.flush();
      await sink.close();
      return file;
    } finally {
      client.close();
    }
  }

  // Prototyp = Centroid mehrerer Beispielsätze. Die Beschreibung enthält 4–6
  // Ich-Form-Beispiele (durch Satzzeichen getrennt); jeder wird einzeln
  // eingebettet und gemittelt → robuster als eine einzelne Stichwort-Passage,
  // weil der Prototyp dann mitten im Raum echter Aussagen sitzt.
  List<double> _embedPrototype(String description) {
    final examples = description
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (examples.length <= 1) return _embed(_p(description));

    final vecs = examples.map((s) => _embed(_p(s))).toList();
    final dim = vecs.first.length;
    final avg = List<double>.filled(dim, 0.0);
    for (final v in vecs) {
      for (var d = 0; d < dim; d++) {
        avg[d] += v[d];
      }
    }
    var norm = 0.0;
    for (var d = 0; d < dim; d++) {
      avg[d] /= vecs.length;
      norm += avg[d] * avg[d];
    }
    norm = math.sqrt(norm) + 1e-12;
    for (var d = 0; d < dim; d++) {
      avg[d] /= norm;
    }
    return avg;
  }

  // Tokenisieren → ONNX-Inferenz → Mean-Pooling mit Maske → L2-Norm.
  // Der in Phase 0 (Spike 3) verifizierte Embedding-Weg.
  List<double> _embed(String text) {
    final enc = _tokenizer!.encode(text, addSpecialTokens: true);
    final len = enc.ids.length;
    final ids = Int64List.fromList(enc.ids);
    final maskInts = List<int>.generate(len, (i) => enc.attentionMask[i]);
    final mask = Int64List.fromList(maskInts);

    final idsT = OrtValueTensor.createTensorWithDataList(ids, [1, len]);
    final maskT = OrtValueTensor.createTensorWithDataList(mask, [1, len]);
    final inputs = <String, OrtValue>{'input_ids': idsT, 'attention_mask': maskT};

    OrtValueTensor? typeT;
    if (_session!.inputNames.contains('token_type_ids')) {
      typeT = OrtValueTensor.createTensorWithDataList(Int64List(len), [1, len]);
      inputs['token_type_ids'] = typeT;
    }

    final runOpts = OrtRunOptions();
    final outputs = _session!.run(runOpts, inputs);
    try {
      final seq = (outputs[0]!.value! as List)[0] as List; // [len, dim]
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

  // Dot-Product zweier L2-normalisierter Vektoren = Cosine-Ähnlichkeit.
  static double _dot(List<double> a, List<double> b) {
    var sum = 0.0;
    final n = math.min(a.length, b.length);
    for (var i = 0; i < n; i++) {
      sum += a[i] * b[i];
    }
    return sum;
  }
}
