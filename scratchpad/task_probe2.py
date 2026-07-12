#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Testet den PER-SATZ-Ansatz (binäres ja/nein je Satz) gegen den Listen-Ansatz.
Hypothese: ein 1.5B ist bei EINER simplen ja/nein-Frage zuverlässiger als beim
Herauspicken aus einer Liste. Ollama qwen2.5:1.5b als Proxy."""
import sys, io, json, urllib.request
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")

SENTS = [
    ("Heute war ein ruhiger Tag.", False),
    ("Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.", True),
    ("Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.", True),
    ("Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.", True),
    ("Am Wochenende sollte ich mich noch mit einem Freund treffen und die Urlaubsplanung weiter angehen.", True),
    ("Ich habe heute die Blumen gegossen.", False),
    ("Ich muss echt sagen, das war ein schöner Tag.", False),
]


def ask(prompt):
    body = json.dumps({"model": "qwen2.5:1.5b", "prompt": prompt, "stream": False,
                       "options": {"temperature": 0, "seed": 42}}).encode()
    req = urllib.request.Request("http://localhost:11434/api/generate", data=body,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["response"].strip()


def binprompt(sentence):
    return (
        'Entscheide, ob der Satz eine AUFGABE ist: eine konkrete Handlung, die die '
        'Person in Zukunft noch erledigen will/muss/möchte (z. B. anrufen, einkaufen, '
        'bezahlen, hingehen, waschen).\n\n'
        'KEINE Aufgabe ist:\n'
        '- bereits Erledigtes/Vergangenes: "ich habe … gemacht/gegossen", "ich war …", "gestern …".\n'
        '- eine Redewendung mit "muss": "ich muss sagen", "ich muss echt sagen", "ich muss zugeben".\n'
        '- ein Gefühl, eine Feststellung oder eine Frage.\n\n'
        'Antworte NUR mit "ja" oder "nein".\n'
        f'Satz: "{sentence}"')


for label in ("verbessert",):
    print(f"== PER-SATZ (binär, {label}) ==   (T=task erwartet)")
    correct = 0
    for s, exp in SENTS:
        ans = ask(binprompt(s)).lower()
        yes = ans.startswith("ja")
        ok = "OK " if yes == exp else "XX "
        correct += (yes == exp)
        print(f'  {ok}{"T" if exp else "-"} -> {ans[:12]!r:14s} :: {s[:52]}')
    print(f"  Trefferquote: {correct}/{len(SENTS)}")
