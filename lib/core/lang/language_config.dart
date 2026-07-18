// Zentrale Sprach-Konfiguration der Pipeline — die EINE Stelle, an der die
// Sprach-Bindung sitzt (docs/phase2/Mehrsprachigkeit_Plan.md §c). Pro Sprache:
// Whisper-Flag (= code), Cleanup-/Summary-Prompt, Füllwort-Muster, Stoppwörter +
// Wortzeichenklasse (Echo-Guard), Sprach-Marker (Übersetzungs-Guard), Satz-
// Split-Muster und Task-Strategie. Die Neutral-Referenz des Classifiers liegt
// ebenfalls hier.
//
// HARTE INVARIANTE: die 'de'-Config ist BYTE-IDENTISCH zu den früheren
// Konstanten (gemma_cleanup_service.dart / text_utils.dart /
// embedding_classifier.dart Stand 2026-07-10) — Deutsch verhält sich exakt wie
// vor dem Mehrsprachigkeits-Umbau. Bei Qualitäts-Tuning immer BEIDE Seiten der
// SYNC-Paare ändern (scratchpad/cleanup_probe.py, e5_classifier.py).
//
// Neue Sprache hinzufügen = hier einen Eintrag ergänzen (+ ARB-Datei fürs UI),
// kein Code-Umbau. Nicht-de-Configs sind Erst-Übersetzungen OHNE Gold-Set —
// TODO(phase3): pro Sprache Gold-Set + Kalibrierung (real_suite.py-Methodik).

class LanguageConfig {
  const LanguageConfig({
    required this.code,
    required this.cleanupPrompt,
    required this.summaryPrompt,
    required this.titlePrompt,
    required this.titleExample,
    required this.taskMarkers,
    required this.taskExcludeMarkers,
    required this.taskBinaryPrompt,
    required this.fillerPatterns,
    required this.stopWords,
    required this.wordSplitPattern,
    required this.languageMarkers,
    required this.counterMarkers,
    required this.sentenceSplitPattern,
    required this.meaningfulCharPattern,
    required this.clauseSplitPattern,
    required this.runOnBoundaryPattern,
    required this.neutralExamples,
    required this.autoTasks,
    this.neutralMargin,
  });

  /// ISO-639-1 — zugleich das Whisper-`language`-Flag (sherpa/OpenAI-Codes).
  final String code;

  /// Cleanup-Prompt mit Platzhalter {{TRANSKRIPT}} (near-verbatim-Kontrakt).
  final String cleanupPrompt;

  /// Summary-Prompt mit Platzhaltern {{N}} und {{SAETZE}} (1:1-Verdichtung).
  final String summaryPrompt;

  /// Titel-Prompt mit Platzhalter {{TEXT}} — verdichtet die Kernaussagen zu
  /// EINER sehr kurzen Überschrift (3–6 Wörter). Klartext-Antwort (kein JSON:
  /// first-line-Parsing ist für das 1.5B robuster); Guard `acceptTitle`
  /// verwirft unbrauchbare Ausgaben → Titel bleibt dann leer.
  final String titlePrompt;

  /// Die Antwort des Few-Shot-Beispiels im [titlePrompt]. Der Titel-Guard
  /// verwirft NUR eine Ausgabe, die exakt diesem Beispiel entspricht (das kleine
  /// LLM schreibt es bei inhaltsarmem Input gelegentlich ab) — abstrahierende
  /// Titel, die kein Wort mit der Quelle teilen, kommen bewusst durch.
  final String titleExample;

  /// Intent-Marker (Modalverben etc.) fuer den Aufgaben-VORFILTER (Hybrid). Hohe
  /// Recall: ueberselektiert bewusst Kandidaten; der LLM-ja/nein entscheidet endgueltig.
  final RegExp taskMarkers;

  /// Ausschluss fuer Kandidaten, die trotz Marker keine Aufgabe sind (Redewendung
  /// "muss sagen"). Minimal — den Rest macht der LLM-ja/nein.
  final RegExp taskExcludeMarkers;

  /// Binaer-Prompt (Platzhalter {{SATZ}}) — der LLM antwortet 1 (Aufgabe) / 0 (keine)
  /// je Kandidat. Zuverlaessiger als das Herauspicken aus einer Liste (1.5B, Geraet).
  final String taskBinaryPrompt;

  /// Deterministisch zu entfernende Füllwörter/Zögerlaute (stripFillers) —
  /// bewusst konservativ: NUR inhaltsleere Muster, der Rest bleibt dem Prompt.
  final List<RegExp> fillerPatterns;

  /// Häufige Funktions-/Füllwörter (≥4 Zeichen) für den Echo-Guard.
  final Set<String> stopWords;

  /// Zeichenklasse, an der Inhaltswörter getrennt werden (Echo-Guard).
  final RegExp wordSplitPattern;

  /// Funktionswort-Marker der ZIELsprache (Übersetzungs-Guard): überwiegen die
  /// [counterMarkers], gilt die LLM-Ausgabe als übersetzt → wörtlicher Fallback.
  final List<String> languageMarkers;

  /// Marker der wahrscheinlichsten Übersetzungs-Zielsprache (meist Englisch;
  /// für Englisch selbst: Deutsch).
  final List<String> counterMarkers;

  /// Satz-Split (Lookahead auf Satzanfangs-Zeichen der Sprache).
  final RegExp sentenceSplitPattern;

  /// Mindest-Inhalt eines Segments (Buchstaben/Ziffern der Sprache).
  final RegExp meaningfulCharPattern;

  /// Komma + starke Konjunktion → Klausel-Grenze.
  final RegExp clauseSplitPattern;

  /// Konjunktion + Satzanfangs-Wort → Run-on-Grenze (lange Sprech-Sätze).
  final RegExp runOnBoundaryPattern;

