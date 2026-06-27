#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
REAL-Modell-Suite: die ganze Kette mit den ECHTEN Modellen auf dem PC.

  Teil A — e5 Gold-Set (schnell, nur e5): misst mit dem ECHTEN e5-Modell, ob die
    Klassifikations-Konfiguration (Prototypen/Neutral/Marge) stimmt — Trefferquote
    + Neutral-Ablehnung ueber dieselben Beispielsaetze wie die Dart-Tests.
  Teil B — volle Kette (langsam, Ollama+e5): pro Szenario
    ROH → BEREINIGT (Qwen/Ollama) → KATEGORIE pro Satz (echtes e5) → BULLETS (Qwen)
    — genau der Fluss der App, mit den echten Modellen, mit Zusicherungen.

So sieht man VOR dem Geraet, ob Bereinigung, Einordnung und Zusammenfassung
zusammen ein gutes Ergebnis liefern.

Caveat: Qwen laeuft via Ollama (qwen2.5:1.5b, greedy) statt flutter_gemma; e5 ist
DASSELBE ONNX-Modell wie am Geraet. Guter PC-Proxy, finale Wahrheit bleibt Geraet.

# GOLD/GOLD_NEUTRAL sind der AUTORITATIVE Real-Modell-Eval (65 + 29 Fälle, inkl.
#   schwerer Alltagsformulierungen). test/support/test_data.dart hält eine kleinere,
#   keyword-freundliche Teilmenge für den Host-Fake-Test — hier NICHT spiegeln,
#   sondern gezielt erweitern. Die Kategorie-Config liegt in e5_classifier.py
#   (SYNC mit category.dart / embedding_classifier.dart).

Nutzung (Ollama laeuft, Modelle werden beim 1. Lauf geladen):
    python scratchpad/real_suite.py            # A + B
    python scratchpad/real_suite.py --gold     # nur Teil A (schnell, kein Ollama)
    python scratchpad/real_suite.py --chain    # nur Teil B
    python scratchpad/real_suite.py --quick     # Teil B auf 3 Kern-Szenarien
    python scratchpad/real_suite.py -v          # bereinigten Text/Bullets zeigen
