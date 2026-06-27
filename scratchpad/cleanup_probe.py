#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Ring-2-Prompt-Werkbank: Cleanup-Prompt lokal gegen Ollama-Qwen testen.

Warum: Die Qwen-Cleanup-Qualitaet hat keinen automatischen Test
(integration_test/pipeline_real_test.dart ist SKIP, weil flutter_gemma keinen
Platform-Channel im Test-Harness bekommt). Diese Werkbank ist der schnelle
PC-Loop, um Prompt-Aenderungen in Sekunden zu pruefen, BEVOR man aufs Geraet
deployt (Deploy-Loop = Minuten).

Caveat: Ollamas `qwen2.5:1.5b` ist NICHT byte-identisch zum On-Device-Modell
(flutter_gemma, .task ekv1280, MediaPipe). Mit greedy (temperature 0, top_k 1)
ist es ein guter Proxy fuer das PROMPT-Verhalten, aber die finale Wahrheit bleibt
das Geraet. Greedy, weil flutter_gemma on-device topK:1 nutzt -> Temperatur
wirkungslos, der Prompt ist der einzige Hebel.

Caveat 2 (gemessen 2026-07-06): Ollama ist trotz greedy NICHT lauf-stabil —
dieselbe Anfrage liefert je nach KV-Cache-Zustand (warm/frisch geladen)
verschiedene Ausgaben, darunter gute UND halluzinierte Trajektorien. seed=42
pinnt die Ausgabe innerhalb eines Zustands. Konsequenz: EIN Suite-Lauf beweist
keine Prompt-Regression; harte Fehler erst nach Wiederholung (frischer Load,
`ollama stop qwen2.5:1.5b`) bewerten.

# SYNC: kCleanupPromptTemplate muss mit
#   lib/data/cleanup/gemma_cleanup_service.dart (Konstante kCleanupPromptTemplate)
# synchron gehalten werden. Gewinner-Prompt von hier dorthin uebertragen.

Nutzung (Ollama laeuft, `ollama pull qwen2.5:1.5b`):
    python scratchpad/cleanup_probe.py "aehm also heute war voll der stress ..."
    python scratchpad/cleanup_probe.py --file transcript.txt
    echo "roher text" | python scratchpad/cleanup_probe.py
    python scratchpad/cleanup_probe.py --samples   # eingebaute Test-Szenarien
"""

import argparse
import json
import re
import sys
import urllib.error
import urllib.request

OLLAMA_URL = "http://localhost:11434/api/generate"
MODEL = "qwen2.5:1.5b"

# Muss zum Geraet passen: gemma_cleanup_service._chunkBySentences(text, 450).
CHUNK_MAX_CHARS = 450

# SYNC mit kCleanupPromptTemplate in gemma_cleanup_service.dart.
# Das Modell liefert NUR `cleaned` (deutscher Fliesstext). Die Summary baut die
# Pipeline extraktiv aus den eingeordneten Saetzen (nicht das LLM), Segmente per
# Satz-Split im Code.
CLEANUP_PROMPT_TEMPLATE = """\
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
"""

# SYNC mit kSummaryPromptTemplate in gemma_cleanup_service.dart. Verdichtet die
# (bereits eingeordneten) Kernaussagen 1:1 zu je einem knappen Stichpunkt.
SUMMARY_PROMPT_TEMPLATE = """\
Du fasst die Kernaussagen einer deutschen Tagebuch-Notiz zu Stichpunkten zusammen. Bringe JEDEN der folgenden {{N}} Sätze auf EINEN kurzen, prägnanten deutschen Stichpunkt — auf den Punkt, ohne Füllwörter, ohne Nebensatz-Ballast. Erfinde nichts, ergänze nichts, deute nichts. Antworte NUR mit einem JSON-Array aus GENAU {{N}} Strings, in gleicher Reihenfolge, auf Deutsch (niemals übersetzen).

Beispiel:
Sätze:
1. Heute hatte ich ziemlich Streit mit meiner Frau wegen dem Geld.
2. Danach bin ich noch eine Runde joggen gegangen.
Antwort: ["Streit mit Frau wegen Geld","Joggen gewesen"]

Sätze:
{{SAETZE}}

