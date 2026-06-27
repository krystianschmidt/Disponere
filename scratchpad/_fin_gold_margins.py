# -*- coding: utf-8 -*-
import sys
sys.stdout.reconfigure(encoding="utf-8")
from e5_classifier import E5Classifier
clf = E5Classifier()
gold_fin = [
 "Ich muss diese Woche noch die Stromrechnung zahlen.",
 "Ich will mein Netflix-Abo kündigen, das ich nicht mehr nutze.",
 "Ich habe heute 50 Euro für eine neue Hose ausgegeben.",
 "Abends musste ich noch schnell die Miete überweisen.",
 "Mein Konto ist diesen Monat ziemlich leer.",
 "Ich versuche gerade, jeden Monat etwas Geld zu sparen.",
 "Die Rechnung vom Handwerker war ganz schön teuer.",
 "Heute kam endlich mein Gehalt auf dem Konto an.",
 "Ich muss heute Abend noch die Steuerunterlagen sortieren.",
 "Für morgen muss ich noch eine Überweisung tätigen.",
 "Ich muss diese Woche noch eine Rechnung überweisen.",
]
worst = 99
for s in gold_fin:
    r = clf.classify(s)
    ok = r["category"]=="Finanzen" and r["assign"]
    if r["category"]=="Finanzen":
        worst = min(worst, r["margin"])
    print(f'{"OK " if ok else "!! "}{r["category"]:10s} margin={r["margin"]:+.4f} :: {s[:55]}')
print(f"\nWorst (min) margin among Finanzen-winning golds: {worst:+.4f}")
