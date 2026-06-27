import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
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
  Future<Result<CleanupResult>> clean(String rawText) async {
    try {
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
      final chunks = _chunkBySentences(rawText, 450);
      final cleanedParts = <String>[];

      for (final chunk in chunks) {
        var raw = '';
        try {
          final session = await model.createSession();
          try {
            final prompt =
                kCleanupPromptTemplate.replaceFirst('{{TRANSKRIPT}}', chunk);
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

        cleanedParts.add(acceptCleanedChunk(raw, chunk));
      }

      final cleaned = cleanedParts.join(' ').trim();
      final finalCleaned = cleaned.isEmpty ? rawText : cleaned;
      final segments = _splitSentences(finalCleaned);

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
  Future<Result<List<String>>> summarize(List<String> keySentences) async {
    try {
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
      final prompt = kSummaryPromptTemplate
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

      final accepted = acceptSummary(raw, sentences.length);
      if (accepted == null) {
        return Err(StateError('Summary unbrauchbar (Anzahl/Sprache) — Fallback'));
      }
      // Echo-Schutz pro Bullet: verwaiste (abgeschriebene) Bullets → wörtlicher
      // Quellsatz. Behält die guten Verdichtungen, ersetzt nur die erfundenen.
      return Ok([
        for (var i = 0; i < accepted.length; i++)
          relateOrFallback(accepted[i], sentences[i]),
      ]);
    } catch (e, st) {
      return Err(e, stackTrace: st);
    }
  }

  /// Entscheidet für EIN Cleanup-Stück, ob die Modell-Ausgabe brauchbar ist,
  /// sonst behält es das Rohstück WÖRTLICH. Genau diese Logik ruft `clean()` pro
  /// Chunk auf — hier ausgelagert, damit Host-Tests denselben Pfad prüfen
  /// (kaputtes JSON/leer → Rohstück; Übersetzung ins Englische → Rohstück, sonst
  /// kippt der Eintrag und die deutsche e5-Klassifikation bricht ein). Öffentlich
  /// für Unit-Tests.
  static String acceptCleanedChunk(String raw, String originalChunk) {
    final part = _parseCleaned(raw);
    if (part == null || part.isEmpty || !looksGerman(part)) return originalChunk;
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
  static List<String>? acceptSummary(String raw, int expectedCount) {
    final bullets = parseBullets(raw);
    if (bullets == null ||
        bullets.length != expectedCount ||
        bullets.any((b) => b.trim().isEmpty) ||
        !looksGerman(bullets.join(' '))) {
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
  static String relateOrFallback(String bullet, String source) =>
      sharesContentWord(bullet, source) ? bullet : source;

  /// True, wenn [a] und [b] mindestens ein Inhaltswort teilen (Wörter ab 4
  /// Zeichen ohne häufige Funktions-/Füllwörter). Öffentlich für Unit-Tests.
  static bool sharesContentWord(String a, String b) {
    final wb = _contentWords(b);
    return _contentWords(a).any(wb.contains);
  }

  static const _stopWords = <String>{
    'oder', 'aber', 'denn', 'dann', 'auch', 'noch', 'sehr', 'mehr', 'wegen',
    'etwas', 'einfach', 'schon', 'ganz', 'dass', 'weil', 'wenn', 'hier', 'nach',
    'über', 'unter', 'eine', 'einen', 'einem', 'einer', 'eines', 'diese',
    'dieser', 'dieses', 'habe', 'hatte', 'wollte', 'sein', 'seine', 'mein',
    'meine', 'meiner', 'meinem', 'meinen', 'mich', 'mir', 'dich', 'dir', 'sich',
    'wieder', 'immer', 'heute', 'wurde', 'worden', 'gewesen', 'richtig',
    'total', 'echt', 'voll', 'halt', 'also', 'irgendwie',
  };

  static Set<String> _contentWords(String s) => s
      .toLowerCase()
      .split(RegExp(r'[^a-zäöüß0-9]+'))
      .where((w) => w.length >= 4 && !_stopWords.contains(w))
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

  // Grobe Deutsch-Heuristik gegen Qwens gelegentliches Übersetzen: überwiegen
  // typische englische Funktionswörter die deutschen, gilt der Text als nicht
  // deutsch → Fallback auf den wörtlichen Satz. Öffentlich für Unit-Tests.
  static bool looksGerman(String s) {
    final t = ' ${s.toLowerCase()} ';
    const en = [
      ' the ', ' and ', ' is ', ' was ', ' to ', ' of ', ' with ', ' today ',
      ' feel ', ' work ', ' my ', ' i ',
    ];
    const de = [
      ' und ', ' ich ', ' der ', ' die ', ' das ', ' mit ', ' war ', ' heute ',
      ' nicht ', ' ein ', ' mich ', ' mir ',
    ];
    final enHits = en.where(t.contains).length;
    final deHits = de.where(t.contains).length;
    return deHits >= enHits;
  }

  // Parst nur `cleaned` aus der Modell-Antwort. Robust gegen Markdown-Fences/
  // Prefixe (schneidet vom ersten '{' bis zum letzten '}'). null bei kaputtem
  // JSON → Caller behält das Rohstück. Die Segmente kommen NICHT vom Modell,
  // sondern aus dem Satz-Split des kombinierten cleaned. Eine Summary liefert
  // das LLM bewusst nicht — die baut die Pipeline extraktiv.
  static String? _parseCleaned(String raw) {
    var text = raw.trim();
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    text = text.substring(start, end + 1);
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      return stripFillers(stripAnnotations(
          fixMojibake((decoded['cleaned'] as String?)?.trim() ?? '')));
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
    const map = {
      'Ã¤': 'ä', 'Ã¶': 'ö', 'Ã¼': 'ü',
      'Ã„': 'Ä', 'Ã–': 'Ö', 'Ãœ': 'Ü',
      'ÃŸ': 'ß', 'Ã': 'ß',
      'â‚¬': '€', 'â€ž': '„', 'â€œ': '“', 'â€™': '’', 'â€“': '–', 'â€¦': '…',
    };
    var out = s;
    map.forEach((bad, good) => out = out.replaceAll(bad, good));
    return out;
  }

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
  static String stripFillers(String s) {
    var out = s
        // Denkpausen-/Zögerlaute (ähm, äh, öhm, öh, hm, mhm …) — INHALTSLEER,
        // darum deterministisch raus. Der Prompt listet sie zwar, aber das LLM
        // lässt sie am langen Geräte-Text durch (Befund 2026-07-08: „…ganz
        // bewusst ähm einen harten Cut", „Muss ich echt öhm dringender…"). WICHTIG:
        // Dart-`\b` ist ASCII-only, „\bä…" matcht NIE (ä ist kein \w) → dann würde
        // fälschlich nur „hm" aus „ähm" gegriffen und ein „ä" bliebe stehen. Darum
        // eigene Buchstaben-Grenzen MIT Umlauten. Das verhindert Wort-Treffer wie
        // „ihm", „Ohm", „Rhythmus". Auch Mehrfachvokale („äähm", „hmm").
        .replaceAll(
            RegExp(r'(?<![A-Za-zÄÖÜäöüß])(?:ä+h+m*|ö+h+m*|hm+|mhm+)(?![A-Za-zÄÖÜäöüß])',
                caseSensitive: false),
            ' ')
        // Mehrwort-Hedges: „(ja) ich sag(e) mal", „sag(e) ich mal".
        .replaceAll(
            RegExp(r'\b(?:ja\s+)?ich\s+sag(?:e)?\s+mal\b',
                caseSensitive: false),
            ' ')
        .replaceAll(
            RegExp(r'\bsag(?:e)?\s+ich\s+mal\b', caseSensitive: false), ' ')
        // Einzelne, eindeutige Füllwörter (nur klein, Wortgrenzen).
        .replaceAll(RegExp(r'\b(?:halt|quasi|sozusagen)\b'), ' ');
    // Aufräumen: Leerzeichen vor Satzzeichen, Komma-Dopplungen, Mehrfach-Spaces.
    out = out
        .replaceAllMapped(RegExp(r'\s+([.,!?])'), (m) => m.group(1)!)
        .replaceAll(RegExp(r',(?:\s*,)+'), ',')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return out;
  }

  // Zerlegt Text an Satzgrenzen in Stücke bis ~maxChars.
  static List<String> _chunkBySentences(String text, int maxChars) {
    final sentences = _splitSentences(text);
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

  // Satz-Split (geteilter Helfer, core/text/text_utils.dart): jeder Satz ist ein
  // wörtlicher Teilstring von cleaned (für die garantierte Inline-Färbung).
  static List<String> _splitSentences(String text) => splitSentences(text);
}

// Prompt-Template — hier zentral gepflegt. Der clean()-Prompt liefert NUR
// cleaned (deutscher Fließtext); Segmente bildet der Code per Satz-Split.
// Die Zusammenfassung verdichtet ein zweiter Prompt (summarize()) die bereits
// EINGEORDNETEN Kernaussagen zu je einem knappen Stichpunkt — mit Deutsch-Guard
// und wörtlichem Fallback (siehe summarize()). Früher rein extraktiv; jetzt
// „auf den Punkt" per LLM, aber abgesichert (die KI verdichtet vorhandene
// Aussagen, sie erfindet keine — Guards verwerfen Halluzinationen/Übersetzungen).
//
// Cleaned-Prompt ist STRIKT WÖRTLICH getrimmt (lokal gegen qwen2.5:1.5b greedy am
// echten Geräte-Transkript verifiziert). Frühere „umformulieren/glätten"-Varianten
// verleiteten das Modell auf langem/gechunktem Text zum Verdichten und Umdichten:
// Fakten fielen weg („im Stau"), Wörter kippten („zur Abend gegessen" → „zusammen-
// gezogen"), und es entstanden falsche Kausalketten. Daher: so WENIG wie möglich
// ändern, nur Füllwörter + eindeutige Grammatik/Zeichen, KEINE neuen Zusammenhänge,
// lange Run-on-Sätze in kurze Sätze TRENNEN (hilft auch der Klassifikation).
// SYNC: identisch zu scratchpad/cleanup_probe.py (dortige Werkbank ist der Prüfstand).
// Rechtschreib-Korrektur (2026-07-06): „Rechtschreibung" steht bewusst in der
// STRENGEN „nur eindeutige Fehler"-Regel — minimal-invasiv, um das Modell nicht
// zum freien Umformulieren einzuladen. Spot-Check (Ollama-Proxy): „baim artzt"→
// „beim Arzt", „das"→„dass", „gemuse"→„Gemüse" ✓ bei erhaltenen Fakten.
// Messbarkeits-Befund dabei: Ollama ist trotz temperature 0/top_k 1 NICHT
// lauf-stabil (KV-Cache-Zustand) — einzelne Suite-Läufe taugen nicht als
// A/B-Beweis für Prompt-Nuancen; die Werkbank pinnt jetzt seed=42, die finale
// Wahrheit bleibt das Gerät (echtes .task-Modell).
const kCleanupPromptTemplate = '''
Du bereinigst ein wörtliches Transkript einer gesprochenen deutschen Tagebuch-Notiz. Antworte NUR mit einem JSON-Objekt {"cleaned": "..."} auf Deutsch (niemals übersetzen).

Regeln für "cleaned" — ändere so WENIG wie möglich, übernimm den Text so WÖRTLICH wie möglich:
- Entferne nur Füllwörter (ähm, äh, öhm, öh, hm, mhm, halt, also, ja, genau, einfach, echt, voll, irgendwie, eben, quasi, sozusagen, sag ich mal) und wörtliche Wiederholungen/Versprecher.
- Korrigiere nur eindeutige Fehler in Rechtschreibung, Grammatik, Satzzeichen und Groß-/Kleinschreibung.
- Verändere KEIN Wort, das einen Fakt trägt. Fasse NICHTS zusammen, kürze NICHTS, erfinde NICHTS, deute NICHTS.
- Baue KEINE neuen Zusammenhänge: füge kein "weil"/"da"/"denn" ein, das im Original nicht steht.
- Teile sehr lange Sätze mit mehreren Aussagen in EINZELNE kurze Sätze (an "und"/"dann"/"denn"), aber ohne den Wortlaut zu ändern.
- Ist eine Stelle unklar, abgebrochen oder unverständlich, übernimm sie möglichst WÖRTLICH — rate NICHT und erfinde keinen Ersatz.
- Behalte Reihenfolge und Anzahl der Aussagen bei. Entferne Geräusch-Anmerkungen (*Sie schreit*, [Musik]).

Beispiel:
Rohtext: "ähm also heute hatte ich voll den streit mit meiner frau wegen dem geld und danach bin ich joggen ja so war das eben"
Antwort: {"cleaned":"Heute hatte ich Streit mit meiner Frau wegen dem Geld. Danach bin ich joggen gegangen."}

Antworte NUR mit dem JSON-Objekt, ohne weiteren Text.

Rohtext: {{TRANSKRIPT}}
''';

// Summary-Prompt: verdichtet die eingeordneten Kernaussagen 1:1 zu je einem
// knappen Stichpunkt (gleiche Anzahl/Reihenfolge → die Pipeline behält Kategorie
// & Farbe pro Bullet). Deutsch erzwungen; Guards in summarize() verwerfen falsche
// Anzahl oder Übersetzungen und fallen auf den wörtlichen Satz zurück.
const kSummaryPromptTemplate = '''
Du fasst die Kernaussagen einer deutschen Tagebuch-Notiz zu Stichpunkten zusammen. Bringe JEDEN der folgenden {{N}} Sätze auf EINEN kurzen, prägnanten deutschen Stichpunkt — auf den Punkt, ohne Füllwörter, ohne Nebensatz-Ballast. Erfinde nichts, ergänze nichts, deute nichts. Antworte NUR mit einem JSON-Array aus GENAU {{N}} Strings, in gleicher Reihenfolge, auf Deutsch (niemals übersetzen).

Beispiel:
Sätze:
1. Heute hatte ich ziemlich Streit mit meiner Frau wegen dem Geld.
2. Danach bin ich noch eine Runde joggen gegangen.
Antwort: ["Streit mit Frau wegen Geld","Joggen gewesen"]

Sätze:
{{SAETZE}}

Antworte NUR mit dem JSON-Array.
''';
