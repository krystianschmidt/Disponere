#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Reproduziert den Geräte-Befund: gleicher Tagebuch-Text in DE/EN/ES, mit dem
ECHTEN e5 + nativen Prototypen. Zeigt Top-3-Scores je Satz — warum kippt ES?"""
import sys, io
import numpy as np
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")
from e5_classifier import E5Classifier, K_NEUTRAL_MARGIN, K_FINANZEN_MARGIN
import _native_classify_probe as P

SENT = {
    "de": [
        "Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.",
        "Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.",
        "Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.",
        "Am Wochenende sollte ich mich noch mit einem Freund treffen und die Urlaubsplanung weiter angehen.",
    ],
    "en": [
        "Tomorrow I absolutely have to call the doctor and make an appointment.",
        "I also want to go shopping after work, do the laundry",
        "finally pay the electricity bill.",
        "I want to set aside at least half an hour for exercise.",
        "This weekend, I should meet up with a friend and continue planning my vacation.",
    ],
    "es": [
        "Mañana tengo que llamar al médico sin falta para concertar una cita.",
        "Además, después del trabajo quiero ir a hacer la compra, poner la lavadora y pagar por fin la factura de la luz.",
        "Quiero dedicar al menos media hora al deporte.",
        "Este fin de semana debería quedar con un amigo y seguir planificando las vacaciones.",
        "Espero poder hacerlo todo sin volver a posponer nada.",
    ],
}

clf = E5Classifier()
for lang in ("es",):
    protos = P.build_protos(clf, lang)
    neutral = clf._embed_prototype(P.NEUTRAL[lang])
    fin = P.FINANCE_NAME[lang]
    print(f"\n===== {lang.upper()} =====")
    for s in SENT[lang]:
        v = clf._embed(clf._q(s))
        scored = sorted(((n, float(np.dot(v, p))) for n, p in protos.items()),
                        key=lambda x: -x[1])
        nscore = float(np.dot(v, neutral))
        top = scored[0]
        margin = K_FINANZEN_MARGIN if top[0] == fin else K_NEUTRAL_MARGIN
        tag = top[0] if (top[1] - nscore) >= margin else "— neutral"
        print(f"  {tag:14s} :: {s[:55]}")
        print("      " + "  ".join(f"{n}={sc:.3f}" for n, sc in scored[:3])
              + f"  | N={nscore:.3f}  (Marge {top[1]-nscore:+.3f})")
