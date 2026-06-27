import sys
sys.stdout.reconfigure(encoding="utf-8")
from e5_classifier import E5Classifier
from real_suite import GOLD_NEUTRAL, GOLD

clf = E5Classifier()
ms = sorted(((clf.classify(t)["margin"], t) for t in GOLD_NEUTRAL), reverse=True)
print("Top-3 Neutral-Margen (naechste an faelschlicher Zuordnung):")
for m, t in ms[:3]:
    print(f"  {m:+.4f}  {t[:60]}")
print("Kleinste Neutral-Marge:", f"{ms[-1][0]:+.4f}")
print()
print("Fehlende Gold-Faelle (margin | top3):")
for text, exp in GOLD:
    r = clf.classify(text)
    if not (r["assign"] and r["category"] == exp):
        t3 = " | ".join(f"{n}={s:.4f}" for n, s in r["top3"])
        print(f"  soll {exp}: margin={r['margin']:+.4f}  [{t3}]  NEUTRAL={r['neutral']:.4f}")
