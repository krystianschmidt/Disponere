// Fakes hinter den Domain-Interfaces — die ganze Pipeline läuft damit ohne
// Modelle, Audio oder native DB. Jede Stufe ist konfigurierbar (Skript-Ergebnis,
// regelbasiert, oder Fehler-Injektion), damit Happy-Path UND Fail-per-Stufe
// realistisch testbar sind.
//
// Modell-Swap: eine echte Implementierung (z. B. neuer Classifier) hinter
// dasselbe Interface hängen und gegen dieselben Tests/Fixtures laufen lassen.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:disponere/core/result.dart';
import 'package:disponere/core/text/text_utils.dart' as text_utils;
import 'package:disponere/domain/models/category.dart';
import 'package:disponere/domain/services/classifier.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:disponere/domain/services/transcription_service.dart';

// ─────────────────────────────────────────────────────────────────────────
// Transkription
// ─────────────────────────────────────────────────────────────────────────

/// Liefert pro `audioPath` ein vorbereitetes Transkript (statt echtem STT).
/// Mit `failWith` lässt sich ein Transkriptionsfehler erzwingen. Implementiert
/// auch [LivePreviewTranscriber] (wegwerfbare Live-Vorschau) — je Aufruf wird
/// `previewText` zurückgegeben.
class FakeTranscriptionService
    implements TranscriptionService, LivePreviewTranscriber {
  FakeTranscriptionService({
    Map<String, String>? byPath,
    this.fallback,
    this.failWith,
    this.available = true,
    this.previewText = '',
  }) : _byPath = byPath ?? const {};

  /// Bequemer Konstruktor für Tests mit nur einem Transkript.
  FakeTranscriptionService.single(String transcript)
      : _byPath = const {},
        fallback = transcript,
        failWith = null,
        available = true,
        previewText = '';

  final Map<String, String> _byPath;
  final String? fallback;
  final Object? failWith;
  final bool available;
  final String previewText;

  final List<String> transcribedPaths = [];
  final List<int> previewByteCounts = [];

  @override
  Future<Result<String>> transcribe(String audioPath,
      {String language = 'de'}) async {
    transcribedPaths.add(audioPath);
    if (failWith != null) return Err(failWith!);
    final text = _byPath[audioPath] ?? fallback;
    if (text == null) {
      return Err(StateError('Kein Fixture-Transkript für $audioPath'));
    }
    return Ok(text);
  }

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Result<String>> transcribePreviewWindow(Uint8List pcm16le,
      {String language = 'de'}) async {
    previewByteCounts.add(pcm16le.length);
    if (failWith != null) return Err(failWith!);
    return Ok(previewText);
  }
}

// ─────────────────────────────────────────────────────────────────────────
// Cleanup
// ─────────────────────────────────────────────────────────────────────────

/// Deterministischer, regelbasierter Cleanup — realistisch genug für Tests:
/// entfernt typische deutsche Füllwörter/Versprecher, normalisiert Whitespace,
/// segmentiert in Sätze und baut knappe Stichpunkte. Funktioniert für beliebigen
/// Input (kein Lookup nötig). Mit `failWith` erzwingt man einen Cleanup-Fehler.
class FakeCleanupService implements CleanupService {
  FakeCleanupService(
      {this.failWith,
      this.available = true,
      this.scripted,
      this.scriptedTitle,
      this.taskIndices = const []});

  /// Erzwingt für die Pipeline-Fehlerpfade einen Cleanup-Fehler.
  FakeCleanupService.failing(Object error)
      : failWith = error,
        available = true,
        scripted = null,
        scriptedTitle = null,
        taskIndices = const [];

  /// Liefert für jeden Input exakt dieses Ergebnis (volle Kontrolle im Test).
  FakeCleanupService.result(CleanupResult result)
      : failWith = null,
        available = true,
        scripted = result,
        scriptedTitle = null,
        taskIndices = const [];

  final Object? failWith;
  final bool available;
  final CleanupResult? scripted;

  /// Fester Titel für [title] (volle Kontrolle im Test); null = abgeleitet
  /// (erste ~4 Wörter des Inputs).
  final String? scriptedTitle;

  /// WP-2: Segment-Indizes (0-basiert), die [extractTasks] als Aufgabe liefert.
  final List<int> taskIndices;