"""

import argparse
import sys

from e5_classifier import E5Classifier
from cleanup_probe import looks_german, relate_or_fallback
from quality_suite import run_cleanup, run_summary, split_sentences

# ── Teil A: Gold-Set — 8 Sätze pro Kategorie, bewusst inkl. SCHWERER, lockerer
#    Alltagsformulierungen (nicht nur Signalwort-Sätze). Der ehrliche Messpunkt. ──
GOLD = [
    # Gefühle
    ("Ich fühle mich seit Tagen oft leer und antriebslos.", "Gefühle"),
    ("Mir geht es gerade emotional nicht so gut.", "Gefühle"),
    ("Heute fühle ich mich sehr schlecht.", "Gefühle"),
    ("Ich bin total überfordert und weiß gerade nicht weiter.", "Gefühle"),
    ("Innerlich bin ich ziemlich unruhig und angespannt.", "Gefühle"),
    ("Ich bin heute richtig niedergeschlagen und traurig.", "Gefühle"),
    ("Die ganze Situation macht mir psychisch echt zu schaffen.", "Gefühle"),
    ("Irgendwie bin ich seit Wochen einfach nur erschöpft und down.", "Gefühle"),
    # Arbeit
    ("Heute war im Büro richtig viel Stress, mein Chef hat mich angemacht.", "Arbeit"),
    ("Ich musste länger arbeiten, weil das Projekt nicht rechtzeitig fertig war.", "Arbeit"),
    ("Ich habe heute im Homeoffice an der Präsentation gearbeitet.", "Arbeit"),
    ("Wir hatten ein langes Meeting mit dem ganzen Team.", "Arbeit"),
    ("Mein Kollege und ich haben die Deadline gerade so geschafft.", "Arbeit"),
    ("Im Job ist gerade wahnsinnig viel zu tun.", "Arbeit"),
    ("Ich musste heute schon wieder Überstunden machen.", "Arbeit"),
    ("Der Chef hat mir noch ein neues Projekt aufgedrückt.", "Arbeit"),
    # Familie
    ("Ich habe lange mit meiner Mutter telefoniert.", "Familie"),
    ("Wir haben als Familie zusammen zu Abend gegessen.", "Familie"),
    ("Ich habe heute meine Eltern besucht.", "Familie"),
    ("Meine Schwester kommt am Wochenende vorbei.", "Familie"),
    ("Ich habe den ganzen Nachmittag mit meinen Kindern gespielt.", "Familie"),
    ("Mein Bruder hat mir bei etwas geholfen.", "Familie"),
    ("Wir hatten ein schönes Familientreffen mit Oma und Opa.", "Familie"),
    ("Meine Tochter hat heute in der Schule etwas Tolles erlebt.", "Familie"),
    # Beziehungen
    ("Ich hatte Streit mit meiner Frau wegen dem Haushalt.", "Beziehungen"),
    ("Ich habe mich mit einem guten Freund getroffen.", "Beziehungen"),
    ("Ich habe mich mit meiner Freundin gestritten.", "Beziehungen"),
    ("Mein Partner und ich hatten ein langes Gespräch.", "Beziehungen"),
    ("Ich war mit meinen Freunden noch was trinken.", "Beziehungen"),
    ("Wir haben uns nach dem Streit wieder versöhnt.", "Beziehungen"),
    ("Ich hatte heute ein richtig schönes Date.", "Beziehungen"),
    ("Mit meinem besten Kumpel habe ich mich mal wieder gemeldet.", "Beziehungen"),
    # Gesundheit
    ("Ich war beim Arzt wegen meiner Rückenschmerzen.", "Gesundheit"),
    ("Joggen heute früh war richtig gut.", "Gesundheit"),
    ("Abends war ich noch kurz im Fitnessstudio.", "Gesundheit"),
    ("Ich hatte starke Kopfschmerzen und habe eine Tablette genommen.", "Gesundheit"),
    ("Ich habe letzte Nacht kaum geschlafen und bin total müde.", "Gesundheit"),
    ("Ich versuche gerade, mich gesünder zu ernähren.", "Gesundheit"),
    ("Nach dem Sport fühle ich mich körperlich richtig fit.", "Gesundheit"),
    ("Meine Erkältung wird langsam wieder besser.", "Gesundheit"),
    # Finanzen (inkl. schwerer „Geld ausgeben/zahlen"-Fälle)
    ("Ich muss diese Woche noch die Stromrechnung zahlen.", "Finanzen"),
    ("Ich will mein Netflix-Abo kündigen, das ich nicht mehr nutze.", "Finanzen"),
    ("Ich habe heute 50 Euro für eine neue Hose ausgegeben.", "Finanzen"),
    ("Abends musste ich noch schnell die Miete überweisen.", "Finanzen"),
    ("Mein Konto ist diesen Monat ziemlich leer.", "Finanzen"),
    ("Ich versuche gerade, jeden Monat etwas Geld zu sparen.", "Finanzen"),
    ("Die Rechnung vom Handwerker war ganz schön teuer.", "Finanzen"),
    ("Heute kam endlich mein Gehalt auf dem Konto an.", "Finanzen"),
    # Aus den ECHTEN Geräte-Aufnahmen (2026-07-05) — Formulierungen, an denen
    # der Classifier real scheiterte. Regressions-Anker.
    ("Heute habe ich relativ gut geschlafen.", "Gesundheit"),
    ("Ich bin gestern ganz früh ins Bett gegangen.", "Gesundheit"),
    ("Mir ist eine richtig gute Geschäftsidee eingefallen.", "Arbeit"),
    ("Ich überlege, mich damit selbstständig zu machen.", "Arbeit"),
    # Geräte-Aufnahmen 2026-07-07: Arbeits-AUFGABEN landeten am Gerät auf Finanzen/
    # Alltag (aufgaben-förmig, hauchdünne Margen). Prototyp-Arbeit um Aufgaben-Sätze
    # ergänzt → Marge verbreitert. Regressions-Anker.
    ("Ich muss morgen unbedingt noch die Präsentation fertig machen.", "Arbeit"),
    ("Danach bin ich ins Büro gegangen.", "Arbeit"),
    ("Ich muss heute Abend noch die Steuerunterlagen sortieren.", "Finanzen"),
    # 2026-07-08: aufgaben-förmige Finanz-Sätze dürfen NICHT auf Arbeit rutschen
    # (Grund, den Arbeit-Prototyp nicht mit „Ich muss noch … machen" zu füttern).
    ("Für morgen muss ich noch eine Überweisung tätigen.", "Finanzen"),
    ("Ich muss diese Woche noch eine Rechnung überweisen.", "Finanzen"),
    # Alltag
    ("Ich habe eingekauft und die Wohnung geputzt.", "Alltag"),
    ("Auf dem Weg zur Arbeit ist mir der Reifen geplatzt.", "Alltag"),
    ("Mein Auto musste heute in die Werkstatt.", "Alltag"),
    ("Ich habe den ganzen Haushalt gemacht.", "Alltag"),
    ("Ich hatte noch einen Termin auf dem Amt.", "Alltag"),
    ("Ich musste noch ein paar Besorgungen erledigen.", "Alltag"),
    ("Die Waschmaschine ist heute kaputtgegangen.", "Alltag"),
    ("Ich habe endlich mal wieder richtig aufgeräumt.", "Alltag"),
]

GOLD_NEUTRAL = [
    "Hallo, wie geht es dir?",
    "Mir geht es so weit ganz gut.",
    "Ja, das war es dann auch schon.",
    "Gut.",
    "Alles in Ordnung.",
    "Das ist nur ein kurzer Test.",
    "Ab hier beginnt der neuste Test.",
    "Ja, genau, so weit so gut.",
    "Ich hatte einen ganz normalen Tag.",
    "Wir verstehen uns gut.",
    "Ich hatte einen guten Start in den Tag.",
    "Einen wunderschönen guten Abend.",
    "Ich nehme jetzt hier nach Lust und Laune die Memo auf, um einfach festzuhalten, wie ich mich gerade fühle.",
    "Auf jeden Fall dachte ich, ich würde ein bisschen von meinem Tag erzählen.",
    "Ich beginne mal bei dem Teil, an dem ich aufgestanden bin.",
    "Ja, kann ich schon sagen.",
    "Ich bin gespannt, was der Tag heute so bringt.",
    "Mal schauen, wie es weitergeht.",
    "Ich weiß noch nicht so richtig, was ich sagen soll.",
    "So, jetzt sitze ich hier und rede einfach mal drauflos.",
    "Was soll ich sagen, es war halt so ein Tag.",
    "Ich probiere das hier gerade einfach mal aus.",
    "Puh, wo fange ich am besten an.",
    "Das muss ich mir nachher nochmal in Ruhe überlegen.",
    "Vielleicht erzähle ich später noch ein bisschen mehr.",
    # Geräte-Fehltreffer 2026-07-08: diese abstrakt-reflektierenden Sätze kippte
    # das Gerät (int8-ONNX-Drift) auf FINANZEN, obwohl kein Geld-Bezug da ist. Am
    # PC-Referenzmodell sind sie korrekt neutral → als Anker fixiert, damit ein
    # späterer Prototyp-/Marge-Eingriff sie nicht heimlich in eine Kategorie zieht.
    "Diese Konzentration auf eine kreative Sache, das hat den Kopf total freigemacht.",
    "Ich vergesse das irgendwie voll oft, wie viel Energie mir das eigentlich gibt.",
    "Da sieht man mal wieder, dass sich Dranbleiben einfach auszahlt.",
    "Die Details passen, das Ganze nimmt Form an.",
]

# ── Teil B: Szenarien fuer die volle Kette (expect = die SEMANTISCH richtige
#    Zuordnung als Ground Truth; Abweichungen = Qualitaets-Signal, kein Hard-Fail).
#    --quick nimmt die ersten 3. ──────────────────────────────────────────────
CHAIN = [
    # Ein-Thema-Faelle: jede Kategorie einmal klar.
    {"label": "Arbeit (ein Thema)",
     "raw": "Also im Büro war heute mega viel los, wir hatten ein langes Meeting wegen dem neuen Projekt und der Chef hat Druck gemacht.",
     "expect": {"Arbeit"}},
    {"label": "Familie (ein Thema)",
     "raw": "Ich hab heute ganz lange mit meiner Mutter telefoniert und danach noch meine Schwester besucht, das war echt schön.",
     "expect": {"Familie"}},
    {"label": "Beziehungen (ein Thema)",
     "raw": "Ähm ich hab mich heute mit meinem besten Freund getroffen, wir waren zusammen was trinken und haben lange geredet.",
     "expect": {"Beziehungen"}},
    {"label": "Gesundheit (ein Thema)",
     "raw": "Ich war heute joggen und danach noch beim Arzt, mein Rücken macht mir echt Sorgen.",
     "expect": {"Gesundheit"}},
    {"label": "Finanzen (ein Thema)",
     "raw": "Ich muss echt anfangen mehr zu sparen, die Miete ist total teuer geworden und mein Konto ist gerade ziemlich leer.",
     "expect": {"Finanzen"}},
    {"label": "Alltag (ein Thema)",
     "raw": "Ich hab heute die ganze Wohnung geputzt und war noch schnell im Supermarkt einkaufen.",
     "expect": {"Alltag"}},
    {"label": "Gefühle (ein Thema)",
     "raw": "Ich fühl mich gerade so, ähm, seit Tagen irgendwie leer und total antriebslos, weiß auch nicht.",
     "expect": {"Gefühle"}},
    # Mehr-Themen-Faelle.
    {"label": "Arbeit + Familie",
     "raw": ("Also ähm heute war im Büro echt voll der Stress, mein Chef hat mich "
             "irgendwie total angemacht wegen dem Projekt. Und ähm danach hab ich "
             "dann noch lange mit meiner Mutter telefoniert, das war schön."),
     "expect": {"Arbeit", "Familie"}},
    {"label": "Gesundheit + Finanzen",
     "raw": ("Ähm ich war heute beim Arzt wegen meinen Rückenschmerzen, halt nichts "
             "Schlimmes. Und ich muss noch unbedingt die Stromrechnung zahlen diese "
             "Woche, das hab ich voll vergessen."),
     "expect": {"Gesundheit", "Finanzen"}},
    {"label": "Gefühle + Arbeit",
     "raw": "Ich bin gerade echt überfordert und total gestresst wegen der Arbeit, der Chef macht so viel Druck und ich weiß nicht wie ich das schaffen soll.",
     "expect": {"Gefühle", "Arbeit"}},
    {"label": "Drei Themen (Beziehung/Gesundheit/Finanzen)",
     "raw": ("Ich hatte total Streit mit meiner Frau wegen dem Haushalt. Danach bin "
             "ich noch joggen gegangen. Abends musste ich unbedingt die Stromrechnung "
             "zahlen."),
     "expect": {"Beziehungen", "Gesundheit", "Finanzen"}},
    # Fakt-Treue: Detail (Stau) bzw. Betrag darf nicht verschwinden.
    {"label": "Fakt-Detail (Stau) + Arbeit",
     "raw": "Ich stand heute morgen ewig im Stau auf dem Weg zur Arbeit, das war echt nervig, und im Büro hatten wir dann noch ein langes Meeting.",
     "expect": {"Alltag", "Arbeit"}},
    {"label": "Betrag/Alltag + Finanzen",
     "raw": "Ähm ich hab heute 50 Euro für eine neue Hose ausgegeben, das war vielleicht zu viel, und danach war ich noch kurz einkaufen.",
     "expect": {"Finanzen", "Alltag"}},
    # LANGER Eintrag (> 450 Zeichen) → echter Cleanup-Chunk-Pfad. So sehen reale
    # Aufnahmen aus. expect = die semantischen Kern-Themen (Abweichungen sind ein
    # Signal, kein Hard-Fail); der per-Satz-Ausdruck ist die eigentliche Diagnose.
    {"label": "Langer Monolog (mehrere Chunks, viele Themen)",
     "raw": ("Also, ich wollte heute einfach mal so ein bisschen erzählen wie mein "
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
             "dann bin ich einfach total müde ins Bett gefallen."),
     # Ground Truth inkl. Alltag (geplatzter Reifen) — 6 echte Themen im Monolog.
     "expect": {"Gefühle", "Arbeit", "Familie", "Gesundheit", "Finanzen", "Alltag"}},
    # ═══ ECHTE Geräte-Transkripte (Whisper small, Galaxy Fold, 2026-07-05) ═══
    # Wörtlich aus logcat — die drei Aufnahmen, an denen die Pipeline real
    # scheiterte (keine/falsche Kategorie, Summary nur Fallback). Ab jetzt der
    # Realitäts-Anker der Suite: bestehen diese, spiegelt der PC das Handy.
    {"label": "GERÄT 1: Test-Ansage (nichts einordnen)",
     "raw": "Dies ist ein kurzer Test, ob er ein erster Versuch wie es funktioniert.",
     "expect": set()},
    {"label": "GERÄT 2: Schlaf + Arbeit (Run-on ohne Komma)",
     "raw": ("Heute habe ich relativ gut geschlafen. Ich bin auch früh ins Bett "
             "gegangen und deshalb denke ich, dass ich einen guten Tag habe und "
             "kann mich so besser auf die Arbeit vorbereiten."),
     "expect": {"Gesundheit", "Arbeit"}},
    {"label": "GERÄT 3: Geschäftsidee (langer Ein-Aussage-Satz)",
     "raw": ("Mir ist eine richtig gute Geschäftsidee eingefallen. Da soll es um "
             "einen HomeLab Service gehen, bei dem ich Privatpersonen zeigen kann, "
             "welche Möglichkeiten sie haben, um sich Ihr eigenes HomeLab "
             "aufzubauen, gerade in Bezug auf Datenschutz und Eigenständigkeit, "
             "um auch Abofallen zu entfliehen."),
     "expect": {"Arbeit"}},
    # Negativ-Kontrollen: nichts einordnen.
    {"label": "Nur Floskeln (nichts einordnen)",
     "raw": ("Hallo, das ist nur ein kurzer Test. Mehr gibt es dazu eigentlich nicht "
             "zu sagen. Ja, das war es dann auch schon."),
     "expect": set()},
    {"label": "Tagebuch-Rahmung (nichts einordnen)",
     "raw": "Einen wunderschönen guten Abend. Ich nehme jetzt einfach mal auf, um festzuhalten, wie mein Tag so war. Ich fange mal vorne an.",
     "expect": set()},
]


def part_a_gold(clf) -> bool:
    print("\n" + "=" * 64 + "\nTeil A — e5 Gold-Set (echtes Modell)\n" + "=" * 64)
    hits, wrong = 0, []
    for text, exp in GOLD:
        r = clf.classify(text)
        pred = r["category"] if r["assign"] else "—"
        hit = r["assign"] and pred == exp
        hits += hit
        if not hit:
            wrong.append(f'{"NICHT-EING." if not r["assign"] else "FALSCH"} → {pred} '
                         f'[soll {exp}] margin={r["margin"]:+.4f} :: "{text}"')
    rejected, false_pos = 0, []
    for text in GOLD_NEUTRAL:
        r = clf.classify(text)
        if not r["assign"]:
            rejected += 1
        else:
            false_pos.append(f'{r["category"]} margin={r["margin"]:+.4f} :: "{text}"')

    acc = hits / len(GOLD)
    rej = rejected / len(GOLD_NEUTRAL)
    print(f"Treffer:          {hits}/{len(GOLD)}  ({acc*100:.1f} %)")
    print(f"Neutral abgelehnt: {rejected}/{len(GOLD_NEUTRAL)}  ({rej*100:.1f} %)")
    if wrong:
        print("Fehlklassifikationen:")
        for w in wrong:
            print("  - " + w)
    if false_pos:
        print("Faelschlich eingeordnete Neutralsaetze:")
        for f in false_pos:
            print("  - " + f)
    # Zielwerte wie im Abnahme-Plan: Treffer >= 0.85, Neutral-Ablehnung 100 %.
    ok = acc >= 0.85 and rej >= 1.0
    print(f"\n→ Gold-Gate: {'BESTANDEN' if ok else 'NICHT bestanden'} "
          f"(Ziel: Treffer ≥85 %, Neutral 100 %)")
    return ok


def part_b_chain(clf, scenarios, verbose) -> int:
    print("\n" + "=" * 64 + "\nTeil B — volle Kette (Cleanup → e5 → Summary)\n" + "=" * 64)
    fails = 0
    for sc in scenarios:
        print(f"\n── {sc['label']} ──")
        cleaned = run_cleanup(sc["raw"])
        if verbose:
            print(f"    ROH:       {sc['raw']}")
        print(f"    BEREINIGT: {cleaned}")

        segments = split_sentences(cleaned)
        got, key_sentences = set(), []
        for seg in segments:
            r = clf.classify(seg)
            if r["assign"]:
                got.add(r["category"])
                key_sentences.append(seg)
                print(f"      [{r['category']:12s}] margin={r['margin']:+.4f}  {seg}")
            else:
                print(f"      [—  neutral ] margin={r['margin']:+.4f}  {seg}")

        # Zusammenfassung (Kontrakt Stufe 4, spiegelt pipeline.dart): verdichtet
        # den BEREINIGTEN Text — eingeordnete Saetze bevorzugt, nicht eingeordnete
        # fuellen auf. IMMER eine Verdichtung, auch wenn nichts eingeordnet wurde.
        # Echo-Schutz pro Bullet (relate_or_fallback), genau wie summarize().
        meaty = [i for i, s in enumerate(segments) if len(s.split()) >= 3] \
            or list(range(len(segments)))
        chosen = [i for i in meaty if segments[i] in key_sentences][:5]
        for i in meaty:
            if len(chosen) >= 5:
                break
            if i not in chosen:
                chosen.append(i)
        chosen.sort()
        src = [segments[i] for i in chosen]
        if src:
            _, bullets = run_summary(src)
            if bullets is not None:
                bullets = [relate_or_fallback(b, src[i]) for i, b in enumerate(bullets)]
            shown = bullets if bullets else "(Guard abgelehnt → woertlicher Fallback)"
            print(f"    BULLETS:   {shown}")
            if bullets is not None and not looks_german(" ".join(bullets)):
                print("    [FAIL] Bullets nicht Deutsch"); fails += 1

        # Zuordnungs-Check
        if got == sc["expect"]:
            print(f"    ✓ Kategorien wie erwartet: {sorted(got) or '—'}")
        else:
            missing = sc["expect"] - got
            extra = got - sc["expect"]
            print(f"    ✗ erwartet {sorted(sc['expect']) or '—'}, bekommen {sorted(got) or '—'}"
                  + (f" | fehlt {sorted(missing)}" if missing else "")
                  + (f" | zuviel {sorted(extra)}" if extra else ""))
            fails += 1
    return fails


def main() -> None:
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    p = argparse.ArgumentParser(description="Reale Kette (e5 + Ollama-Qwen) auf dem PC.")
    p.add_argument("--gold", action="store_true", help="nur Teil A (e5 Gold-Set)")
    p.add_argument("--chain", action="store_true", help="nur Teil B (volle Kette)")
    p.add_argument("--quick", action="store_true", help="Teil B nur 3 Kern-Szenarien")
    p.add_argument("--only", help="Teil B nur Szenarien, deren Label den Text enthält")
    p.add_argument("-v", "--verbose", action="store_true")
    args = p.parse_args()

    print("Lade echtes e5-Modell …", file=sys.stderr)
    clf = E5Classifier()

    run_a = not args.chain
    run_b = not args.gold
    gold_ok, chain_fails = True, 0
    if run_a:
        gold_ok = part_a_gold(clf)
    if run_b:
        scenarios = CHAIN[:3] if args.quick else CHAIN
        if args.only:
            scenarios = [s for s in scenarios if args.only.lower() in s["label"].lower()]
        chain_fails = part_b_chain(clf, scenarios, args.verbose)

    print("\n" + "=" * 64)
    print(f"Gold-Gate: {'ok' if gold_ok else 'FEHLER'} | "
          f"Kette: {'ok' if chain_fails == 0 else str(chain_fails) + ' Abweichung(en)'}")
    # Harter Exit nur am objektiven Gold-Gate; die Ketten-Abweichungen sind ein
    # Qualitaets-Signal (Cleanup/Reihenfolge koennen Segmentierung beeinflussen).
    sys.exit(0 if gold_ok else 1)


if __name__ == "__main__":
    main()
