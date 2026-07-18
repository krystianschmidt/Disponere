import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:disponere/core/diagnostics.dart';
import 'package:disponere/core/lang/language_config.dart';
import 'package:disponere/core/result.dart';
import 'package:disponere/core/text/text_utils.dart';
import 'package:disponere/domain/services/cleanup_service.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:path_provider/path_provider.dart';

// Qwen 2.5 1.5B Instruct — ~1.6 GB, kein Token, mehrsprachig. Geräte-Floor
// Android 12+/6–8 GB RAM trägt 1.5B; 0.5B war zu klein fürs echte Cleanup.
// ekv1280: 1280 Token Kontext. Die ekv4096-Variante crasht in flutter_gemma 1.1.1
// nativ (tflite::xnnpack::MMapWeightCacheProvider::OffsetToAddr → SIGABRT) — daher
// bewusst ekv1280 (stabil). Lange Einträge werden per Cleanup-Chunking verarbeitet
// (clean() teilt langen Rohtext in passende Stücke), statt den Kontext zu sprengen.
const _modelId =
    'Qwen2.5-1.5B-Instruct_multi-prefill-seq_q8_ekv1280.task';
const _modelUrl =
    'https://huggingface.co/litert-community/Qwen2.5-1.5B-Instruct'
    '/resolve/main/Qwen2.5-1.5B-Instruct_multi-prefill-seq_q8_ekv1280.task';

class GemmaCleanupService implements CleanupService {
  /// Lädt das Qwen-Modell herunter, falls nicht installiert.
  /// [onProgress] erhält Prozentwerte 0–100 während des Downloads.
  Future<void> downloadIfNeeded({void Function(int percent)? onProgress}) async {
    if (await isAvailable()) return;
    await FlutterGemma.installModel(modelType: ModelType.qwen)
        .fromNetwork(_modelUrl)
        .withProgress((p) => onProgress?.call(p))
        .install();
  }

  @override
  Future<bool> isAvailable() async {
    try {
      return await FlutterGemma.isModelInstalled(_modelId);
    } catch (_) {
      return false;
    }
  }