  /// Sprache des letzten [extractTasks]-Aufrufs — Routing-Prüfung im Test
  /// (bleibt null, wenn die Pipeline den de-Regex-Pfad genommen hat).
  String? lastTaskLanguage;

  /// Sprache des letzten [clean]-Aufrufs — prüft im Test, MIT welcher Sprache
  /// die Pipeline diesen Job tatsächlich verarbeitet hat (Job-Sprach-Pinning).
  String? lastCleanLanguage;

  static const _fillers = <String>{
    'äh', 'ähm', 'ehm', 'halt', 'irgendwie', 'sozusagen', 'also', 'quasi',
    'eben', 'ja', 'naja', 'tja', 'voll', 'total',
  };

  @override
  Future<Result<CleanupResult>> clean(String rawText,
      {String language = 'de'}) async {
    lastCleanLanguage = language;
    if (failWith != null) return Err(failWith!);
    if (scripted != null) return Ok(scripted!);

    final sentences = _splitSentences(rawText)
        .map(_stripFillers)
        .where((s) => s.isNotEmpty)
        .toList();
    final cleaned = sentences.join(' ');
    // Segmente über den GETEILTEN Produktions-Splitter (text_utils) — derselbe
    // Pfad wie GemmaCleanupService. So testen die Host-Tests die echte
    // Segmentierung (inkl. Klausel-/Run-on-Trennung), nicht eine Test-Kopie.
    final segments = text_utils.splitSentences(cleaned);
    return Ok(CleanupResult(
      cleaned: cleaned,
      segments: segments.isEmpty ? [cleaned] : segments,
    ));
  }

  @override
  Future<Result<List<String>>> summarize(List<String> keySentences,
      {String language = 'de'}) async {
    if (failWith != null) return Err(failWith!);
    // Deterministische „Verdichtung": Satzzeichen am Ende weg, gleiche Anzahl/
    // Reihenfolge (so bleibt die Kategorie-Zuordnung pro Bullet erhalten).
    return Ok([
      for (final s in keySentences) s.trim().replaceAll(RegExp(r'[.!?]+$'), ''),
    ]);
  }

  @override
  Future<Result<List<String>>> extractTasks(List<String> cleanedSegments,
      {String language = 'de'}) async {
    lastTaskLanguage = language;
    if (failWith != null) return Err(failWith!);
    final segs = cleanedSegments
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    // Aufgabentext = wörtlich das Segment (wie die echte Impl. per Index-Mapping).
    return Ok([
      for (final i in taskIndices)
        if (i >= 0 && i < segs.length) segs[i],
    ]);
  }

  @override
  Future<Result<String>> title(String text, {String language = 'de'}) async {
    if (failWith != null) return Err(failWith!);
    if (scriptedTitle != null) return Ok(scriptedTitle!);
    // Deterministische „Verdichtung": erste 4 Wörter, ohne Schluss-Satzzeichen.
    final words = text.trim().split(RegExp(r'\s+')).take(4).join(' ');
    final t = words.replaceAll(RegExp(r'[.!?,;:]+$'), '');
    if (t.isEmpty) return Err(StateError('Kein Titel ableitbar'));
    return Ok(t);
  }

  @override
  Future<bool> isAvailable() async => available;

  static List<String> _splitSentences(String text) => text
      .split(RegExp(r'(?<=[.!?])\s+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  static String _stripFillers(String sentence) {
    final words = sentence
        .split(RegExp(r'\s+'))
        .where((w) => !_fillers.contains(_norm(w)))
        .toList();
    var s = words.join(' ').replaceAll(RegExp(r'\s+([,.!?])'), r'$1');
    s = s.replaceAll(RegExp(r',\s*,'), ',').trim();
    // Führendes Komma/Whitespace nach Füllwort-Entfernung säubern.
    s = s.replaceFirst(RegExp(r'^[,\s]+'), '');
    if (s.isNotEmpty) s = s[0].toUpperCase() + s.substring(1);
    return s;
  }

  static String _norm(String w) =>
      w.toLowerCase().replaceAll(RegExp(r'[^a-zäöüß]'), '');
}

// ─────────────────────────────────────────────────────────────────────────
// Classifier
// ─────────────────────────────────────────────────────────────────────────

/// Deterministischer Schlüsselwort-Classifier — ersetzt e5/ONNX im Test.
/// Zählt pro Kategorie Treffer aus einer Schlüsselwortliste, normalisiert per
/// Softmax und gibt `confidence = p(top-1) − p(top-2)` (Gap, wie im echten
/// Classifier). Gut genug, um die Pipeline + das Gold-Set zu prüfen, ohne ein
/// echtes Modell. Mit `failWith` erzwingt man einen Klassifikationsfehler.
class KeywordClassifier implements Classifier {
  KeywordClassifier({this.failWith});

