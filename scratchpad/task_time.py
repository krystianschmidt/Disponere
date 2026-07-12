#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Misst die Latenz: 1 Listen-Call (aktuell) vs. N Per-Satz-Calls (binär) auf
Ollama qwen2.5:1.5b. Zusätzlich: Per-Satz NUR auf Kandidaten (Keyword-Vorfilter)."""
import sys, io, json, urllib.request, time, re
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")

SENTS = [
    "Heute war ein ruhiger Tag.",
    "Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.",
    "Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.",
    "Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.",
    "Am Wochenende sollte ich mich noch mit einem Freund treffen und die Urlaubsplanung weiter angehen.",
    "11. Juli 2026.",
    "Heute war es sonnig.",
    "Ich habe gut geschlafen.",
]
# Kandidaten-Vorfilter: nur Sätze mit einem Absichts-Marker an den LLM.
CAND = re.compile(r'\b(muss|müssen|will|willst|möchte|sollte|soll|plane|vorhabe|vor|nicht vergessen)\b', re.I)


def ask(prompt):
    body = json.dumps({"model": "qwen2.5:1.5b", "prompt": prompt, "stream": False,
                       "options": {"temperature": 0, "seed": 42}}).encode()
    req = urllib.request.Request("http://localhost:11434/api/generate", data=body,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["response"].strip()


def bp(s):
    return ('Ist der Satz eine konkrete, noch offene Aufgabe? Vergangenes/Redewendung = nein. '
            f'Antworte NUR "ja" oder "nein".\nSatz: "{s}"')


numbered = "\n".join(f"{i+1}. {s}" for i, s in enumerate(SENTS))
listprompt = ('Gib als JSON-Array die Nummern der Sätze zurück, die eine konkrete offene Aufgabe sind.\n'
              f'{numbered}\nNUR das JSON-Array.')

# Warmup (Modell laden)
ask("hi")

t = time.time()
_ = ask(listprompt)
t_list = time.time() - t
print(f"LISTEN-Call (1x, {len(SENTS)} Sätze):        {t_list:5.2f} s")

t = time.time()
for s in SENTS:
    ask(bp(s))
t_all = time.time() - t
print(f"PER-SATZ (alle {len(SENTS)} Sätze):            {t_all:5.2f} s  ({t_all/len(SENTS):.2f} s/Satz)")

cands = [s for s in SENTS if CAND.search(s)]
t = time.time()
for s in cands:
    ask(bp(s))
t_cand = time.time() - t
print(f"PER-SATZ nur Kandidaten ({len(cands)} von {len(SENTS)}): {t_cand:5.2f} s  (Vorfilter spart {len(SENTS)-len(cands)} Calls)")
