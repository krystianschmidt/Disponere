#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Validiert den HYBRID-Aufgaben-Ansatz VOR dem App-Umbau:
  1) Kandidaten-Vorfilter (umfassende Intent-Marker, hohe Recall) MINUS Ausschlüsse
     (Redewendung "muss sagen" etc.), dann
  2) LLM-binär (ja/nein bzw. 1/0) je Kandidat auf Ollama qwen2.5:1.5b.
Misst Recall/Precision auf einem Testset mit Fallen (Vergangenheit, Redewendung,
Wunsch/Zustand) + prüft das Ausgabeformat."""
import sys, io, json, urllib.request, re, time
sys.stdout = io.TextIOWrapper(sys.stdout.buffer, encoding="utf-8")

# ── Marker (Inklusion, Präsens-Absicht) + Ausschlüsse (Redewendung) ──
MARK = {
 "de": re.compile(r'\b(muss|müssen|musst|will|willst|wollen|möchte|möchten|möchtest|soll|sollst|sollen|sollte|solltest|werde|wirst|werden|plane|planen|brauche|vorhabe|vorhaben)\b|\bnicht vergessen\b|\bhab(e)? vor\b', re.I),
 "en": re.compile(r'\b(have to|has to|need to|needs to|want to|wants to|must|should|ought to|gonna|going to|plan to|remember to)\b|\bdon.?t forget\b|\bi.?ll\b', re.I),
 "es": re.compile(r'\b(tengo que|tienes que|hay que|quiero|quieres|debo|debes|debería|deberías|voy a|vas a|no olvidar|no olvides|tengo pensado)\b', re.I),
 "fr": re.compile(r'\b(dois|doit|il faut|faut que|veux|veut|devrais|devrait|vais|va|ne pas oublier|prévois)\b', re.I),
 "it": re.compile(r'\b(devo|deve|bisogna|voglio|vuole|dovrei|dovrebbe|vado a|non dimenticare|ho intenzione)\b', re.I),
}
EXCL = {
 "de": re.compile(r'\b(muss|müssen|musst)\b[^,.!?]*\b(sagen|zugeben|gestehen|ehrlich)\b', re.I),
 "en": re.compile(r'\b(have to|must)\b[^,.!?]*\b(say|admit)\b', re.I),
 "es": re.compile(r'\b(tengo que|debo)\b[^,.!?]*\bdecir\b', re.I),
 "fr": re.compile(r'\bdois\b[^,.!?]*\bdire\b', re.I),
 "it": re.compile(r'\bdevo\b[^,.!?]*\bdire\b', re.I),
}

TEST = {
 "de": [
  ("Morgen muss ich unbedingt beim Arzt anrufen und einen Termin vereinbaren.", True),
  ("Außerdem möchte ich nach der Arbeit einkaufen, die Wäsche waschen und endlich die Stromrechnung bezahlen.", True),
  ("Für den Sport will ich mir mindestens eine halbe Stunde Zeit nehmen.", True),
  ("Am Wochenende sollte ich mich noch mit einem Freund treffen.", True),
  ("Ich darf nicht vergessen, die Blumen zu gießen.", True),
  ("Ich werde morgen auf jeden Fall zum Zahnarzt gehen.", True),
  ("Heute war ein ruhiger Tag.", False),
  ("Ich habe heute die Blumen gegossen.", False),
  ("Ich musste gestern lange arbeiten.", False),
  ("Ich muss echt sagen, das war ein schöner Tag.", False),
  ("Ich will einfach nur glücklich sein.", False),
 ],
 "es": [
  ("Mañana tengo que llamar al médico sin falta.", True),
  ("Además quiero ir a la compra y pagar la factura de la luz.", True),
  ("Debería quedar con un amigo este fin de semana.", True),
  ("Hoy ha sido un día tranquilo.", False),
  ("Ayer tuve que trabajar mucho.", False),
  ("Tengo que decir que fue un buen día.", False),
 ],
}

def ask(prompt):
    body = json.dumps({"model":"qwen2.5:1.5b","prompt":prompt,"stream":False,
                       "options":{"temperature":0,"seed":42}}).encode()
    req = urllib.request.Request("http://localhost:11434/api/generate", data=body,
                                 headers={"Content-Type":"application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read())["response"].strip()

# Binär-Prompt: Ausgabe 1/0 (sprach-agnostisch parsebar)
def bp(s, lang):
    return ('Entscheide, ob dieser Satz eine konkrete, noch offene AUFGABE ist — etwas, '
            'das die Person in Zukunft noch erledigen will/muss/möchte (anrufen, kaufen, '
            'bezahlen, hingehen ...). Bereits Erledigtes/Vergangenes, Redewendungen, bloße '
            'Wünsche/Zustände und Fragen sind KEINE Aufgabe.\n'
            f'Antworte NUR mit 1 (Aufgabe) oder 0 (keine).\nSatz: "{s}"') if lang=="de" else (
            'Decide whether this sentence is a concrete, still-open TASK (something the person '
            'still needs/wants to do). Already-done/past things, figures of speech, mere '
            'wishes/states and questions are NOT tasks.\n'
            f'Answer ONLY with 1 (task) or 0 (not).\nSentence: "{s}"')

ask("hi")  # warmup
for lang in ("de","es"):
    print(f"\n===== {lang.upper()} =====")
    tp=fp=fn=tn=0
    t0=time.time(); calls=0
    for s, exp in TEST[lang]:
        cand = bool(MARK[lang].search(s)) and not EXCL[lang].search(s)
        if not cand:
            pred=False; note="(vorgefiltert)"
        else:
            calls+=1
            raw=ask(bp(s, lang)); pred = raw.strip().startswith("1"); note=f"LLM={raw[:6]!r}"
        ok = "OK " if pred==exp else "XX "
        tp+=pred and exp; fp+=pred and not exp; fn+=(not pred) and exp; tn+=(not pred) and not exp
        print(f'  {ok}{"T" if exp else "-"}->{ "AUFG" if pred else "  -  "} {note:16s} :: {s[:50]}')
    dt=time.time()-t0
    rec = tp/(tp+fn) if tp+fn else 1
    pre = tp/(tp+fp) if tp+fp else 1
    print(f"  Recall {tp}/{tp+fn}={rec:.0%}  Precision {tp}/{tp+fp}={pre:.0%}  | {calls} LLM-Calls, {dt:.1f}s")