  /// Floskel-/Meta-Sätze als Neutral-Referenz des e5-Classifiers (Centroid).
  final String neutralExamples;

  /// **Vestigial (2026-07-12):** war das Gate „Regex (de) vs. LLM (non-de)". Seit
  /// alle Sprachen den Hybrid-LLM-Schritt (`extractTasks`) nutzen, ist dies bei
  /// ALLEN Sprachen `false` und der Regex-Zweig unerreichbar — bleibt nur als
  /// Rollback-Schalter. TODO(phase3): entfernen (mit task_extraction.dart), sobald
  /// der Hybrid am Gerät breit bestätigt ist.
  final bool autoTasks;

  /// Optionaler Sprach-Override der Neutral-Marge des Classifiers (Default: die
  /// globale `kNeutralMargin`). Nur setzen, wenn ein Gold-Set der Sprache zeigt,
  /// dass sie eine andere Marge braucht (WP-4) — die PC-Smoke-Messung (2026-07-11)
  /// trug 0.004 für de/it/es/fr. Finanzen behält seine strengere Sondermarge.
  final double? neutralMargin;
}

/// Config für [code]; unbekannte Codes fallen auf Deutsch zurück (Quellsprache).
LanguageConfig languageConfigFor(String code) =>
    kLanguageConfigs[code] ?? kLanguageConfigs['de']!;

// CJK-Erkennung: Qwen kippt bei Fehlläufen gelegentlich ins Chinesische. Solche
// Ausgaben sind in JEDER Zielsprache eine Übersetzung → verwerfen. (Für Deutsch
// ist das eine reine Verbesserung: die alte de/en-Heuristik ließ CJK mit 0:0
// durch.)
final RegExp kCjkPattern = RegExp(r'[一-鿿぀-ヿ가-힯]');

/// Übersetzungs-Guard: sieht [s] nach der Zielsprache von [cfg] aus?
/// Gleiche Mechanik wie die frühere `looksGerman`-Heuristik (Ziel-Marker ≥
/// Gegen-Marker), plus CJK-Reject.
bool looksLikeLanguage(String s, LanguageConfig cfg) {
  if (kCjkPattern.hasMatch(s)) return false;
  final t = ' ${s.toLowerCase()} ';
  final hits = cfg.languageMarkers.where(t.contains).length;
  final counter = cfg.counterMarkers.where(t.contains).length;
  return hits >= counter;
}

// Englische Funktionswort-Marker — Gegen-Marker fast aller Sprachen (Qwen
// übersetzt versehentlich am ehesten ins Englische). Byte-identisch zur
// früheren `looksGerman`-en-Liste.
const _enMarkers = [
  ' the ', ' and ', ' is ', ' was ', ' to ', ' of ', ' with ', ' today ',
  ' feel ', ' work ', ' my ', ' i ',
];

// Für Italienisch ohne ' i ' (dort ist „i" ein Plural-Artikel — der EN-Marker
// würde sonst korrekten italienischen Text als Übersetzung fehldeuten).
const _enMarkersNoI = [
  ' the ', ' and ', ' is ', ' was ', ' to ', ' of ', ' with ', ' today ',
  ' feel ', ' work ', ' my ',
];

const _deMarkers = [
  ' und ', ' ich ', ' der ', ' die ', ' das ', ' mit ', ' war ', ' heute ',
  ' nicht ', ' ein ', ' mich ', ' mir ',
];