  /// Löscht alte Qwen-Modelldateien (z.B. 0.5B oder ekv4096 von früher).
  /// flutter_gemma behält alte Modelle (ModelReplacePolicy.keep) → hier
  /// aufräumen. Die .task-Dateien liegen im App-Dokumentenordner.
  Future<void> cleanupOldModels() async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      for (final e in dir.listSync()) {
        if (e is File &&
            e.path.endsWith('.task') &&
            e.path.split(Platform.pathSeparator).last != _modelId) {
          final name = e.path.split(Platform.pathSeparator).last;
          e.deleteSync();
          debugPrint('[Cleanup] alte Qwen-Datei gelöscht: $name');
        }
      }
    } catch (_) {/* best-effort */}
  }

  @override
  Future<Result<CleanupResult>> clean(String rawText,
      {String language = 'de'}) async {
    try {
      final cfg = languageConfigFor(language);
      if (!await isAvailable()) {
        return Err(StateError('Qwen-Modell nicht installiert — zuerst herunterladen'));
      }

      final model = await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.cpu,
      );

      // Langen Rohtext in kontext-sichere Stücke (≈450 Zeichen, an Satzgrenzen)
      // zerlegen — jedes passt sicher in den ekv1280-Kontext. Stücke einzeln
      // bereinigen, dann zusammenfügen. Frische Session pro Stück (Sessions
      // akkumulieren Verlauf → Bias).
      final chunks = _chunkBySentences(rawText, 450, cfg);
      final cleanedParts = <String>[];

      for (final chunk in chunks) {
        var raw = '';
        try {
          final session = await model.createSession();
          try {
            final prompt =
                cfg.cleanupPrompt.replaceFirst('{{TRANSKRIPT}}', chunk);
            await session.addQueryChunk(Message.text(text: prompt, isUser: true));
            final buffer = StringBuffer();
            await for (final c in session.getResponseAsync()) {
              // ignore: dead_null_aware_expression, dead_code
              buffer.write(c ?? ''); // flutter_gemma kann platform-seitig null liefern
            }
            raw = buffer.toString();
          } finally {
            await session.close();
          }
        } catch (e) {
          debugPrint('[GemmaCleanup] Stück-Fehler: $e');
        }

        cleanedParts.add(acceptCleanedChunk(raw, chunk, cfg));
      }

      final cleaned = cleanedParts.join(' ').trim();
      final finalCleaned = cleaned.isEmpty ? rawText : cleaned;
      final segments = splitSentences(finalCleaned, language: language);

      debugPrint('[GemmaCleanup] ${chunks.length} Stück(e) → cleaned '
          '${finalCleaned.length} chars');

      return Ok(CleanupResult(
        cleaned: finalCleaned,
        segments: segments.isEmpty ? [finalCleaned] : segments,
      ));
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<List<String>>> summarize(List<String> keySentences,
      {String language = 'de'}) async {
    try {
      final cfg = languageConfigFor(language);
      final sentences =
          keySentences.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
      if (sentences.isEmpty) return const Ok([]);
      if (!await isAvailable()) {
        return Err(StateError('Qwen-Modell nicht installiert'));
      }

      final model = await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.cpu,
      );

      final numbered = [
        for (var i = 0; i < sentences.length; i++) '${i + 1}. ${sentences[i]}',
      ].join('\n');
      final prompt = cfg.summaryPrompt
          .replaceFirst('{{N}}', '${sentences.length}')
          .replaceFirst('{{SAETZE}}', numbered);

      var raw = '';
      final session = await model.createSession();
      try {
        await session.addQueryChunk(Message.text(text: prompt, isUser: true));
        final buffer = StringBuffer();
        await for (final c in session.getResponseAsync()) {
          // ignore: dead_null_aware_expression, dead_code
          buffer.write(c ?? '');
        }
        raw = buffer.toString();
      } finally {
        await session.close();
      }

      final accepted = acceptSummary(raw, sentences.length, cfg);
      if (accepted == null) {
        return Err(StateError('Summary unbrauchbar (Anzahl/Sprache) — Fallback'));
      }
      // Echo-Schutz pro Bullet: verwaiste (abgeschriebene) Bullets → wörtlicher
      // Quellsatz. Behält die guten Verdichtungen, ersetzt nur die erfundenen.
      return Ok([
        for (var i = 0; i < accepted.length; i++)
          relateOrFallback(accepted[i], sentences[i], cfg),
      ]);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<List<String>>> extractTasks(List<String> cleanedSegments,
      {String language = 'de'}) async {
    try {
      final cfg = languageConfigFor(language);
      final segments = cleanedSegments
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (segments.isEmpty) return const Ok([]);
      // Hybrid (Entscheidung 2026-07-12): (1) deterministischer Kandidaten-Vorfilter
      // (Intent-Marker minus Redewendungs-Ausschluss), (2) der LLM entscheidet je
      // Kandidat BINÄR (1/0). Zuverlässiger als das Herauspicken aus einer Liste
      // (1.5B, Geräte-Befund: unvollständig/instabil). Kein Kandidat -> keine LLM-Calls.
      final candidates = taskCandidateIndices(segments, cfg);
      if (candidates.isEmpty) return const Ok([]);
      if (!await isAvailable()) {
        return Err(StateError('Qwen-Modell nicht installiert'));
      }

      final model = await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.cpu,
      );

      final tasks = <String>[];
      for (final i in candidates) {
        final prompt = cfg.taskBinaryPrompt.replaceFirst('{{SATZ}}', segments[i]);
        var raw = '';
        final session = await model.createSession();
        try {
          await session.addQueryChunk(Message.text(text: prompt, isUser: true));
          final buffer = StringBuffer();
          await for (final c in session.getResponseAsync()) {
            // ignore: dead_null_aware_expression, dead_code
            buffer.write(c ?? '');
          }
          raw = buffer.toString();
        } finally {
          await session.close();
        }
        // Aufgabentext = WÖRTLICH das Segment (kein Erfinden).
        if (isTaskAnswer(raw)) tasks.add(segments[i]);
      }
      debugPrint('[GemmaTasks] ${tasks.length}/${candidates.length} Kandidaten '
          '(von ${segments.length} Segmenten) als Aufgabe bestätigt');
      return Ok(tasks);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  @override
  Future<Result<String>> title(String text, {String language = 'de'}) async {
    try {
      final cfg = languageConfigFor(language);
      final input = text.trim();
      if (input.isEmpty) return Err(StateError('Kein Text für den Titel'));
      if (!await isAvailable()) {
        return Err(StateError('Qwen-Modell nicht installiert'));
      }

      final model = await FlutterGemma.getActiveModel(
        maxTokens: 1024,
        preferredBackend: PreferredBackend.cpu,
      );

      final prompt = cfg.titlePrompt.replaceFirst('{{TEXT}}', input);
      var raw = '';
      final session = await model.createSession();
      try {
        await session.addQueryChunk(Message.text(text: prompt, isUser: true));
        final buffer = StringBuffer();
        await for (final c in session.getResponseAsync()) {
          // ignore: dead_null_aware_expression, dead_code
          buffer.write(c ?? '');
        }
        raw = buffer.toString();
      } finally {
        await session.close();
      }

      vlog('[GemmaTitle] roh: "${raw.trim()}"');
      final accepted = acceptTitle(raw, cfg);
      if (accepted == null) {
        vlog('[GemmaTitle] verworfen (Sprache/Echo/leer)');
        return Err(StateError('Titel unbrauchbar (Sprache/Echo) — bleibt leer'));
      }
      vlog('[GemmaTitle] akzeptiert: "$accepted"');
      return Ok(accepted);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  /// Entscheidet, ob die Titel-Ausgabe des Modells brauchbar ist; sonst `null`
  /// (die Pipeline lässt den Titel dann leer — es gibt bewusst KEINEN
  /// Fallback-Text, die UI blendet die Zeile aus). Genau diese Logik nutzt
  /// `title()` — hier ausgelagert für Host-Tests. Öffentlich für Unit-Tests.
  static String? acceptTitle(String raw, [LanguageConfig? config]) {
    final cfg = config ?? languageConfigFor('de');
    // Zeilen sammeln; eine reine Präambel-Zeile („Titel:", „Here is the title:")
    // überspringen und die nächste inhaltliche Zeile nehmen.
    final lines =
        raw.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    if (lines.isEmpty) return null;
    var line = lines.first;
    if (line.endsWith(':') && lines.length > 1) line = lines[1];

    var t = stripAnnotations(fixMojibake(line));
    // Verpackung strippen: Markdown-'#', Label-Präfix („Titel:"/„Title:" …),
    // umschließende Anführungszeichen, Schluss-Punkt.
    t = t.replaceFirst(RegExp(r'^#+\s*'), '');
    t = t.replaceFirst(RegExp(r'^[\wÀ-ÿ]{1,12}\s*:\s*(?=\S)'), '');
    t = t.replaceFirst(RegExp(r'^["„“”«‚‘\x27]+'), '');
    t = t.replaceFirst(RegExp(r'["“”»‘’\x27]+$'), '');
    t = t.replaceFirst(RegExp(r'\.+$'), '');
    t = t.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (t.isEmpty) return null;

    // JSON-/Fence-Optik: das Modell hat das Format anderer Schritte geechot.
    if (t.contains('{') || t.contains('[') || t.contains('```')) return null;

    // Dopplungen zusammenfassen (das Modell wiederholt sich, wenn mehrere
    // Stichpunkte dasselbe Thema haben): gleiche Komma-Klauseln + unmittelbare
    // Wort-Wiederholungen (Geräte-Befund).
    t = _dedupeTitle(t);

    // Zu lang → KÜRZEN statt verwerfen (das 1.5B hält „3–6 Wörter" nicht immer
    // ein und ZÄHLT den Inhalt gern AUF — Geräte-Befund: „Feet straight, knees
    // bent, hips back, …"). Ganze Komma-Klauseln bis ~7 Wörter sammeln: eine
    // einzelne zu kurze Klausel („Feet straight") wäre als Titel nichtssagend,
    // darum weitere Klauseln auffüllen. Einzeilige Anzeige ellipsiert den Rest.
    final words = t.split(RegExp(r'\s+'));
    if (words.length > 9) {
      final clauses =
          t.split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
      final buf = <String>[];
      var wc = 0;
      for (final c in clauses) {
        final cwc = c.split(RegExp(r'\s+')).length;
        if (buf.isNotEmpty && wc + cwc > 7) break;
        buf.add(c);
        wc += cwc;
      }
      t = buf.join(', ');
      final capped = t.split(RegExp(r'\s+'));
      if (capped.length > 9) t = capped.take(9).join(' '); // Klausel ohne Kommas
    }
    if (t.isEmpty || t.length > 100) return null;

    // Übersetzungs-/CJK-Guard (kurze Titel treffen oft 0:0 Marker → pass;
    // CJK-Reject greift trotzdem).
    if (!looksLikeLanguage(t, cfg)) return null;
    // Prompt-Instruktions-Echo: bei leerem/kurzem Input gibt das 1.5B die
    // ANWEISUNGEN des Prompts zurück („3 bis 6 Wörter, sachlich, …", Geräte-
    // Befund). Verwerfen, wenn der Titel (normalisiert, ab 8 Zeichen) wörtlich
    // im Prompt-Text steckt — ein echter Titel tut das nie.
    final tn = _normForCompare(t);
    if (tn.length >= 8 && _normForCompare(cfg.titlePrompt).contains(tn)) {
      return null;
    }
    // Prompt-Echo: den exakten Few-Shot-Beispieltitel ablehnen (das kleine LLM
    // schreibt ihn bei inhaltsarmem Input manchmal ab). Bewusst KEIN
    // Inhaltswort-Vergleich mit der Quelle mehr — der lehnte legitime
    // abstrahierende Titel („Stressiger Arbeitstag") ab (Geräte-Befund).
    if (tn == _normForCompare(cfg.titleExample)) return null;
    return t;
  }

  static String _normForCompare(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  /// Fasst Dopplungen in einem Titel zusammen: identische Komma-Klauseln
  /// (case-insensitiv, Reihenfolge erhalten) + unmittelbar wiederholte Wörter.
  /// Öffentlich für Unit-Tests.
  static String _dedupeTitle(String s) {
    final parts =
        s.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final seen = <String>{};
    final keptParts = [for (final p in parts) if (seen.add(p.toLowerCase())) p];
    final words = keptParts.join(', ').split(RegExp(r'\s+'));
    final dw = <String>[];
    for (final w in words) {
      if (dw.isEmpty || dw.last.toLowerCase() != w.toLowerCase()) dw.add(w);
    }
    return dw.join(' ');
  }

  /// Vorfilter des Hybrid-Aufgaben-Schritts: Indizes der Segmente mit einem
  /// Intent-Marker ([LanguageConfig.taskMarkers]) MINUS Redewendungs-Ausschluss
  /// ([LanguageConfig.taskExcludeMarkers]). Bewusst hohe Recall — der LLM-ja/nein
  /// entscheidet endgültig. Rein/deterministisch -> host-testbar. Öffentlich.
  static List<int> taskCandidateIndices(
          List<String> segments, LanguageConfig cfg) =>
      [
        for (var i = 0; i < segments.length; i++)
          if (cfg.taskMarkers.hasMatch(segments[i]) &&
              !cfg.taskExcludeMarkers.hasMatch(segments[i]))
            i,
      ];

  /// Interpretiert die binäre Modell-Antwort: die erste `0`/`1` in der Ausgabe
  /// zählt (robust gegen Zusatztext) — `1` = Aufgabe. Öffentlich für Unit-Tests.
  static bool isTaskAnswer(String raw) {
    final m = RegExp(r'[01]').firstMatch(raw);
    return m != null && m.group(0) == '1';
  }

  /// Entscheidet für EIN Cleanup-Stück, ob die Modell-Ausgabe brauchbar ist,
  /// sonst behält es das Rohstück WÖRTLICH. Genau diese Logik ruft `clean()` pro
  /// Chunk auf — hier ausgelagert, damit Host-Tests denselben Pfad prüfen
  /// (kaputtes JSON/leer → Rohstück; Übersetzung ins Englische → Rohstück, sonst
  /// kippt der Eintrag und die deutsche e5-Klassifikation bricht ein). Öffentlich
  /// für Unit-Tests.
  static String acceptCleanedChunk(String raw, String originalChunk,
      [LanguageConfig? config]) {
    final cfg = config ?? languageConfigFor('de');
    final part = _parseCleaned(raw, cfg);
    if (part == null || part.isEmpty || !looksLikeLanguage(part, cfg)) {
      return originalChunk;
    }
    // Anti-Überkondensierung: das kleine LLM verdichtet lange Sprech-Sätze
    // gelegentlich zu grammatisch kaputten Fragmenten, die Fakten verlieren —
    // am Gerät belegt (2026-07-06): „Das werde ich auf jeden Fall noch tun, dass
    // ich da morgen hingehe." → „Ich werde das morgen hingehen." (kaputt, „auf
    // jeden Fall noch" weg). Fällt die Wortzahl unter ~55 % eines substanziellen
    // Chunks, ist das kein Füllwort-Trimmen mehr → wörtlich behalten (Kontrakt:
    // „kürze NICHTS", faithful Fallback). Kurz-Chunks (< 10 Wörter) schwanken zu
    // stark fürs Verhältnis und bleiben unberührt.
    if (isOverCondensed(originalChunk, part)) return originalChunk;
    return part;
  }

  /// True, wenn [cleaned] gegenüber [original] so stark geschrumpft ist, dass es
  /// keine reine Füllwort-Bereinigung mehr sein kann (Fakt-Verlust-Verdacht).
  /// Nur für substanzielle Chunks (≥ 10 Wörter). Öffentlich für Unit-Tests.
  static bool isOverCondensed(String original, String cleaned) {
    final o = _wordCount(original);
    final c = _wordCount(cleaned);
    return o >= 10 && c < o * 0.55;
  }

  static int _wordCount(String s) =>
      s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// Entscheidet, ob die Summary-Ausgabe des Modells brauchbar ist. Guards:
  /// exakt [expectedCount] Bullets, keins leer, plausibel deutsch. Bei Verstoß
  /// `null` → die Pipeline fällt auf die wörtlichen Sätze zurück (faithful).
  /// Genau diese Logik nutzt `summarize()` — hier ausgelagert für Host-Tests.
  /// Öffentlich für Unit-Tests.
  static List<String>? acceptSummary(String raw, int expectedCount,
      [LanguageConfig? config]) {
    final cfg = config ?? languageConfigFor('de');
    final bullets = parseBullets(raw);
    if (bullets == null ||
        bullets.length != expectedCount ||
        bullets.any((b) => b.trim().isEmpty) ||
        !looksLikeLanguage(bullets.join(' '), cfg)) {
      return null;
    }
    return [for (final b in bullets) fixMojibake(b.trim())];
  }

  /// Echo-Schutz: gibt [bullet] zurück, wenn er inhaltlich zu seinem Quellsatz
  /// [source] gehört (mind. ein Inhaltswort geteilt) — sonst den wörtlichen
  /// Quellsatz. Grund: bei inhaltsarmen Meta-Sätzen schreibt das kleine LLM
  /// gelegentlich das Few-Shot-BEISPIEL aus dem Prompt ab („Streit mit Frau
  /// wegen Geld"); der Guard ersetzt so eine erfundene Verdichtung durch den
  /// wörtlichen Satz (faithful). Öffentlich für Unit-Tests.
  static String relateOrFallback(String bullet, String source,
          [LanguageConfig? config]) =>
      sharesContentWord(bullet, source, config) ? bullet : source;

  /// True, wenn [a] und [b] mindestens ein Inhaltswort teilen (Wörter ab 4
  /// Zeichen ohne häufige Funktions-/Füllwörter der Sprache). Stoppwörter +
  /// Wortzeichenklasse kommen aus der [LanguageConfig]. Öffentlich für Unit-Tests.
  static bool sharesContentWord(String a, String b, [LanguageConfig? config]) {
    final cfg = config ?? languageConfigFor('de');
    final wb = _contentWords(b, cfg);
    return _contentWords(a, cfg).any(wb.contains);
  }

  static Set<String> _contentWords(String s, LanguageConfig cfg) => s
      .toLowerCase()
      .split(cfg.wordSplitPattern)
      .where((w) => w.length >= 4 && !cfg.stopWords.contains(w))
      .toSet();

  // Parst ein JSON-String-Array aus der Modell-Antwort (schneidet von '[' bis ']').
  // Öffentlich für Unit-Tests.
  static List<String>? parseBullets(String raw) {
    var text = raw.trim();
    final start = text.indexOf('[');
    final end = text.lastIndexOf(']');
    if (start < 0 || end <= start) return null;
    text = text.substring(start, end + 1);
    try {
      final decoded = jsonDecode(text);
      if (decoded is! List) return null;
      return [for (final e in decoded) e.toString()];
    } catch (_) {
      return null;
    }
  }

  // Übersetzungs-Guard gegen Qwens gelegentliches Übersetzen — die Mechanik
  // (Ziel-Marker ≥ Gegen-Marker + CJK-Reject) lebt sprach-generisch in
  // core/lang/language_config.dart (looksLikeLanguage). Dieser Wrapper bleibt
  // für die bestehenden Deutsch-Tests. Öffentlich für Unit-Tests.
  static bool looksGerman(String s) =>
      looksLikeLanguage(s, languageConfigFor('de'));

  // Parst nur `cleaned` aus der Modell-Antwort. Robust gegen Markdown-Fences/
  // Prefixe (schneidet vom ersten '{' bis zum letzten '}'). null bei kaputtem
  // JSON → Caller behält das Rohstück. Die Segmente kommen NICHT vom Modell,
  // sondern aus dem Satz-Split des kombinierten cleaned. Eine Summary liefert
  // das LLM bewusst nicht — die baut die Pipeline extraktiv.
  static String? _parseCleaned(String raw, LanguageConfig cfg) {
    var text = raw.trim();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    text = text.substring(start, end + 1);
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      return stripFillers(
          stripAnnotations(
              fixMojibake((decoded['cleaned'] as String?)?.trim() ?? '')),
          cfg);
    } catch (_) {
      return null;
    }
  }

  /// Repariert Mojibake in der Modell-Ausgabe: flutter_gemma liefert die Umlaute
  /// gelegentlich als UTF-8-Bytes, die fälschlich als Latin-1 gelesen wurden
  /// (ö → „Ã¶", ü → „Ã¼", ß → „ÃŸ" …). Diese Sequenzen kommen in korrektem
  /// Deutsch nie vor, daher ist das gezielte Ersetzen sicher. Öffentlich für
  /// Unit-Tests. Idempotent: sauberer Text bleibt unverändert.
  static String fixMojibake(String s) {
    if (!s.contains('Ã') && !s.contains('â')) return s;
    var out = s;
    _mojibakeMap.forEach((bad, good) => out = out.replaceAll(bad, good));
    return out;
  }

  // Mojibake-Sequenz -> korrektes Zeichen. flutter_gemma (Qwen) reicht bei
  // Akzentzeichen die byte-level-BPE-Platzhalter durch: das UTF-8-Byte-Paar
  // 0xC3 0xNN erscheint als bpe(0xC3)+bpe(0xNN) - teils klassisches Latin-1
  // (é -> "Ã©"), teils Latin-Extended-A-Platzhalter fuer die "Gap"-Bytes
  // (í -> "ÃŃ", ß -> "ÃŁ", È -> "ÃĪ"). Der Text ist GEMISCHT (manche Zeichen
  // korrekt), darum eine gezielte Sequenz-Map statt Neu-Dekodieren. Generiert
  // (scratchpad/genmoji.py), gegen Geraete-Beobachtung 2026-07-11 verifiziert.
  static const Map<String, String> _mojibakeMap = {
    'ÃĢ': 'À', 'Ãģ': 'Á', 'ÃĤ': 'Â', 'Ãĥ': 'Ã', 'ÃĦ': 'Ä', 'Ãħ': 'Å',
    'Ãĩ': 'Ç', 'ÃĪ': 'È', 'Ãī': 'É', 'ÃĬ': 'Ê', 'Ãĭ': 'Ë', 'ÃĮ': 'Ì',
    'Ãį': 'Í', 'Ãİ': 'Î', 'Ãı': 'Ï', 'Ãĳ': 'Ñ', 'ÃĴ': 'Ò', 'Ãĵ': 'Ó',
    'ÃĶ': 'Ô', 'Ãķ': 'Õ', 'Ãĸ': 'Ö', 'ÃĻ': 'Ù', 'Ãļ': 'Ú', 'ÃĽ': 'Û',
    'Ãľ': 'Ü', 'ÃŁ': 'ß', 'Ãł': 'à', 'Ã¡': 'á', 'Ã¢': 'â', 'Ã£': 'ã',
    'Ã¤': 'ä', 'Ã¥': 'å', 'Ã§': 'ç', 'Ã¨': 'è', 'Ã©': 'é', 'Ãª': 'ê',
    'Ã«': 'ë', 'Ã¬': 'ì', 'ÃŃ': 'í', 'Ã®': 'î', 'Ã¯': 'ï', 'Ã±': 'ñ',
    'Ã²': 'ò', 'Ã³': 'ó', 'Ã´': 'ô', 'Ãµ': 'õ', 'Ã¶': 'ö', 'Ã¹': 'ù',
    'Ãº': 'ú', 'Ã»': 'û', 'Ã¼': 'ü', 'Ã¿': 'ÿ',
    // aeltere ß-Variante (Latin-1/Win-1252-artig) zusaetzlich absichern:
    'ÃŸ': 'ß',
    // Satzzeichen:
    'â‚¬': '€', 'â€ž': '„', 'â€œ': '“', 'â€™': '’', 'â€“': '–', 'â€¦': '…',
  };

  /// Entfernt Geräusch-/Regie-Anmerkungen (*…*, […]) als Sicherheitsnetz, falls
  /// das Modell sie doch durchlässt (z.B. Whispers „*Sie schreit*"). Ebenso
  /// Zögern-Ellipsen: Whisper transkribiert Sprechpausen als „…"/„..." mitten im
  /// Satz („Dem geht… gut."); das ist eine Hesitation, kein Inhalt → durch ein
  /// Leerzeichen ersetzen (Geräte-Befund 2026-07-07). Der anschließende
  /// Whitespace-/Satzzeichen-Ausgleich räumt entstehende Doppel-Leerzeichen und
  /// „ ."-Reste auf. Öffentlich für Unit-Tests.
  static String stripAnnotations(String s) {
    return s
        .replaceAll(RegExp(r'\*[^*]*\*'), '')
        .replaceAll(RegExp(r'\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'…|\.{3,}'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .replaceAllMapped(RegExp(r'\s+([.,!?])'), (m) => m.group(1)!)
        .trim();
  }

  /// Entfernt eindeutige Redewendungs-Füllwörter, die das LLM (v.a. auf langem
  /// Chunk-Text) durchlässt. BEWUSST konservativ: nur Wörter/Phrasen OHNE
  /// inhaltliche Bedeutung. Mehrdeutige („echt", „eben", „ja", „also") bleiben
  /// dem Prompt überlassen — sie können Sinn tragen, und „die KI interpretiert
  /// nicht". Einzelwörter nur klein geschrieben, um imperatives/satzinitiales
  /// „Halt" nicht zu treffen. Öffentlich für Unit-Tests.
  static String stripFillers(String s, [LanguageConfig? config]) {
    // Die Muster (Zögerlaute/Hedges/eindeutige Füllwörter) kommen pro Sprache
    // aus der LanguageConfig — die de-Muster sind byte-identisch zu den
    // früheren Regexen hier (inkl. der Umlaut-Grenzen-Falle: Dart-\b ist
    // ASCII-only, Details am de-Eintrag in language_config.dart).
    final cfg = config ?? languageConfigFor('de');
    var out = s;
    for (final p in cfg.fillerPatterns) {
      out = out.replaceAll(p, ' ');
    }
    // Aufräumen: Leerzeichen vor Satzzeichen, Komma-Dopplungen, Mehrfach-Spaces.
    out = out
        .replaceAllMapped(RegExp(r'\s+([.,!?])'), (m) => m.group(1)!)
        .replaceAll(RegExp(r',(?:\s*,)+'), ',')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return out;
  }

  // Zerlegt Text an Satzgrenzen in Stücke bis ~maxChars.
  static List<String> _chunkBySentences(
      String text, int maxChars, LanguageConfig cfg) {
    final sentences = splitSentences(text, language: cfg.code);
    if (sentences.isEmpty) return [text];
    final chunks = <String>[];
    final buf = StringBuffer();
    for (final s in sentences) {
      if (buf.isNotEmpty && buf.length + s.length + 1 > maxChars) {
        chunks.add(buf.toString().trim());
        buf.clear();
      }
      if (buf.isNotEmpty) buf.write(' ');
      buf.write(s);
    }
    if (buf.isNotEmpty) chunks.add(buf.toString().trim());
    return chunks.isEmpty ? [text] : chunks;
  }
}

// Die Prompt-Templates (Cleanup + Summary) leben jetzt pro Sprache in
// core/lang/language_config.dart — die deutschen sind dort BYTE-IDENTISCH
// hierher umgezogen (Mehrsprachigkeits-Umbau 2026-07-10), inklusive der
// hart erarbeiteten Prompt-Historie als Kommentar:
// - Cleaned-Prompt STRIKT WÖRTLICH getrimmt (frühere „umformulieren"-Varianten
//   verdichteten/umdichteten auf langem Chunk-Text — Fakten fielen weg).
// - Rechtschreib-Korrektur bewusst in der STRENGEN „nur eindeutige Fehler"-Regel.
// - SYNC: der deutsche Prompt ist identisch zu scratchpad/cleanup_probe.py
//   (Werkbank = Prüfstand; Ollama trotz greedy nicht lauf-stabil → seed=42,
//   finale Wahrheit ist das Gerät mit echtem .task-Modell).
// - Summary verdichtet 1:1 (gleiche Anzahl/Reihenfolge → Kategorie/Farbe pro
//   Bullet bleibt), Guards verwerfen falsche Anzahl/Übersetzungen.
