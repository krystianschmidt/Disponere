#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Kernfrage fuer den Split-Plan: Wenn wir eine Aufzaehlung in einzelne Aufgaben
splitten, klassifiziert e5 die KURZEN Einzel-Items in die RICHTIGE Kategorie?
(einkaufen->Alltag, Waesche->Alltag, Stromrechnung->Finanzen)  vs. das ganze
Segment (das aktuell zu Finanzen kippt)."""
import sys, io
import numpy as np
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")
from e5_classifier import E5Classifier, K_NEUTRAL_MARGIN, K_FINANZEN_MARGIN
import _native_classify_probe as P

ITEMS = [
    "Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.",
    "Außerdem möchte ich nach der Arbeit einkaufen",
    "nach der Arbeit einkaufen",
    "einkaufen",
    "die Wäsche waschen",
    "endlich die Stromrechnung bezahlen",
    "die Stromrechnung bezahlen",
    # zweite Aufzaehlung, gemischte Kategorien:
    "Ich muss noch meine Mutter anrufen und zum Sport gehen.",
    "meine Mutter anrufen",
    "zum Sport gehen",
]

clf = E5Classifier()
protos = P.build_protos(clf, "de")
neutral = clf._embed_prototype(P.NEUTRAL["de"])
for s in ITEMS:
    v = clf._embed(clf._q(s))
    scored = sorted(((n, float(np.dot(v, p))) for n, p in protos.items()),
                    key=lambda x: -x[1])
    nscore = float(np.dot(v, neutral))
    top = scored[0]
    margin = K_FINANZEN_MARGIN if top[0] == "Finanzen" else K_NEUTRAL_MARGIN
    tag = top[0] if (top[1] - nscore) >= margin else "— neutral"
    print(f"  {tag:12s} :: {s[:60]}")
    print("       " + "  ".join(f"{n}={sc:.3f}" for n, sc in scored[:3]) + f"  N={nscore:.3f}")
