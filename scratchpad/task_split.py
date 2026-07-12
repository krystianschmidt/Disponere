#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Testet, ob das 1.5B eine Aufzählung in EINZELNE Aufgaben splitten kann
(statt binär 1/0). Prompt: gib jede To-do als eigenen kurzen Eintrag (JSON-Array),
[] wenn keine Aufgabe. Ollama-Proxy."""
import sys, io, json, urllib.request
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")

SENTS = [
    "Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.",
    "Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.",
    "Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.",
    "Am Wochenende sollte ich mich mit einem Freund treffen und die Urlaubsplanung angehen.",
    "Heute war ein ruhiger Tag.",
    "Ich muss echt sagen, das war ein schöner Tag.",
]

def ask(prompt):
    body = json.dumps({"model":"qwen2.5:1.5b","prompt":prompt,"stream":False,
                       "options":{"temperature":0,"seed":42}}).encode()
    req = urllib.request.Request("http://localhost:11434/api/generate", data=body,
                                 headers={"Content-Type":"application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["response"].strip()

def sp(s):
    return ('Der folgende Satz stammt aus einer Tagebuch-Notiz. Liste JEDE einzelne '
            'konkrete, noch offene Aufgabe (To-do) als eigenen KURZEN Eintrag im Imperativ/'
            'Infinitiv auf. Zerlege Aufzählungen ("einkaufen, waschen und zahlen") in '
            'EINZELNE Aufgaben. Nur die Aufgaben aus dem Satz — nichts hinzufügen. Vergangenes/'
            'Redewendungen ("ich muss sagen") sind KEINE Aufgabe.\n'
            'Antworte NUR mit einem JSON-Array von Strings, oder [] wenn keine Aufgabe.\n'
            'Beispiel Satz: "Ich möchte einkaufen, die Wäsche waschen und die Rechnung bezahlen."\n'
            'Beispiel Antwort: ["Einkaufen gehen","Wäsche waschen","Rechnung bezahlen"]\n\n'
            f'Satz: "{s}"')

ask("hi")
for s in SENTS:
    print(f'\n:: {s}')
    print(f'   -> {ask(sp(s))}')
