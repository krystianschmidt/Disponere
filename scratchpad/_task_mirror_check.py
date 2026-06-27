# -*- coding: utf-8 -*-
import sys
sys.stdout.reconfigure(encoding="utf-8")
from quality_suite import extract_task_candidates as ex
cases = [
  ("Das darf ich nicht vergessen.", False),
  ("Ich darf das nicht vergessen.", False),
  ("Ich möchte das echt nicht vergessen.", False),
  ("Ich darf sowas nicht vergessen.", False),
  ("Ich darf die Stromrechnung nicht vergessen.", True),   # konkretes Objekt bleibt Aufgabe
  ("Ich muss diese Woche noch die Stromrechnung zahlen.", True),
  ("Erinnerung für morgen, dass ich Tabletten nehmen muss.", True),
]
allok = True
for text, want in cases:
    got = bool(ex([text]))
    ok = got == want
    allok = allok and ok
    print(f"  [{'OK ' if ok else 'FAIL'}] got={got} want={want}  {text}")
print("ALL OK" if allok else "MISMATCH")
