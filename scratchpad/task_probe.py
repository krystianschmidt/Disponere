#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Testet den deutschen Aufgaben-Prompt gegen Ollama qwen2.5:1.5b (Proxy fürs
Gerät): warum wird die Finanzen-/Einkaufs-Aufgabe (Satz 3, "möchte … bezahlen")
übersprungen — und hilft ein geschärfter Prompt? Mehrere Läufe (Ollama ist nicht
lauf-stabil, s. Memory)."""
import sys, io, json, urllib.request
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")

SENTS = [
    "Heute war ein ruhiger Tag.",
    "Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.",
    "Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.",
    "Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.",
    "Am Wochenende sollte ich mich noch mit einem Freund treffen und die Urlaubsplanung weiter angehen.",
]
NUMBERED = "\n".join(f"{i+1}. {s}" for i, s in enumerate(SENTS))
# Erwartet: [2, 3, 4, 5]  (Satz 1 ist Erzählung)

CURRENT = f'''Du erkennst Aufgaben (To-dos) in einer deutschen Tagebuch-Notiz. Unten stehen 5 nummerierte Sätze. Gib als JSON-Array NUR die Nummern der Sätze zurück, die eine KONKRETE, noch offene eigene Aufgabe ausdrücken — etwas, das die Person noch tun muss oder will (Präsens oder Zukunft).

Zähle NICHT als Aufgabe: Erzähltes in der Vergangenheit ("ich musste …", "ich habe … gemacht"), Redewendungen ("ich muss sagen", "nicht zu fassen"), Gefühle, allgemeine Vorsätze oder Wünsche ohne konkrete Handlung, Fragen.

Antwortformat: NUR ein JSON-Array von Zahlen, z. B. [2, 5] — oder [] wenn keine Aufgabe dabei ist. Keine weiteren Zeichen, nichts erfinden.

Sätze:
{NUMBERED}

Antworte NUR mit dem JSON-Array.'''

IMPROVED = f'''Du erkennst Aufgaben (To-dos) in einer deutschen Tagebuch-Notiz. Unten stehen 5 nummerierte Sätze. Gib als JSON-Array die Nummern ALLER Sätze zurück, die eine konkrete, noch offene eigene Handlung ankündigen, die die Person noch erledigen will — erkennbar an "muss", "will", "möchte", "sollte", "habe vor", "plane" oder "nicht vergessen".

Sei GRÜNDLICH: nimm auch Sätze, die mit "Außerdem/Auch/Und" beginnen, und Sätze, die MEHRERE Aufgaben bündeln (z. B. "einkaufen, waschen und die Rechnung bezahlen") — solange eine konkrete Handlung genannt wird.

Zähle NICHT: Vergangenes ("ich musste …", "ich habe … gemacht"), Redewendungen ("ich muss sagen"), reine Gefühle/Zustände, Fragen.

Beispiel:
1. Heute war ein ruhiger Tag.
2. Morgen muss ich zum Arzt.
3. Außerdem möchte ich einkaufen und die Stromrechnung bezahlen.
Antwort: [2, 3]

Antwortformat: NUR ein JSON-Array von Zahlen, z. B. [2, 3] — oder [] wenn keine Aufgabe dabei ist.

Sätze:
{NUMBERED}

Antworte NUR mit dem JSON-Array.'''


def ask(prompt):
    body = json.dumps({
        "model": "qwen2.5:1.5b", "prompt": prompt, "stream": False,
        "options": {"temperature": 0, "seed": 42},
    }).encode()
    req = urllib.request.Request("http://localhost:11434/api/generate", data=body,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["response"].strip()


for name, prompt in (("CURRENT", CURRENT), ("IMPROVED", IMPROVED)):
    print(f"\n===== {name}  (erwartet [2, 3, 4, 5]) =====")
    for run in range(3):
        try:
            print(f"  Lauf {run+1}: {ask(prompt)!r}")
        except Exception as e:
            print(f"  Lauf {run+1}: FEHLER {e}")
