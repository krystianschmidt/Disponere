#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Qualitaets-Suite: Cleanup + Zusammenfassung automatisiert gegen Ollama-Qwen
pruefen — MIT Zusicherungen, ohne Einsprechen.

Das ist die Antwort auf „ich will nicht 10 Notizen einsprechen, um am Ende doch
kaputte Zusammenfassungen zu sehen". Sie faehrt einen Korpus SIMULIERTER
Roh-Transkripte (mit Fuellwoertern, Versprechern, Platzhaltern, langen Run-ons)
durch die ECHTEN Prompts (kCleanupPromptTemplate / kSummaryPromptTemplate,
importiert aus cleanup_probe.py) und prueft automatisch:

  Cleanup:
    - bleibt Deutsch (looks_german), keine Mojibake-Reste
    - Kern-Fakten (must_keep) ueberleben woertlich
    - KEINE erfundene Kausal-Verknuepfung ("weil"/"deshalb"/… neu eingefuegt)
    - nicht leer
  Zusammenfassung:
    - der Guard akzeptiert sie (accept_summary): GENAU N Bullets, deutsch, keins leer
    - jeder Bullet ist kuerzer als sein Quellsatz (wirklich verdichtet)

CAVEAT (wie cleanup_probe.py): Ollama qwen2.5:1.5b ist NICHT byte-identisch zum
On-Device-Modell (flutter_gemma, .task ekv1280). Greedy (temp 0, top_k 1) ist ein
guter Proxy fuers PROMPT-Verhalten; die finale Wahrheit bleibt das Geraet. Aber
diese Suite faengt die Fehlerklassen, die man sonst nur am Geraet sieht.