final Map<String, LanguageConfig> kLanguageConfigs = {
  // ───────────────────────────── DEUTSCH ─────────────────────────────
  // BYTE-IDENTISCH zu den früheren Konstanten — nicht anfassen ohne
  // Gold-Set-Messung (real_suite.py) + cleanup_probe.py-SYNC.
  'de': LanguageConfig(
    code: 'de',
    cleanupPrompt: '''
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
''',
    summaryPrompt: '''
Du fasst die Kernaussagen einer deutschen Tagebuch-Notiz zu Stichpunkten zusammen. Bringe JEDEN der folgenden {{N}} Sätze auf EINEN kurzen, prägnanten deutschen Stichpunkt — auf den Punkt, ohne Füllwörter, ohne Nebensatz-Ballast. Erfinde nichts, ergänze nichts, deute nichts. Antworte NUR mit einem JSON-Array aus GENAU {{N}} Strings, in gleicher Reihenfolge, auf Deutsch (niemals übersetzen).

Beispiel:
Sätze:
1. Heute hatte ich ziemlich Streit mit meiner Frau wegen dem Geld.
2. Danach bin ich noch eine Runde joggen gegangen.
Antwort: ["Streit mit Frau wegen Geld","Joggen gewesen"]

Sätze:
{{SAETZE}}

Antworte NUR mit dem JSON-Array.
''',
    titlePrompt: '''
Gib dieser Tagebuch-Notiz eine sehr kurze Überschrift auf Deutsch (niemals übersetzen): 3 bis 6 Wörter, sachlich, keine Deutung, nichts erfinden — nur was im Text steht. Kein Punkt am Ende, keine Anführungszeichen.
Fasse das HAUPTTHEMA in EINER kurzen Phrase zusammen — zähle NICHT alle Punkte auf, wiederhole nichts.
Antworte NUR mit der Überschrift, ohne weiteren Text.

Beispiel:
Notiz: Heute hatte ich Streit mit meiner Frau wegen dem Geld. Danach bin ich joggen gegangen.
Antwort: Streit wegen Geld, danach joggen

Notiz: {{TEXT}}
Antwort:''',
    titleExample: 'Streit wegen Geld, danach joggen',
    taskMarkers: RegExp(
        r'\b(muss|müssen|musst|will|willst|wollen|möchte|möchten|möchtest|soll|sollst|sollen|sollte|solltest|werde|wirst|werden|plane|planen|brauche|vorhabe|vorhaben)\b|\bnicht vergessen\b|\bhabe? vor\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\b(muss|müssen|musst)\b[^,.!?]*\b(sagen|zugeben|gestehen|ehrlich)\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Entscheide, ob dieser Satz eine konkrete, noch offene AUFGABE ist — etwas, das die Person in Zukunft noch erledigen will, muss oder möchte (z. B. anrufen, einkaufen, bezahlen, hingehen). Bereits Erledigtes/Vergangenes, Redewendungen, bloße Wünsche oder Zustände und Fragen sind KEINE Aufgabe.
Antworte NUR mit 1 (Aufgabe) oder 0 (keine).
Satz: "{{SATZ}}"
''',
    fillerPatterns: [
      // Denkpausen-/Zögerlaute — eigene Buchstaben-Grenzen MIT Umlauten
      // (Dart-\b ist ASCII-only; Details s. frühere stripFillers-Doku).
      RegExp(
          r'(?<![A-Za-zÄÖÜäöüß])(?:ä+h+m*|ö+h+m*|hm+|mhm+)(?![A-Za-zÄÖÜäöüß])',
          caseSensitive: false),
      // Mehrwort-Hedges: „(ja) ich sag(e) mal", „sag(e) ich mal".
      RegExp(r'\b(?:ja\s+)?ich\s+sag(?:e)?\s+mal\b', caseSensitive: false),
      RegExp(r'\bsag(?:e)?\s+ich\s+mal\b', caseSensitive: false),
      // Einzelne, eindeutige Füllwörter (nur klein, Wortgrenzen).
      RegExp(r'\b(?:halt|quasi|sozusagen)\b'),
    ],
    stopWords: const {
      'oder', 'aber', 'denn', 'dann', 'auch', 'noch', 'sehr', 'mehr', 'wegen',
      'etwas', 'einfach', 'schon', 'ganz', 'dass', 'weil', 'wenn', 'hier',
      'nach', 'über', 'unter', 'eine', 'einen', 'einem', 'einer', 'eines',
      'diese', 'dieser', 'dieses', 'habe', 'hatte', 'wollte', 'sein', 'seine',
      'mein', 'meine', 'meiner', 'meinem', 'meinen', 'mich', 'mir', 'dich',
      'dir', 'sich', 'wieder', 'immer', 'heute', 'wurde', 'worden', 'gewesen',
      'richtig', 'total', 'echt', 'voll', 'halt', 'also', 'irgendwie',
    },
    wordSplitPattern: RegExp(r'[^a-zäöüß0-9]+'),
    languageMarkers: _deMarkers,
    counterMarkers: _enMarkers,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-ZÄÖÜ0-9"„])'),
    meaningfulCharPattern: RegExp(r'[A-Za-zÄÖÜäöüß0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:und|dann|aber|oder|sondern|denn)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:und|aber|oder|denn)\s+'
      r'(?=(?:ich|du|er|sie|es|wir|ihr|man|dann|danach|deshalb|darum|jetzt|heute|seitdem|seither|außerdem|anschließend)\b)',
      caseSensitive: false,
    ),
    neutralExamples: 'Wie läuft es so bei dir? Es geht mir soweit ganz okay. '
        'Mehr gibt es dazu eigentlich nicht zu sagen. Heute war ein ganz gewöhnlicher Tag. '
        'Im Großen und Ganzen war alles normal. Ja, das passt schon so. '
        'Nichts Besonderes ist heute passiert. Alles läuft seinen gewohnten Gang. '
        'Einen schönen guten Abend zusammen. Ich spreche hier einfach mal frei ins Mikrofon. '
        'Ich halte kurz fest, wie mein Tag heute so war. Ich fange mal ganz vorne an zu erzählen. '
        'Wie gesagt, ich erzähle jetzt einfach ein bisschen von meinem Tag. '
        'Das kann ich auf jeden Fall so sagen.',
    // Deutsch nutzt jetzt EBENFALLS den LLM-Task-Schritt (Entscheidung 2026-07-12:
    // die Regex fand am Gerät nur 1 von 4 To-dos, der LLM 3). Regex-Code bleibt für
    // Rollback, bis der LLM am Gerät ≥ Regex bestätigt ist. Dann task_extraction.dart löschen.
    autoTasks: false,
  ),

  // ───────────────────────────── ENGLISCH ─────────────────────────────
  'en': LanguageConfig(
    code: 'en',
    cleanupPrompt: '''
You are cleaning up a verbatim transcript of a spoken English diary note. Reply ONLY with a JSON object {"cleaned": "..."} in English (never translate).

Rules for "cleaned" — change as LITTLE as possible, keep the text as VERBATIM as possible:
- Remove only filler words (um, uh, erm, hmm, well, like, you know, I mean, kind of, sort of, basically, actually) and literal repetitions/false starts.
- Fix only unambiguous errors in spelling, grammar, punctuation and capitalization.
- Do NOT change any word that carries a fact. Do NOT summarize, shorten, invent or interpret ANYTHING.
- Do NOT build new connections: do not insert "because"/"since"/"so" if it is not in the original.
- Split very long sentences with several statements into SEPARATE short sentences (at "and"/"then"), but without changing the wording.
- If a passage is unclear, cut off or unintelligible, keep it as VERBATIM as possible — do NOT guess and do not invent a replacement.
- Keep the order and number of statements. Remove noise annotations (*she screams*, [music]).

Example:
Raw text: "um so today I had like a huge fight with my wife about the money and then I went jogging yeah that was it"
Answer: {"cleaned":"Today I had a huge fight with my wife about the money. Then I went jogging."}

Reply ONLY with the JSON object, no other text.

Raw text: {{TRANSKRIPT}}
''',
    summaryPrompt: '''
You are condensing the key statements of an English diary note into bullet points. Turn EACH of the following {{N}} sentences into ONE short, crisp English bullet — to the point, no filler words, no subordinate-clause baggage. Do not invent, add or interpret anything. Reply ONLY with a JSON array of EXACTLY {{N}} strings, in the same order, in English (never translate).

Example:
Sentences:
1. Today I had quite a fight with my wife about the money.
2. Afterwards I went for another run.
Answer: ["Fight with wife about money","Went running"]

Sentences:
{{SAETZE}}

Reply ONLY with the JSON array.
''',
    titlePrompt: '''
Give this diary note a very short heading in English (never translate): 3 to 6 words, factual, no interpretation, invent nothing — only what is in the text. No trailing period, no quotation marks.
Capture the MAIN TOPIC in ONE short phrase — do NOT enumerate every point, do not repeat.
Reply ONLY with the heading, no other text.

Example:
Note: Today I had a fight with my wife about the money. Then I went jogging.
Answer: Fight about money, then jogging

Note: {{TEXT}}
Answer:''',
    titleExample: 'Fight about money, then jogging',
    taskMarkers: RegExp(
        r'\b(have to|has to|need to|needs to|want to|wants to|must|should|ought to|going to|gonna|will|plan to|remember to)\b|\bdon.?t forget\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\b(have to|must)\b[^,.!?]*\b(say|admit)\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Decide whether this sentence is a concrete, still-open TASK — something the person still needs, wants or intends to do (e.g. call, buy, pay, go somewhere). Already-done/past things, figures of speech, mere wishes or states, and questions are NOT tasks.
Answer ONLY with 1 (task) or 0 (not).
Sentence: "{{SATZ}}"
''',
    fillerPatterns: [
      RegExp(r'\b(?:u+h+m*|u+m+|e+r+m+|h+m+m*|mhm+)\b', caseSensitive: false),
      RegExp(r'\byou know\b', caseSensitive: false),
      RegExp(r'\bi mean\b', caseSensitive: false),
    ],
    stopWords: const {
      'that', 'this', 'with', 'have', 'been', 'were', 'from', 'they', 'them',
      'their', 'would', 'could', 'should', 'about', 'just', 'really', 'very',
      'also', 'then', 'than', 'when', 'some', 'more', 'over', 'under', 'today',
      'again', 'always', 'because', 'there', 'here', 'what', 'which', 'going',
      'want', 'wanted', 'like', 'kind', 'sort', 'actually', 'basically',
    },
    wordSplitPattern: RegExp(r"[^a-z0-9']+"),
    languageMarkers: _enMarkers,
    counterMarkers: _deMarkers,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-Z0-9"])'),
    meaningfulCharPattern: RegExp(r'[A-Za-z0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:and|then|but|or|because|so)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:and|but|or|because)\s+'
      r'(?=(?:i|you|he|she|it|we|they|then|afterwards|so|now|today|also|therefore)\b)',
      caseSensitive: false,
    ),
    neutralExamples: "How are things with you? I'm doing okay so far. "
        "There isn't really much more to say about it. Today was a completely ordinary day. "
        'By and large everything was normal. Yeah, that works for me. '
        'Nothing special happened today. Everything is going its usual way. '
        "Good evening everyone. I'm just speaking freely into the microphone here. "
        "I'm just noting down how my day went. Let me start at the very beginning. "
        "Like I said, I'm just going to talk a bit about my day. "
        'I can definitely say that much.',
    autoTasks: false,
  ),

  // ───────────────────────────── SPANISCH ─────────────────────────────
  'es': LanguageConfig(
    code: 'es',
    cleanupPrompt: '''
Estás limpiando la transcripción literal de una nota de diario hablada en español. Responde SOLO con un objeto JSON {"cleaned": "..."} en español (nunca traduzcas).

Reglas para "cleaned" — cambia lo MENOS posible, conserva el texto lo más LITERAL posible:
- Elimina solo muletillas (eh, ehm, mmm, pues, bueno, o sea, en plan, tipo, digamos, vaya) y repeticiones literales/falsos comienzos.
- Corrige solo errores inequívocos de ortografía, gramática, puntuación y mayúsculas.
- NO cambies ninguna palabra que contenga un hecho. NO resumas, NO acortes, NO inventes, NO interpretes NADA.
- NO crees conexiones nuevas: no insertes "porque"/"ya que" si no está en el original.
- Divide frases muy largas con varias afirmaciones en frases cortas SEPARADAS (en "y"/"luego"), pero sin cambiar la redacción.
- Si un pasaje es confuso, está cortado o es ininteligible, consérvalo lo más LITERAL posible — NO adivines ni inventes un sustituto.
- Mantén el orden y el número de afirmaciones. Elimina anotaciones de ruido (*grita*, [música]).

Ejemplo:
Texto bruto: "eh pues hoy tuve una pelea enorme con mi mujer por el dinero y luego me fui a correr sí eso fue todo"
Respuesta: {"cleaned":"Hoy tuve una pelea enorme con mi mujer por el dinero. Luego me fui a correr."}

Responde SOLO con el objeto JSON, sin más texto.

Texto bruto: {{TRANSKRIPT}}
''',
    summaryPrompt: '''
Estás condensando las afirmaciones clave de una nota de diario en español en puntos breves. Convierte CADA una de las siguientes {{N}} frases en UN punto corto y conciso en español — al grano, sin muletillas, sin lastre de subordinadas. No inventes, no añadas, no interpretes nada. Responde SOLO con un array JSON de EXACTAMENTE {{N}} strings, en el mismo orden, en español (nunca traduzcas).

Ejemplo:
Frases:
1. Hoy tuve una buena pelea con mi mujer por el dinero.
2. Después salí a correr otra vez.
Respuesta: ["Pelea con mi mujer por dinero","Salí a correr"]

Frases:
{{SAETZE}}

Responde SOLO con el array JSON.
''',
    titlePrompt: '''
Dale a esta nota de diario un título muy corto en español (nunca traduzcas): de 3 a 6 palabras, objetivo, sin interpretar, sin inventar nada — solo lo que está en el texto. Sin punto final, sin comillas.
Resume el TEMA PRINCIPAL en UNA frase corta — NO enumeres todos los puntos, no repitas.
Responde SOLO con el título, sin más texto.

Ejemplo:
Nota: Hoy tuve una pelea con mi mujer por el dinero. Luego me fui a correr.
Respuesta: Pelea por dinero, luego a correr

Nota: {{TEXT}}
Respuesta:''',
    titleExample: 'Pelea por dinero, luego a correr',
    taskMarkers: RegExp(
        r'\b(tengo que|tienes que|hay que|quiero|quieres|debo|debes|debería|deberías|voy a|vas a|no olvidar|no olvides|tengo pensado)\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\b(tengo que|debo)\b[^,.!?]*\bdecir\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Decide si esta frase es una TAREA concreta y aún pendiente — algo que la persona todavía tiene que, quiere o piensa hacer (p. ej. llamar, comprar, pagar, ir). Lo ya hecho/pasado, las frases hechas, los meros deseos o estados y las preguntas NO son tareas.
Responde SOLO con 1 (tarea) o 0 (no).
Frase: "{{SATZ}}"
''',
    fillerPatterns: [
      RegExp(r'(?<![a-záéíóúüñ])(?:e+h+m*|m+m+m*|mhm+)(?![a-záéíóúüñ])',
          caseSensitive: false),
      RegExp(r'\bo sea\b', caseSensitive: false),
      RegExp(r'\ben plan\b', caseSensitive: false),
    ],
    stopWords: const {
      'pero', 'para', 'porque', 'cuando', 'este', 'esta', 'esto', 'estos',
      'estas', 'sobre', 'entre', 'también', 'algo', 'todo', 'toda', 'otra',
      'otro', 'siempre', 'ahora', 'después', 'tenía', 'había', 'quería',
      'estaba', 'sido', 'como', 'donde', 'mucho', 'mucha', 'bueno', 'pues',
    },
    wordSplitPattern: RegExp(r'[^a-záéíóúüñ0-9]+'),
    languageMarkers: const [
      ' el ', ' la ', ' los ', ' las ', ' que ', ' con ', ' hoy ', ' pero ',
      ' para ', ' una ', ' y ', ' es ',
    ],
    counterMarkers: _enMarkers,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-ZÁÉÍÓÚÑÜ0-9"¿¡])'),
    meaningfulCharPattern: RegExp(r'[A-Za-zÁÉÍÓÚÑÜáéíóúñü0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:y|e|pero|o|luego|entonces)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:y|pero|o|porque)\s+'
      r'(?=(?:yo|tú|él|ella|nosotros|ellos|ellas|luego|después|entonces|ahora|hoy|también|por eso)\b)',
      caseSensitive: false,
    ),
    neutralExamples: '¿Qué tal te va? Hasta ahora me va bastante bien. '
        'La verdad es que no hay mucho más que decir. Hoy fue un día completamente normal. '
        'En general todo estuvo normal. Sí, así está bien. '
        'Hoy no pasó nada especial. Todo sigue su curso habitual. '
        'Muy buenas noches a todos. Simplemente estoy hablando libremente al micrófono. '
        'Solo anoto brevemente cómo fue mi día. Voy a empezar desde el principio. '
        'Como dije, simplemente voy a contar un poco de mi día. '
        'Eso sí lo puedo decir con seguridad.',
    autoTasks: false,
  ),

  // ───────────────────────────── FRANZÖSISCH ─────────────────────────────
  'fr': LanguageConfig(
    code: 'fr',
    cleanupPrompt: '''
Tu nettoies la transcription littérale d'une note de journal parlée en français. Réponds UNIQUEMENT avec un objet JSON {"cleaned": "..."} en français (ne traduis jamais).

Règles pour "cleaned" — change le MOINS possible, garde le texte aussi LITTÉRAL que possible :
- Supprime uniquement les mots de remplissage (euh, hem, hmm, ben, bah, genre, quoi, en fait, du coup, voilà, disons) et les répétitions littérales/faux départs.
- Corrige uniquement les erreurs évidentes d'orthographe, de grammaire, de ponctuation et de majuscules.
- Ne change AUCUN mot porteur d'un fait. Ne résume RIEN, ne raccourcis RIEN, n'invente RIEN, n'interprète RIEN.
- Ne crée AUCUN lien nouveau : n'insère pas de « parce que »/« car » absent de l'original.
- Découpe les phrases très longues à plusieurs affirmations en phrases courtes SÉPARÉES (à « et »/« puis »), sans changer la formulation.
- Si un passage est flou, coupé ou incompréhensible, garde-le aussi LITTÉRAL que possible — ne devine PAS et n'invente pas de remplacement.
- Garde l'ordre et le nombre des affirmations. Supprime les annotations de bruit (*elle crie*, [musique]).

Exemple :
Texte brut : "euh donc aujourd'hui j'ai eu genre une grosse dispute avec ma femme à cause de l'argent et puis je suis allé courir voilà c'était ça"
Réponse : {"cleaned":"Aujourd'hui j'ai eu une grosse dispute avec ma femme à cause de l'argent. Puis je suis allé courir."}

Réponds UNIQUEMENT avec l'objet JSON, sans autre texte.

Texte brut : {{TRANSKRIPT}}
''',
    summaryPrompt: '''
Tu condenses les affirmations clés d'une note de journal en français en points courts. Transforme CHACUNE des {{N}} phrases suivantes en UN point court et précis en français — à l'essentiel, sans mots de remplissage, sans lest de subordonnées. N'invente rien, n'ajoute rien, n'interprète rien. Réponds UNIQUEMENT avec un tableau JSON d'EXACTEMENT {{N}} chaînes, dans le même ordre, en français (ne traduis jamais).

Exemple :
Phrases :
1. Aujourd'hui j'ai eu une sacrée dispute avec ma femme à cause de l'argent.
2. Ensuite je suis encore allé courir.
Réponse : ["Dispute avec ma femme pour l'argent","Allé courir"]

Phrases :
{{SAETZE}}

Réponds UNIQUEMENT avec le tableau JSON.
''',
    titlePrompt: '''
Donne à cette note de journal un titre très court en français (ne traduis jamais) : 3 à 6 mots, factuel, sans interprétation, n'invente rien — uniquement ce qui est dans le texte. Pas de point final, pas de guillemets.
Résume le THÈME PRINCIPAL en UNE courte phrase — n'énumère PAS tous les points, ne répète rien.
Réponds UNIQUEMENT avec le titre, sans autre texte.

Exemple :
Note : Aujourd'hui j'ai eu une dispute avec ma femme à cause de l'argent. Puis je suis allé courir.
Réponse : Dispute pour l'argent, puis course

Note : {{TEXT}}
Réponse :''',
    titleExample: "Dispute pour l'argent, puis course",
    taskMarkers: RegExp(
        r'\b(dois|doit|il faut|faut que|veux|veut|devrais|devrait|vais|va|ne pas oublier|prévois)\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\bdois\b[^,.!?]*\bdire\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Décide si cette phrase est une TÂCHE concrète encore à faire — quelque chose que la personne doit, veut ou compte encore faire (p. ex. appeler, acheter, payer, aller). Ce qui est déjà fait/passé, les expressions toutes faites, les simples souhaits ou états et les questions ne sont PAS des tâches.
Réponds UNIQUEMENT avec 1 (tâche) ou 0 (non).
Phrase : "{{SATZ}}"
''',
    fillerPatterns: [
      RegExp(r'(?<![a-zàâäéèêëîïôöùûüÿç])(?:e+u+h+|h+e+m+|h+m+m*|mhm+)(?![a-zàâäéèêëîïôöùûüÿç])',
          caseSensitive: false),
      RegExp(r'\ben fait\b', caseSensitive: false),
      RegExp(r'\bdu coup\b', caseSensitive: false),
    ],
    stopWords: const {
      'mais', 'pour', 'parce', 'quand', 'cette', 'avec', 'était', 'avait',
      'voulais', 'être', 'très', 'aussi', 'tout', 'toute', 'plus', 'encore',
      'toujours', 'maintenant', 'après', 'hier', 'comme', 'dans', 'chez',
      'donc', 'alors', 'voilà', 'genre', 'quoi', 'bien',
    },
    wordSplitPattern: RegExp(r"[^a-zàâäéèêëîïôöùûüÿçœæ0-9']+"),
    languageMarkers: const [
      ' le ', ' la ', ' les ', ' je ', ' avec ', ' que ', ' pas ', ' une ',
      ' est ', ' et ', ' mais ', " j'",
    ],
    counterMarkers: _enMarkers,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-ZÀÂÄÉÈÊËÎÏÔÖÙÛÜÇŒ0-9"«])'),
    meaningfulCharPattern: RegExp(r'[A-Za-zÀÂÄÉÈÊËÎÏÔÖÙÛÜÇŒàâäéèêëîïôöùûüÿçœæ0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:et|puis|mais|ou|donc|alors)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:et|mais|ou|car)\s+'
      r"(?=(?:je|tu|il|elle|on|nous|ils|elles|puis|ensuite|alors|maintenant|aujourd|donc|après|j')\b)",
      caseSensitive: false,
    ),
    neutralExamples: "Comment ça va chez toi ? Jusqu'ici ça va plutôt bien. "
        "Il n'y a pas grand-chose de plus à dire. Aujourd'hui était une journée tout à fait ordinaire. "
        "Dans l'ensemble tout était normal. Oui, ça me va comme ça. "
        "Rien de spécial ne s'est passé aujourd'hui. Tout suit son cours habituel. "
        'Bonsoir à tous. Je parle simplement librement dans le micro. '
        "Je note rapidement comment s'est passée ma journée. Je vais commencer par le tout début. "
        'Comme je disais, je vais juste raconter un peu ma journée. '
        'Ça, je peux le dire avec certitude.',
    autoTasks: false,
  ),

  // ───────────────────────────── ITALIENISCH ─────────────────────────────
  'it': LanguageConfig(
    code: 'it',
    cleanupPrompt: '''
Stai ripulendo la trascrizione letterale di una nota di diario parlata in italiano. Rispondi SOLO con un oggetto JSON {"cleaned": "..."} in italiano (non tradurre mai).

Regole per "cleaned" — cambia il MENO possibile, mantieni il testo il più LETTERALE possibile:
- Rimuovi solo intercalari (ehm, uhm, mah, cioè, insomma, tipo, diciamo, praticamente, allora) e ripetizioni letterali/false partenze.
- Correggi solo errori inequivocabili di ortografia, grammatica, punteggiatura e maiuscole.
- NON cambiare nessuna parola che contiene un fatto. NON riassumere, NON accorciare, NON inventare, NON interpretare NULLA.
- NON creare nuovi collegamenti: non inserire "perché"/"siccome" se non c'è nell'originale.
- Dividi frasi molto lunghe con più affermazioni in frasi brevi SEPARATE (su "e"/"poi"), ma senza cambiare la formulazione.
- Se un passaggio è poco chiaro, interrotto o incomprensibile, mantienilo il più LETTERALE possibile — NON indovinare e non inventare un sostituto.
- Mantieni l'ordine e il numero delle affermazioni. Rimuovi annotazioni di rumore (*urla*, [musica]).

Esempio:
Testo grezzo: "ehm allora oggi ho avuto tipo una litigata enorme con mia moglie per i soldi e poi sono andato a correre sì è stato così"
Risposta: {"cleaned":"Oggi ho avuto una litigata enorme con mia moglie per i soldi. Poi sono andato a correre."}

Rispondi SOLO con l'oggetto JSON, senza altro testo.

Testo grezzo: {{TRANSKRIPT}}
''',
    summaryPrompt: '''
Stai condensando le affermazioni chiave di una nota di diario in italiano in punti brevi. Trasforma OGNUNA delle seguenti {{N}} frasi in UN punto breve e conciso in italiano — dritto al punto, senza intercalari, senza zavorra di subordinate. Non inventare, non aggiungere, non interpretare nulla. Rispondi SOLO con un array JSON di ESATTAMENTE {{N}} stringhe, nello stesso ordine, in italiano (non tradurre mai).

Esempio:
Frasi:
1. Oggi ho avuto una bella litigata con mia moglie per i soldi.
2. Dopo sono andato di nuovo a correre.
Risposta: ["Litigata con mia moglie per i soldi","Andato a correre"]

Frasi:
{{SAETZE}}

Rispondi SOLO con l'array JSON.
''',
    titlePrompt: '''
Dai a questa nota di diario un titolo molto breve in italiano (non tradurre mai): da 3 a 6 parole, oggettivo, senza interpretare, senza inventare nulla — solo ciò che è nel testo. Niente punto finale, niente virgolette.
Riassumi il TEMA PRINCIPALE in UNA frase breve — NON elencare tutti i punti, non ripetere.
Rispondi SOLO con il titolo, senza altro testo.

Esempio:
Nota: Oggi ho avuto una litigata con mia moglie per i soldi. Poi sono andato a correre.
Risposta: Litigata per i soldi, poi corsa

Nota: {{TEXT}}
Risposta:''',
    titleExample: 'Litigata per i soldi, poi corsa',
    taskMarkers: RegExp(
        r'\b(devo|deve|bisogna|voglio|vuole|dovrei|dovrebbe|vado a|non dimenticare|ho intenzione)\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\bdevo\b[^,.!?]*\bdire\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Decidi se questa frase è un COMPITO concreto ancora da fare — qualcosa che la persona deve, vuole o intende ancora fare (es. chiamare, comprare, pagare, andare). Ciò che è già fatto/passato, i modi di dire, i semplici desideri o stati e le domande NON sono compiti.
Rispondi SOLO con 1 (compito) o 0 (no).
Frase: "{{SATZ}}"
''',
    fillerPatterns: [
      RegExp(r'(?<![a-zàèéìòù])(?:e+h+m+|u+h+m+|h+m+m*|mhm+)(?![a-zàèéìòù])',
          caseSensitive: false),
      // Dart-\b ist ASCII-only → um „cioè" (endet auf „è") eigene Grenzen mit
      // der italienischen Zeichenklasse (sonst greift der Trailing-\b nicht).
      RegExp(r'(?<![a-zàèéìòù])cioè(?![a-zàèéìòù])', caseSensitive: false),
      RegExp(r'\binsomma\b', caseSensitive: false),
    ],
    stopWords: const {
      'perché', 'quando', 'questo', 'questa', 'sono', 'stato', 'stata',
      'avevo', 'volevo', 'essere', 'molto', 'anche', 'tutto', 'tutta',
      'ancora', 'sempre', 'adesso', 'dopo', 'oggi', 'come', 'dove', 'cosa',
      'della', 'delle', 'degli', 'nella', 'proprio', 'davvero', 'insomma',
    },
    wordSplitPattern: RegExp(r"[^a-zàèéìòù0-9']+"),
    languageMarkers: const [
      ' il ', ' la ', ' che ', ' con ', ' non ', ' una ', ' sono ', ' oggi ',
      ' di ', ' e ', ' ho ', ' mi ',
    ],
    counterMarkers: _enMarkersNoI,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-ZÀÈÉÌÒÙ0-9"«])'),
    meaningfulCharPattern: RegExp(r'[A-Za-zÀÈÉÌÒÙàèéìòù0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:e|ed|poi|ma|o|allora)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:e|ed|ma|o|perché)\s+'
      r'(?=(?:io|tu|lui|lei|noi|loro|poi|dopo|allora|adesso|oggi|anche|quindi)\b)',
      caseSensitive: false,
    ),
    neutralExamples: 'Come va da te? Finora sto abbastanza bene. '
        "Non c'è molto altro da dire. Oggi è stata una giornata del tutto normale. "
        'Nel complesso era tutto normale. Sì, per me va bene così. '
        'Oggi non è successo niente di speciale. Tutto procede come al solito. '
        'Buonasera a tutti. Sto semplicemente parlando liberamente al microfono. '
        'Annoto brevemente come è andata la mia giornata. Comincio proprio dall’inizio. '
        'Come dicevo, racconto semplicemente un po’ della mia giornata. '
        'Questo lo posso dire con certezza.',
    autoTasks: false,
  ),

  // ───────────────────────────── PORTUGIESISCH ─────────────────────────────
  'pt': LanguageConfig(
    code: 'pt',
    cleanupPrompt: '''
Estás a limpar a transcrição literal de uma nota de diário falada em português. Responde APENAS com um objeto JSON {"cleaned": "..."} em português (nunca traduzas).

Regras para "cleaned" — muda o MÍNIMO possível, mantém o texto o mais LITERAL possível:
- Remove apenas bordões (ehm, hum, é, né, tipo, pois, então, digamos, basicamente) e repetições literais/falsos começos.
- Corrige apenas erros inequívocos de ortografia, gramática, pontuação e maiúsculas.
- NÃO mudes nenhuma palavra que contenha um facto. NÃO resumas, NÃO encurtes, NÃO inventes, NÃO interpretes NADA.
- NÃO cries ligações novas: não insiras "porque"/"já que" se não estiver no original.
- Divide frases muito longas com várias afirmações em frases curtas SEPARADAS (em "e"/"depois"), mas sem mudar a redação.
- Se uma passagem for confusa, cortada ou incompreensível, mantém-na o mais LITERAL possível — NÃO adivinhes nem inventes um substituto.
- Mantém a ordem e o número das afirmações. Remove anotações de ruído (*ela grita*, [música]).

Exemplo:
Texto bruto: "ehm então hoje tive tipo uma briga enorme com a minha mulher por causa do dinheiro e depois fui correr é foi isso"
Resposta: {"cleaned":"Hoje tive uma briga enorme com a minha mulher por causa do dinheiro. Depois fui correr."}

Responde APENAS com o objeto JSON, sem mais texto.

Texto bruto: {{TRANSKRIPT}}
''',
    summaryPrompt: '''
Estás a condensar as afirmações principais de uma nota de diário em português em pontos curtos. Transforma CADA uma das seguintes {{N}} frases em UM ponto curto e conciso em português — direto ao assunto, sem bordões, sem lastro de orações subordinadas. Não inventes, não acrescentes, não interpretes nada. Responde APENAS com um array JSON de EXATAMENTE {{N}} strings, na mesma ordem, em português (nunca traduzas).

Exemplo:
Frases:
1. Hoje tive uma bela briga com a minha mulher por causa do dinheiro.
2. Depois fui correr outra vez.
Resposta: ["Briga com a mulher por dinheiro","Fui correr"]

Frases:
{{SAETZE}}

Responde APENAS com o array JSON.
''',
    titlePrompt: '''
Dá a esta nota de diário um título muito curto em português (nunca traduzas): 3 a 6 palavras, objetivo, sem interpretar, sem inventar nada — apenas o que está no texto. Sem ponto final, sem aspas.
Resume o TEMA PRINCIPAL em UMA frase curta — NÃO enumeres todos os pontos, não repitas.
Responde APENAS com o título, sem mais texto.

Exemplo:
Nota: Hoje tive uma briga com a minha mulher por causa do dinheiro. Depois fui correr.
Resposta: Briga por dinheiro, depois corrida

Nota: {{TEXT}}
Resposta:''',
    titleExample: 'Briga por dinheiro, depois corrida',
    taskMarkers: RegExp(
        r'\b(tenho que|tenho de|preciso|quero|queres|devo|deves|deveria|vou|hei de|não esquecer|tenho pensado)\b',
        caseSensitive: false),
    taskExcludeMarkers: RegExp(
        r'\b(tenho que|tenho de|devo)\b[^,.!?]*\bdizer\b',
        caseSensitive: false),
    taskBinaryPrompt: '''
Decide se esta frase é uma TAREFA concreta ainda por fazer — algo que a pessoa ainda tem de, quer ou tenciona fazer (p. ex. telefonar, comprar, pagar, ir). O que já está feito/passado, as expressões feitas, os meros desejos ou estados e as perguntas NÃO são tarefas.
Responde APENAS com 1 (tarefa) ou 0 (não).
Frase: "{{SATZ}}"
''',
    fillerPatterns: [
      RegExp(r'(?<![a-záàâãéêíóôõúç])(?:e+h+m+|h+u+m+|u+h+m*|mhm+)(?![a-záàâãéêíóôõúç])',
          caseSensitive: false),
      // Dart-\b ist ASCII-only → um „né" (endet auf „é") eigene Grenzen mit der
      // portugiesischen Zeichenklasse (sonst greift der Trailing-\b nicht).
      RegExp(r'(?<![a-záàâãéêíóôõúç])né(?![a-záàâãéêíóôõúç])', caseSensitive: false),
      RegExp(r'\bou seja\b', caseSensitive: false),
    ],
    stopWords: const {
      'para', 'porque', 'quando', 'este', 'esta', 'isto', 'isso', 'essa',
      'esse', 'estava', 'tinha', 'queria', 'sido', 'muito', 'também', 'tudo',
      'toda', 'todo', 'sempre', 'agora', 'depois', 'hoje', 'como', 'onde',
      'coisa', 'ainda', 'então', 'mesmo', 'bastante', 'tipo',
    },
    wordSplitPattern: RegExp(r'[^a-záàâãéêíóôõúç0-9]+'),
    languageMarkers: const [
      ' o ', ' a ', ' que ', ' com ', ' não ', ' uma ', ' hoje ', ' de ',
      ' e ', ' eu ', ' me ', ' foi ',
    ],
    counterMarkers: _enMarkers,
    sentenceSplitPattern: RegExp(r'(?<=[.!?])\s+(?=[A-ZÁÀÂÃÉÊÍÓÔÕÚÇ0-9"«])'),
    meaningfulCharPattern: RegExp(r'[A-Za-zÁÀÂÃÉÊÍÓÔÕÚÇáàâãéêíóôõúç0-9]'),
    clauseSplitPattern: RegExp(r',\s+(?:e|mas|ou|depois|então)\s+'),
    runOnBoundaryPattern: RegExp(
      r'\s+(?:e|mas|ou|porque)\s+'
      r'(?=(?:eu|tu|ele|ela|nós|eles|elas|depois|então|agora|hoje|também|aí|por isso)\b)',
      caseSensitive: false,
    ),
    neutralExamples: 'Como vão as coisas contigo? Até agora estou razoavelmente bem. '
        'Não há muito mais a dizer sobre isso. Hoje foi um dia completamente normal. '
        'De um modo geral estava tudo normal. Sim, assim está bem. '
        'Hoje não aconteceu nada de especial. Tudo segue o seu curso habitual. '
        'Boa noite a todos. Estou simplesmente a falar livremente para o microfone. '
        'Anoto rapidamente como foi o meu dia. Vou começar mesmo do início. '
        'Como disse, vou simplesmente contar um pouco do meu dia. '
        'Isso posso dizer com certeza.',
    autoTasks: false,
  ),
};