  final Object? failWith;
  bool warmedUp = false;

  // Substring-Schlüsselwörter pro Kategorie-Name. Bewusst mit Wortstämmen
  // (z. B. „kauf" trifft „eingekauft"), damit Beugungen greifen.
  static const _keywords = <String, List<String>>{
    'Gefühle': [
      'leer', 'antriebslos', 'emotional', 'überfordert', 'niedergeschlagen',
      'traurig', 'anspannung', 'angst', 'sorge', 'seelisch', 'psychisch',
    ],
    'Arbeit': [
      'büro', 'chef', 'projekt', 'arbeit', 'kolleg', 'meeting', 'deadline',
      'job', 'feierabend', 'beruf',
    ],
    'Familie': [
      'mutter', 'vater', 'eltern', 'familie', 'geschwister', 'kinder',
      'oma', 'opa', 'verwandt',
    ],
    'Beziehungen': [
      'frau', 'partner', 'freund', 'beziehung', 'date', 'streit', 'mann',
      'ehe', 'versöhn',
    ],
    'Gesundheit': [
      'joggen', 'sport', 'arzt', 'kopfschmerz', 'tablette', 'schmerz',
      'krank', 'schlaf', 'müde', 'fitness', 'ernährung', 'rücken',
    ],
    'Finanzen': [
      'rechnung', 'geld', 'miete', 'gehalt', 'abo', 'sparen', 'schulden',
      'zahlen', 'budget', 'strom', 'kosten',
    ],
    'Alltag': [
      'einkauf', 'kauf', 'putz', 'haushalt', 'wohnung', 'reifen', 'werkstatt',
      'auto', 'termin', 'behörd',
    ],
  };

  @override
  Future<void> warmUp(List<Category> categories,
      {String language = 'de'}) async {
    warmedUp = true;
  }

  @override
  Future<Result<ClassificationResult>> classify(
    String statement,
    List<Category> categories, {
    String language = 'de',
  }) async {
    if (failWith != null) return Err(failWith!);
    final text = statement.toLowerCase();

    // Treffer pro Kategorie (nur über die übergebenen Kategorien).
    final scores = <String, double>{};
    for (final cat in categories) {
      final words = _keywords[cat.name] ?? const [];
      final hits = words.where(text.contains).length.toDouble();
      scores[cat.id] = hits;
    }

    final maxHits = scores.values.fold<double>(0, math.max);
    if (maxHits == 0) {
      // Kein Treffer → nicht einsortieren (assign:false). Der Satz bleibt
      // ohne Kategorie — nicht jeder Satz muss eingeordnet werden.
      final fallback = categories.firstWhere(
        (c) => c.name == 'Alltag',
        orElse: () => categories.first,
      );
      return Ok(ClassificationResult(
          categoryId: fallback.id, confidence: 0, score: 0, assign: false));
    }

    // Softmax → Wahrscheinlichkeiten, dann Gap Top-1 ↔ Top-2.
    final ids = scores.keys.toList();
    final exps = [for (final id in ids) math.exp(scores[id]!)];
    final sum = exps.fold<double>(0, (a, b) => a + b);
    final probs = {for (var i = 0; i < ids.length; i++) ids[i]: exps[i] / sum};

    final sorted = ids.toList()
      ..sort((a, b) => probs[b]!.compareTo(probs[a]!));
    final top1 = sorted.first;
    final gap = sorted.length > 1 ? probs[top1]! - probs[sorted[1]]! : probs[top1]!;

    // Mindestens ein Keyword-Treffer → einsortieren.
    return Ok(ClassificationResult(
        categoryId: top1, confidence: gap, score: probs[top1]!, assign: true));
  }
}