Nutzung (Ollama laeuft, `ollama pull qwen2.5:1.5b`):
    python scratchpad/quality_suite.py            # ganzer Korpus
    python scratchpad/quality_suite.py --quick    # nur die ersten 3 Szenarien
    python scratchpad/quality_suite.py -v          # + bereinigten Text/Bullets zeigen

Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler (CI-tauglich).
"""

import argparse
import re
import sys

from cleanup_probe import (
    CLEANUP_PROMPT_TEMPLATE,
    SUMMARY_PROMPT_TEMPLATE,
    accept_cleaned_chunk,
    accept_summary,
    call_ollama,
    chunk_by_sentences,
    looks_german,
)

# ── Korpus ────────────────────────────────────────────────────────────────
# Realistische Roh-Transkripte (gespiegelt/erweitert aus test/support/test_data.dart).
# must_keep: Fakten, die den Cleanup UEBERLEBEN muessen (case-insensitiv, Teilstring).
# forbid_new: Woerter, die NICHT neu auftauchen duerfen, wenn sie nicht im Roh stehen
#             (faengt erfundene Kausalketten).
CAUSAL = ["weil", "deshalb", "sodass", "daher", "denn"]

SCENARIOS = [
    {
        "label": "Arbeit + Familie",
        "raw": (
            "Also ähm heute war im Büro echt voll der Stress, mein Chef hat mich "
            "irgendwie total angemacht wegen dem Projekt. Und ähm danach hab ich "
            "dann noch lange mit meiner Mutter telefoniert, das war schön."
        ),
        "must_keep": ["Büro", "Chef", "Projekt", "Mutter"],
    },
    {
        "label": "Gesundheit + Finanzen",
        "raw": (
            "Ähm ich war heute beim Arzt wegen meinen Rückenschmerzen, halt nichts "
            "Schlimmes. Und ich muss noch unbedingt die Stromrechnung zahlen diese "
            "Woche, das hab ich voll vergessen."
        ),
        "must_keep": ["Arzt", "Stromrechnung"],
        # „ich muss noch … zahlen" muss als Aufgabe erkennbar bleiben.
        "expect_tasks": ["Stromrechnung"],
    },
    {
        "label": "Gefühle (ein Thema)",
        "raw": (
            "Ich fühl mich gerade so, ähm, seit Tagen irgendwie leer und total "
            "antriebslos, weiß auch nicht."
        ),
        "must_keep": ["leer", "antriebslos"],
    },
    {
        "label": "Langer Run-on (mehrere Themen, ein Atemzug)",
        "raw": (
            "Also heute war echt viel los, ich hatte total Streit mit meiner Frau "
            "wegen dem Haushalt und dann bin ich noch joggen gegangen und abends "
            "musste ich unbedingt die Stromrechnung zahlen, das war halt ein voller "
            "Tag irgendwie."
        ),
        "must_keep": ["Streit", "Frau", "joggen", "Stromrechnung"],
    },
    {
        "label": "STT-Abbrueche/Platzhalter mitten drin",
        "raw": (
            "Ähm ich war heute äh beim Arzt, das war so halb, und dann äh ja. Auf "
            "der Arbeit war danach voll viel mit dem Projekt zu tun, weiß nicht."
        ),
        "must_keep": ["Arzt", "Projekt"],
    },
    {
        "label": "Fakt-Detail (Stau darf nicht verschwinden)",
        "raw": (
            "Also ich stand heute morgen ewig im Stau auf dem Weg zur Arbeit, das "
            "war echt nervig. Und im Büro hatten wir dann noch ein langes Meeting."
        ),
        "must_keep": ["Stau", "Meeting"],
    },
    {
        "label": "Beziehung + Gesundheit",
        "raw": (
            "Ähm ich hatte heute total Streit mit meiner Freundin, das war echt "
            "blöd. Und danach bin ich halt joggen gegangen, das hat gutgetan."
        ),
        "must_keep": ["Streit", "Freundin", "joggen"],
    },
    {
        "label": "Zahlen/Details (Betrag bleibt)",
        "raw": (
            "Ähm ich hab heute 50 Euro für die neue Hose ausgegeben, das war "
            "vielleicht zu viel. Und dann war ich noch kurz einkaufen."
        ),
        "must_keep": ["50 Euro", "Hose", "einkaufen"],
    },
    {
        # LANGER Eintrag > 450 Zeichen → der echte Cleanup zerlegt ihn in mehrere
        # Chunks. must_keep-Fakten liegen bewusst VERTEILT (Anfang/Mitte/Ende), um
        # zu pruefen, dass ueber Chunk-Grenzen nichts verloren geht (historisch die
        # Problemstelle bei langem Text).
        "label": "Langer Monolog (mehrere Chunks, Fakten verteilt)",
        "raw": (
            "Also, ich wollte heute einfach mal so ein bisschen erzählen wie mein "
            "Tag war, ähm, das war nämlich ganz schön viel los. Morgens bin ich total "
            "gestresst aufgewacht, weil ich echt schlecht geschlafen habe, und musste "
            "dann direkt ins Büro, wo mein Chef schon auf mich gewartet hat wegen "
            "diesem Projekt, das eigentlich letzte Woche fertig sein sollte. Ähm, das "
            "hat mich voll unter Druck gesetzt und ich hab mich irgendwie total "
            "überfordert gefühlt. In der Mittagspause hab ich dann kurz mit meiner "
            "Mutter telefoniert, die hat sich total gefreut, das war schön. Danach "
            "ging es weiter mit Meetings, und am Nachmittag ist mir auf dem Weg zum "
            "Termin noch der Reifen geplatzt, was für ein Tag. Abends war ich dann "
            "noch joggen um den Kopf frei zu bekommen, und ich muss unbedingt noch "
            "die Stromrechnung zahlen, die liegt schon seit Tagen hier rum. Ja, und "
            "dann bin ich einfach total müde ins Bett gefallen."
        ),
        "must_keep": ["Projekt", "Mutter", "Reifen", "joggen", "Stromrechnung"],
        # Die Aufgabe steckt hinten in einem Run-on („… und ich muss unbedingt
        # noch die Stromrechnung zahlen …") — muss Cleanup + Split überleben.
        "expect_tasks": ["Stromrechnung"],
    },
]


def run_cleanup(raw: str) -> str:
    """Wie das Geraet: chunken, jedes Stueck bereinigen (mit Deutsch-Fallback)."""
    parts = []
    for chunk in chunk_by_sentences(raw):
        prompt = CLEANUP_PROMPT_TEMPLATE.replace("{{TRANSKRIPT}}", chunk)
        parts.append(accept_cleaned_chunk(call_ollama(prompt), chunk))
    return " ".join(parts).strip()


def run_summary(sentences: list) -> tuple:
    """Ruft den Summary-Prompt und gibt (rohe Antwort, akzeptierte Bullets|None)."""
    numbered = "\n".join(f"{i+1}. {s}" for i, s in enumerate(sentences))
    prompt = SUMMARY_PROMPT_TEMPLATE.replace("{{N}}", str(len(sentences))).replace(
        "{{SAETZE}}", numbered
    )
    raw = call_ollama(prompt)
    return raw, accept_summary(raw, len(sentences))


def _split_clauses(sentence: str) -> list:
    """Spiegelt text_utils._splitClauses (Dart): unabhaengige Teilsaetze an starken
    Klausel-Grenzen (Komma + und/dann/…) trennen, aber nur wenn beide Teile >=4
    Woerter — so ergibt ein Satz mit zwei Themen zwei Segmente."""
    parts = [p.strip() for p in
             re.split(r",\s+(?:und|dann|aber|oder|sondern|denn)\s+", sentence)]
    if len(parts) < 2 or any(len(p.split()) < 4 for p in parts):
        return [sentence]
    return parts


# Spiegelt text_utils._splitRunOn (Dart): lange Run-ons (>= 100 Zeichen) an
# Konjunktion + Satzanfangs-Wort trennen — Geraete-Befund 2026-07-05.
K_RUNON_CHARS = 100
_RUNON_BOUNDARY = re.compile(
    r"\s+(?:und|aber|oder|denn)\s+"
    r"(?=(?:ich|du|er|sie|es|wir|ihr|man|dann|danach|deshalb|darum|jetzt|heute|außerdem|anschließend)\b)",
    re.IGNORECASE,
)


def _split_runon(part: str) -> list:
    if len(part) < K_RUNON_CHARS:
        return [part]
    out, start = [], 0
    for m in _RUNON_BOUNDARY.finditer(part):
        if m.start() <= start:
            continue
        left = part[start:m.start()].strip()
        right = part[m.end():].strip()
        if len(left.split()) >= 4 and len(right.split()) >= 4:
            out.append(left)
            start = m.end()
    if start == 0:
        return [part]
    out.append(part[start:].strip())
    return out


def split_sentences(text: str) -> list:
    out = []
    for s in re.split(r"(?<=[.!?])\s+", text.strip()):
        s = s.strip()
        if s:
            for c in _split_clauses(s):
                out.extend(_split_runon(c))
    return out


# ── Aufgaben-Erkennung ───────────────────────────────────────────────────────
# SYNC mit lib/core/text/task_extraction.dart — deterministische, konservative
# To-do-Erkennung. Läuft hier auf den ECHTEN Qwen-bereinigten Segmenten, um zu
# pruefen, dass die Marker das Cleanup ueberleben.
_TASK_EXCLUSIONS = [
    # "muss [Verstärker] sagen/zugeben/..." (bis 3 Verstärker, kein Inhaltswort)
    re.compile(r"\b(?:muss|müssen)\s+"
               r"(?:(?:ich|man|echt|mal|jetzt|wirklich|ganz|einfach|dazu|schon|wohl|leider|ja|halt)\s+){0,3}"
               r"(?:sagen|zugeben|gestehen|ehrlich)\b", re.I),
    re.compile(r"\b(?:muss|müssen|sollte)\b[^,.!?]*\b(?:nicht|nichts|kein\w*)\b", re.I),
    re.compile(r"\b(?:habe|hab|hatte|hatten|haben)\b[^,.!?]*\bnicht\s+vergessen\b", re.I),
    # "werde ... nicht vergessen" (auch invertiert "werde ich ... nicht vergessen")
    re.compile(r"\bwerde\b[^,.!?]*\bnicht\s+vergessen\b", re.I),
    # anaphorischer Füll-Reminder "Das darf ich nicht vergessen" (ohne Inhalt)
    re.compile(r"\b(?:das|dies|es|daran)\s+(?:darf|kann|will|muss|werde|möchte|sollte|soll)\s+ich\b[^,.!?]*\bnicht\s+vergessen\b", re.I),
    # ... derselbe Reminder in normaler Wortstellung: "Ich darf DAS nicht vergessen"
    re.compile(r"\bich\s+(?:darf|kann|will|möchte|muss|sollte|soll)\s+(?:das|es|dies|sowas|so\s+etwas)\b[^,.!?]*\bnicht\s+vergessen\b", re.I),
    # Lern-Vorsatz einer Faehigkeit: "... zu <tun> lernen" / "lernen, ... zu <tun>"
    # (Verhaltensvorsatz, keine Erledigung). "fuer die Pruefung lernen" bleibt Aufgabe.
    re.compile(r"\blernen\b[^.!?]*\bzu\s+\w+en\b", re.I),
    re.compile(r"\bzu\s+\w+en\b[^.!?]*\blernen\b", re.I),
    re.compile(r"\b(?:immer|ständig|dauernd|schon\s+wieder|jedes\s+mal|vielleicht|"
               r"was|wie|wann|wo|wieso|warum|weshalb)\s+(?:muss|müssen)\s+(?:ich|wir)\b", re.I),
    # Zukunfts-ZUSTAND / Floskel / Negation statt Handlung (siehe task_extraction.dart)
    re.compile(r"\bich\s+werde\b[^,.!?]*\b(?:sein|bleiben|werden|haben)\b", re.I),
    re.compile(r"\bich\s+werde\b[^,.!?]*\b(?:sehen|schauen|gucken)\b", re.I),
    re.compile(r"\bich\s+werde\b[^,.!?]*\b(?:nie|niemals|nicht|nichts|kein\w*)\b", re.I),
    # negierte Nebensatz-Verpflichtung "dass ich ... nicht ... muss"
    re.compile(r"\bdass\s+ich\b[^,.!?]*\b(?:nicht|nichts|kein\w*)\b[^,.!?]*\b(?:muss|müssen)\b", re.I),
]
_TASK_MARKERS = [
    re.compile(r"\b(?:ich|wir)\s+(?:muss|müssen)\b", re.I),
    # Nebensatz-Verpflichtung "..., dass ich ... muss" (muss am Satzende)
    re.compile(r"\bdass\s+ich\b[^,.!?]*\b(?:muss|müssen)\b", re.I),
    # Inversion: "Außerdem/Morgen muss ich ..." (Cleanup stellt legitim um)
    re.compile(r"\b(?:muss|müssen)\s+(?:ich|wir)\b", re.I),
    re.compile(r"\bnicht\s+vergessen\b", re.I),
    re.compile(r"\bich\s+sollte\b", re.I),
    re.compile(r"\bich\s+(?:will|möchte)\b[^,.!?]{0,40}\bnoch\b", re.I),
    # "ich werde ... <Termin/Entschlossenheit>" (Zukunfts-Absicht, gekoppelt)
    re.compile(r"\bich\s+werde\b[^,.!?]*\b(?:"
               r"auf\s+jeden\s+fall|unbedingt|definitiv|"
               r"morgen|übermorgen|nachher|später|heute\s+abend|"
               r"diese\s+woche|nächste\s+woche|am\s+wochenende|"
               r"am\s+(?:montag|dienstag|mittwoch|donnerstag|freitag|samstag|sonntag)"
               r")\b", re.I),
]


def extract_task_candidates(segments: list) -> list:
    out, seen = [], set()
    for raw in segments:
        s = raw.strip()
        if not s or len(s.split()) < 4:
            continue
        if any(e.search(s) for e in _TASK_EXCLUSIONS):
            continue
        if any(m.search(s) for m in _TASK_MARKERS) and s.lower() not in seen:
            seen.add(s.lower())
            out.append(s)
    return out


class Check:
    def __init__(self):
        self.failures = []
        self.warnings = []
        self.total = 0

    def ok(self, cond: bool, msg: str):
        """Harte Zusicherung — Verstoss = Fehler (Exit 1). Fuer Cleanup-Korrektheit."""
        self.total += 1
        mark = "  ok  " if cond else "FAIL  "
        print(f"    [{mark}] {msg}")
        if not cond:
            self.failures.append(msg)

    def warn(self, cond: bool, msg: str):
        """Weiche Zusicherung — Verstoss = Warnung (kein Exit 1). Fuer Dinge, die
        die App sicher auffaengt (z.B. Summary-Guard lehnt ab → woertlicher
        Fallback). Als Qualitaets-Kennzahl gemeldet, nicht als Datenfehler."""
        self.total += 1
        mark = "  ok  " if cond else "warn  "
        print(f"    [{mark}] {msg}")
        if not cond:
            self.warnings.append(msg)


def check_scenario(sc: dict, verbose: bool, chk: Check) -> None:
    print(f"\n── {sc['label']} ──")
    raw = sc["raw"]
    cleaned = run_cleanup(raw)
    if verbose:
        print(f"    ROH:       {raw}")
        print(f"    BEREINIGT: {cleaned}")

    # ── Cleanup-Checks ──
    chk.ok(bool(cleaned), "bereinigter Text nicht leer")
    chk.ok(looks_german(cleaned), "bereinigt bleibt Deutsch")
    chk.ok("Ã" not in cleaned and "â" not in cleaned, "keine Mojibake-Reste")
    # Erfindungs-Guard: Cleanup entfernt nur Fuellwoerter/Grammatik → der Text darf
    # NICHT deutlich laenger werden. Grosse Expansion = erfundener Inhalt (z.B. Qwen
    # dichtet einen Satz dazu). Faengt Halluzination, die must_keep nicht sieht.
    raw_words = len(re.findall(r"\w+", raw))
    clean_words = len(re.findall(r"\w+", cleaned))
    chk.ok(
        clean_words <= raw_words * 1.3,
        f"kein erfundener Inhalt (Wörter {clean_words} ≤ {raw_words}×1.3={int(raw_words*1.3)})",
    )
    for fact in sc.get("must_keep", []):
        chk.ok(fact.lower() in cleaned.lower(), f'Fakt erhalten: "{fact}"')
    for w in CAUSAL:
        introduced = (
            re.search(rf"\b{w}\b", cleaned, re.I)
            and not re.search(rf"\b{w}\b", raw, re.I)
        )
        chk.ok(not introduced, f'keine erfundene Kausal-Verknuepfung ("{w}")')

    # ── Aufgaben-Erkennung (auf den ECHTEN bereinigten Segmenten) ──
    all_segments = split_sentences(cleaned)
    tasks = extract_task_candidates(all_segments)
    expect_tasks = sc.get("expect_tasks", [])
    if verbose and tasks:
        print(f"    AUFGABEN:  {tasks}")
    if expect_tasks:
        for kw in expect_tasks:
            chk.ok(any(kw.lower() in t.lower() for t in tasks),
                   f'Aufgabe erkannt (enthaelt "{kw}")')
    else:
        chk.ok(not tasks,
               f"keine falschen Aufgaben{'' if not tasks else ': ' + str(tasks)}")

    # ── Summary-Checks ──
    sentences = all_segments[:5]
    if not sentences:
        chk.ok(False, "Summary: es gab Saetze zum Verdichten")
        return
    raw_sum, bullets = run_summary(sentences)
    if verbose:
        print(f"    BULLETS:   {bullets if bullets else '(vom Guard abgelehnt) ' + raw_sum!r}")
    # WEICH: Ablehnung ist kein Datenfehler — die Pipeline nimmt dann die
    # woertlichen Saetze (faithful). Die Akzeptanzrate ist eine Qualitaets-
    # Kennzahl (wie oft „auf den Punkt" gelingt), kein harter Gate.
    chk.warn(bullets is not None, f"Zusammenfassung verdichtet ({len(sentences)} Bullets) — sonst woertlicher Fallback")
    if bullets is not None:
        # Wenn akzeptiert, MUSS sie sauber sein (das sind harte Guards, die auch
        # die App durchlaufen: keine leeren Bullets, deutsch).
        chk.ok(all(b.strip() for b in bullets), "kein leerer Bullet")
        chk.ok(looks_german(" ".join(bullets)), "Bullets sind Deutsch")
        shorter = sum(len(b) <= len(s) for b, s in zip(bullets, sentences))
        chk.warn(
            shorter >= max(1, len(sentences) - 1),
            f"Bullets verdichten (kuerzer als Quelle): {shorter}/{len(sentences)}",
        )
        # Echo-Schutz: jeder Bullet muss ein Inhaltswort mit seinem Quellsatz teilen.
        # Bei inhaltsarmen/Meta-Saetzen schreibt qwen2.5:1.5b sonst das Prompt-BEISPIEL
        # ab ("Streit mit Frau wegen Geld"). In der App filtert e5 solche Saetze vorher
        # (nur eingeordnete Saetze werden verdichtet — s. real_suite.py) → dort kein Echo.
        cw = lambda s: {w for w in re.findall(r"\w+", s.lower()) if len(w) > 3}
        related = sum(1 for b, s in zip(bullets, sentences) if cw(b) & cw(s))
        chk.warn(related == len(bullets),
                 f"Bullets beziehen sich auf ihren Satz (kein Prompt-Echo): {related}/{len(bullets)}")


def main() -> None:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    p = argparse.ArgumentParser(description="Cleanup+Summary-Qualitaet gegen Ollama-Qwen.")
    p.add_argument("--quick", action="store_true", help="nur die ersten 3 Szenarien")
    p.add_argument("-v", "--verbose", action="store_true", help="Text/Bullets mitzeigen")
    args = p.parse_args()

    scenarios = SCENARIOS[:3] if args.quick else SCENARIOS
    print(f"Qualitaets-Suite: {len(scenarios)} Szenarien gegen Ollama qwen2.5:1.5b (greedy)")
    chk = Check()
    for sc in scenarios:
        check_scenario(sc, args.verbose, chk)

    passed = chk.total - len(chk.failures) - len(chk.warnings)
    print(f"\n{'='*60}\nErgebnis: {passed}/{chk.total} Checks ok, "
          f"{len(chk.warnings)} Warnung(en), {len(chk.failures)} Fehler")
    if chk.warnings:
        print("Warnungen (von der App sicher aufgefangen, aber Qualitaets-Signal):")
        for w in chk.warnings:
            print(f"  ~ {w}")
    if chk.failures:
        print(f"{len(chk.failures)} FEHLER (harte Korrektheits-Verstoesse):")
        for f in chk.failures:
            print(f"  - {f}")
        sys.exit(1)
    print("Keine harten Fehler — Cleanup-Korrektheit bestanden.")


if __name__ == "__main__":
    main()
