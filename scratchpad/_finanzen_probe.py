# -*- coding: utf-8 -*-
import sys
sys.stdout.reconfigure(encoding="utf-8")
from e5_classifier import E5Classifier
clf = E5Classifier()
cases = [
    "Diese Konzentration auf eine kreative Sache, das hat den Kopf total freigemacht.",
    "Ich vergesse das irgendwie voll oft, wie viel Energie mir das eigentlich gibt.",
    "Dieses Gefühl, etwas mit den eigenen Händen oder dem eigenen Verstand erschaffen zu haben, ist unbezahlbar.",
    "Ich muss dringend Grenzen zu setzen lernen.",
    "Da sieht man mal wieder, dass sich Dranbleiben einfach auszahlt.",
    "Die Details passen, das Ganze nimmt Form an.",
    "Ich muss das echt lernen, da Grenzen zu setzen.",
    # money control (should be Finanzen)
    "Ich muss diese Woche noch die Stromrechnung bezahlen.",
    "Für morgen muss ich noch eine Überweisung tätigen.",
]
for s in cases:
    r = clf.classify(s)
    tag = r["category"] if r["assign"] else "— NEUTRAL"
    print(f'{tag:12s} margin={r["margin"]:+.4f} gap={r["gap"]:+.4f} :: {s[:60]}')
    print("     ", " | ".join(f"{n}={sc:.4f}" for n, sc in r["top3"]), f"| NEU={r['neutral']:.4f}")