Antworte NUR mit dem JSON-Array.
"""


def looks_german(s: str) -> bool:
    """Spiegelt GemmaCleanupService.looksGerman (Dart) — grobe Deutsch-Heuristik
    gegen Qwens gelegentliches Uebersetzen."""
    t = f" {s.lower()} "
    en = [" the ", " and ", " is ", " was ", " to ", " of ", " with ",
          " today ", " feel ", " work ", " my ", " i "]
    de = [" und ", " ich ", " der ", " die ", " das ", " mit ", " war ",
          " heute ", " nicht ", " ein ", " mich ", " mir "]
    return sum(w in t for w in de) >= sum(w in t for w in en)


def parse_bullets(raw: str):
    """Spiegelt GemmaCleanupService.parseBullets — schneidet '[' … ']' und parst."""
    text = raw.strip()
    start = text.find("[")
    end = text.rfind("]")
    if start < 0 or end <= start:
        return None
    try:
        decoded = json.loads(text[start : end + 1])
    except json.JSONDecodeError:
        return None
    if not isinstance(decoded, list):
        return None
    return [str(e) for e in decoded]


def accept_summary(raw: str, expected_count: int):
    """Spiegelt GemmaCleanupService.acceptSummary — Guards: exakt N Bullets, keins
    leer, plausibel deutsch. None → Pipeline nimmt die woertlichen Saetze."""
    bullets = parse_bullets(raw)
    if (
        bullets is None
        or len(bullets) != expected_count
        or any(not b.strip() for b in bullets)
        or not looks_german(" ".join(bullets))
    ):
        return None
    return [b.strip() for b in bullets]


# Spiegelt GemmaCleanupService._stopWords / _contentWords / relateOrFallback (Dart).
_STOPWORDS = {
    "oder", "aber", "denn", "dann", "auch", "noch", "sehr", "mehr", "wegen",
    "etwas", "einfach", "schon", "ganz", "dass", "weil", "wenn", "hier", "nach",
    "über", "unter", "eine", "einen", "einem", "einer", "eines", "diese",
    "dieser", "dieses", "habe", "hatte", "wollte", "sein", "seine", "mein",
    "meine", "meiner", "meinem", "meinen", "mich", "mir", "dich", "dir", "sich",
    "wieder", "immer", "heute", "wurde", "worden", "gewesen", "richtig",
    "total", "echt", "voll", "halt", "also", "irgendwie",
}


def _content_words(s: str) -> set:
    return {w for w in re.split(r"[^a-zäöüß0-9]+", s.lower())
            if len(w) >= 4 and w not in _STOPWORDS}


def shares_content_word(a: str, b: str) -> bool:
    wb = _content_words(b)
    return any(w in wb for w in _content_words(a))


def relate_or_fallback(bullet: str, source: str) -> str:
    """Echo-Schutz: verwaister (abgeschriebener) Bullet → woertlicher Quellsatz."""
    return bullet if shares_content_word(bullet, source) else source


def is_over_condensed(original: str, cleaned: str) -> bool:
    """Spiegelt GemmaCleanupService.isOverCondensed — Fakt-Verlust-Verdacht, wenn
    ein substanzieller Chunk (>=10 Woerter) auf <55% schrumpft."""
    o = len(original.split())
    c = len(cleaned.split())
    return o >= 10 and c < o * 0.55


def accept_cleaned_chunk(raw: str, original_chunk: str) -> str:
    """Spiegelt GemmaCleanupService.acceptCleanedChunk — kaputt/leer/englisch/
    ueberkondensiert → woertlicher Rohchunk, sonst die bereinigte Ausgabe."""
    part = parse_cleaned(raw)
    if not part or not looks_german(part):
        return original_chunk
    if is_over_condensed(original_chunk, part):
        return original_chunk
    return part

# Kleine eingebaute Szenarien (gespiegelt aus test/support/test_data.dart), damit
# man ohne eigenes Sample sofort einen Regressions-Blick hat.
SAMPLES = [
    "Also ähm heute war im Büro echt voll der Stress, mein Chef hat mich "
    "irgendwie total angemacht wegen dem Projekt. Und ähm danach hab ich dann "
    "noch lange mit meiner Mutter telefoniert, das war schön.",
    "Ähm ich war heute beim Arzt wegen meinen Rückenschmerzen, halt nichts "
    "Schlimmes. Und ich muss noch unbedingt die Stromrechnung zahlen diese "
    "Woche, das hab ich voll vergessen.",
    "Ich fühl mich gerade so, ähm, seit Tagen irgendwie leer und total "
    "antriebslos, weiß auch nicht.",
]


def call_ollama(prompt: str) -> str:
    """Ruft Ollama greedy auf und gibt die rohe Modell-Antwort zurueck."""
    payload = {
        "model": MODEL,
        "prompt": prompt,
        "stream": False,
        # greedy = bildet on-device topK:1 nach; fester seed, weil Ollama sonst
        # trotz temperature 0 zwischen Laeufen variiert (GPU-Batching) und
        # A/B-Vergleiche von Prompt-Aenderungen sonst Rauschen messen
        "options": {"temperature": 0, "top_k": 1, "seed": 42},
    }
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        OLLAMA_URL, data=data, headers={"Content-Type": "application/json"}
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            body = json.loads(resp.read().decode("utf-8"))
    except urllib.error.URLError as e:
        sys.exit(
            f"Ollama nicht erreichbar ({OLLAMA_URL}): {e}\n"
            f"Laeuft der Ollama-Dienst? Ist '{MODEL}' gezogen "
            f"(ollama pull {MODEL})?"
        )
    return body.get("response", "")


def parse_cleaned(raw: str):
    """Entpackt {cleaned} defensiv wie der Dart-Code: vom ersten '{' bis zum
    letzten '}'. Gibt None bei kaputtem JSON zurueck."""
    text = raw.strip()
    start = text.find("{")
    end = text.rfind("}")
    if start < 0 or end <= start:
        return None
    try:
        decoded = json.loads(text[start : end + 1])
    except json.JSONDecodeError:
        return None
    if not isinstance(decoded, dict):
        return None
    return (decoded.get("cleaned") or "").strip()


def chunk_by_sentences(text: str, max_chars: int = CHUNK_MAX_CHARS) -> list:
    """Bildet gemma_cleanup_service._chunkBySentences nach: Text an Satzgrenzen in
    Stuecke bis ~max_chars. So durchlaeuft die Werkbank denselben Chunk-Pfad wie
    das Geraet — dort trat die Faktverzerrung auf, nicht bei Ein-Satz-Eingaben."""
    sentences = re.split(r"(?<=[.!?])\s+", text.strip())
    chunks, buf = [], ""
    for s in sentences:
        if buf and len(buf) + len(s) + 1 > max_chars:
            chunks.append(buf.strip())
            buf = ""
        buf = f"{buf} {s}".strip()
    if buf:
        chunks.append(buf.strip())
    return chunks or [text]


def probe(transcript: str) -> None:
    transcript = transcript.strip()
    if not transcript:
        return
    # Wie das Geraet: chunken, jedes Stueck einzeln bereinigen, dann zusammenfuegen.
    chunks = chunk_by_sentences(transcript)
    parts = []
    for chunk in chunks:
        prompt = CLEANUP_PROMPT_TEMPLATE.replace("{{TRANSKRIPT}}", chunk)
        # Wie das Geraet: Deutsch-Guard-Fallback auf den Rohchunk (accept_cleaned_chunk).
        parts.append(accept_cleaned_chunk(call_ollama(prompt), chunk))
    result = " ".join(parts).strip()
    print("-" * 72)
    print(f"ROH ({len(chunks)} Stueck):", transcript)
    print("BEREINIGT:", result)


def read_input(args) -> list:
    if args.samples:
        return SAMPLES
    if args.file:
        with open(args.file, encoding="utf-8") as f:
            return [f.read()]
    if args.text:
        return [args.text]
    if not sys.stdin.isatty():
        return [sys.stdin.read()]
    sys.exit(
        "Kein Eingabetext. Nutzung: cleanup_probe.py \"roher text\" | "
        "--file X.txt | --samples | (stdin)"
    )


def main() -> None:
    # Windows-Console ist oft cp1252 -> Umlaute/Sonderzeichen wuerden crashen.
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    p = argparse.ArgumentParser(description="Cleanup-Prompt gegen Ollama-Qwen (greedy).")
    p.add_argument("text", nargs="?", help="Roh-Transkript direkt als Argument")
    p.add_argument("--file", help="Roh-Transkript aus Datei lesen")
    p.add_argument("--samples", action="store_true",
                   help="eingebaute Test-Szenarien durchlaufen")
    args = p.parse_args()
    for t in read_input(args):
        probe(t)


if __name__ == "__main__":
    main()