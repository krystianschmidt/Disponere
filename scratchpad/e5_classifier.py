#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Python-Nachbildung des ECHTEN e5-Classifiers fuer den PC-Test.

Bildet lib/data/classifier/embedding_classifier.dart 1:1 nach — dasselbe Modell
(intfloat/multilingual-e5-base ONNX int8), dieselben Praefixe (query:/passage:),
dieselben Centroid-Prototypen aus den Kategorie-Beschreibungen, dieselbe
Neutral-Referenz, dieselbe Marge (kNeutralMargin=0.004), Mean-Pooling + L2-Norm.

Damit laesst sich die KLASSIFIKATIONS-KONFIGURATION lokal auf dem PC pruefen,
ohne am Geraet aufzunehmen. Es ist DASSELBE Modell wie am Geraet (gleiche ONNX-
Datei), nur die Runtime ist onnxruntime-python statt Flutter — die Ergebnisse
sind praktisch identisch (kleine Abweichungen nur durch BLAS/Threading moeglich).

# SYNC: CATEGORIES.description, NEUTRAL_EXAMPLES und K_NEUTRAL_MARGIN muessen mit
#   lib/domain/models/category.dart (defaultCategories) und
#   lib/data/classifier/embedding_classifier.dart (_neutralExamples, kNeutralMargin)
#   uebereinstimmen. Sie SIND die Konfiguration, die hier getestet wird.

Modelldateien werden beim ersten Lauf nach scratchpad/models/ geladen (~283 MB).
"""

import math
import os
import re
import sys
import urllib.request

import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

# ── Modell-Beschaffung (gleiche URLs wie embedding_classifier.dart) ──────────
MODEL_URL = (
    "https://huggingface.co/intfloat/multilingual-e5-base"
    "/resolve/main/onnx/model_qint8_avx512_vnni.onnx"
)
TOKENIZER_URL = (
    "https://huggingface.co/intfloat/multilingual-e5-base"
    "/resolve/main/onnx/tokenizer.json"
)
_HERE = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.join(_HERE, "models")
MODEL_PATH = os.path.join(MODELS_DIR, "e5_base_int8.onnx")
TOKENIZER_PATH = os.path.join(MODELS_DIR, "e5_base_tokenizer.json")
_MIN_MODEL = 200 * 1024 * 1024
_MIN_TOK = 1 * 1024 * 1024

# ── Konfiguration unter Test (SYNC mit dem Dart-Code, s.o.) ──────────────────
K_NEUTRAL_MARGIN = 0.004
# Hoehere Neutral-Marge NUR fuer Finanzen (enge, konkrete Kategorie). Abstrakte
# "Ich muss ..."-Reflexionssaetze kippten am Geraet knapp auf Finanzen; echte
# Geldsaetze liegen klar hoeher. NUR Finanzen, kein globaler Eingriff. (2026-07-08)
K_FINANZEN_MARGIN = 0.009


def _margin_for(name: str) -> float:
    return K_FINANZEN_MARGIN if name == "Finanzen" else K_NEUTRAL_MARGIN

CATEGORIES = [
    ("Gefühle", "Mir geht es emotional gerade nicht gut. Ich fühle mich leer und antriebslos. Ich bin gestresst und überfordert. Ich mache mir Sorgen und habe Angst. Ich bin traurig und niedergeschlagen. Meine Stimmung ist heute schlecht."),
    ("Arbeit", "Heute war viel los im Büro. Mein Chef hat mit mir gesprochen. Ich arbeite gerade an einem Projekt. Wir hatten ein Meeting auf der Arbeit. Mit meinen Kollegen lief es gut. Im Job gibt es gerade viel zu tun. Ich musste Überstunden machen wegen einem Projekt. Wegen der Deadline hatte ich viel zu erledigen. Mir ist eine neue Geschäftsidee eingefallen. Ich will mich selbstständig machen und ein eigenes Projekt aufbauen."),
    ("Familie", "Ich habe mit meiner Mutter telefoniert. Wir haben als Familie zusammen gegessen. Ich habe meine Eltern besucht. Meine Geschwister waren auch da. Ich habe Zeit mit meinen Kindern verbracht. Wir hatten ein schönes Familientreffen. Meine Schwester und mein Bruder kommen mich besuchen. Meine Kinder haben in der Schule etwas erlebt. Ich kümmere mich um meine Familie zu Hause. In der Familie helfen wir uns gegenseitig aus."),
    ("Beziehungen", "Ich hatte Streit mit meiner Frau. Ich habe mich mit einem Freund getroffen. Mein Partner und ich haben uns versöhnt. Ich war mit Freunden unterwegs. Ich hatte ein Date. Wir haben einen schönen Abend mit Freunden verbracht. Ich hatte Zoff mit meiner Partnerin wegen einer Kleinigkeit. Meine Frau und ich haben uns über etwas Alltägliches gestritten."),
    ("Gesundheit", "Ich war joggen und habe Sport gemacht. Ich hatte Kopfschmerzen und eine Tablette genommen. Ich war beim Arzt. Ich habe schlecht geschlafen und bin müde. Ich achte auf meine Ernährung und mein Essen. Mein Rücken tut weh. Ich war im Fitnessstudio und habe trainiert. Eine Runde joggen war heute richtig gut. Bewegung und Sport tun mir gut. Ich bin heute früh eine Runde laufen gewesen. Meine Erkältung wird langsam wieder besser. Ich bin krank und kuriere mich gerade aus. Ich habe richtig gut und erholsam geschlafen. Ich bin gestern früh ins Bett gegangen."),
    ("Finanzen", "Ich muss noch die Stromrechnung bezahlen. Ich will mein teures Abo kündigen. Ich spare jeden Monat Geld auf meinem Konto. Die Miete ist ganz schön teuer geworden. Mein Konto ist diesen Monat ziemlich leer. Heute kam mein Gehalt auf dem Konto an. Ich habe heute Geld für etwas ausgegeben. Ich musste eine Rechnung bezahlen und überweisen. Das war ganz schön teuer und hat viel gekostet."),
    ("Alltag", "Ich habe eingekauft und die Wohnung geputzt. Ich habe den Haushalt gemacht. Mein Auto musste in die Werkstatt. Der Reifen war kaputt. Ich hatte noch einen Termin und einen Behördengang. Ich habe ein paar Besorgungen erledigt."),
]

NEUTRAL_EXAMPLES = (
    "Wie läuft es so bei dir? Es geht mir soweit ganz okay. "
    "Mehr gibt es dazu eigentlich nicht zu sagen. Heute war ein ganz gewöhnlicher Tag. "
    "Im Großen und Ganzen war alles normal. Ja, das passt schon so. "
    "Nichts Besonderes ist heute passiert. Alles läuft seinen gewohnten Gang. "
    "Einen schönen guten Abend zusammen. Ich spreche hier einfach mal frei ins Mikrofon. "
    "Ich halte kurz fest, wie mein Tag heute so war. Ich fange mal ganz vorne an zu erzählen. "
    "Wie gesagt, ich erzähle jetzt einfach ein bisschen von meinem Tag. "
    "Das kann ich auf jeden Fall so sagen."
)


def _download(url: str, path: str, min_size: int) -> None:
    if os.path.exists(path) and os.path.getsize(path) >= min_size:
        return
    os.makedirs(MODELS_DIR, exist_ok=True)
    name = os.path.basename(path)
    print(f"[e5] lade {name} … (einmalig)", file=sys.stderr)
    tmp = path + ".part"
    with urllib.request.urlopen(url, timeout=300) as resp, open(tmp, "wb") as f:
        while True:
            chunk = resp.read(1 << 20)
            if not chunk:
                break
            f.write(chunk)
    os.replace(tmp, path)
    print(f"[e5] {name} fertig ({os.path.getsize(path)//(1024*1024)} MB)", file=sys.stderr)


class E5Classifier:
    """Echtes e5 — dieselbe Klassifikations-Logik wie EmbeddingClassifier (Dart)."""

    def __init__(self):
        _download(TOKENIZER_URL, TOKENIZER_PATH, _MIN_TOK)
        _download(MODEL_URL, MODEL_PATH, _MIN_MODEL)
        self.tok = Tokenizer.from_file(TOKENIZER_PATH)
        so = ort.SessionOptions()
        so.intra_op_num_threads = 2
        self.sess = ort.InferenceSession(MODEL_PATH, so, providers=["CPUExecutionProvider"])
        self._input_names = {i.name for i in self.sess.get_inputs()}
        # Prototypen (Centroid je Beschreibung) + Neutral-Referenz.
        self.prototypes = {name: self._embed_prototype(desc) for name, desc in CATEGORIES}
        self.neutral = self._embed_prototype(NEUTRAL_EXAMPLES)

    # e5-Praefixe
    @staticmethod
    def _q(t): return f"query: {t}"
    @staticmethod
    def _p(t): return f"passage: {t}"

    def _embed(self, text: str) -> np.ndarray:
        enc = self.tok.encode(text)  # add_special_tokens=True (Default, via tokenizer.json)
        ids = np.array([enc.ids], dtype=np.int64)
        mask = np.array([enc.attention_mask], dtype=np.int64)
        feeds = {"input_ids": ids, "attention_mask": mask}
        if "token_type_ids" in self._input_names:
            feeds["token_type_ids"] = np.zeros_like(ids)
        out = self.sess.run(None, feeds)[0][0]  # [len, dim]
        m = np.array(enc.attention_mask, dtype=np.float32)[:, None]
        pooled = (out * m).sum(axis=0) / max(m.sum(), 1.0)  # Mean-Pooling mit Maske
        norm = math.sqrt(float((pooled * pooled).sum())) + 1e-12
        return pooled / norm  # L2-Norm

    def _embed_prototype(self, description: str) -> np.ndarray:
        examples = [s.strip() for s in re.split(r"(?<=[.!?])\s+", description) if s.strip()]
        if len(examples) <= 1:
            return self._embed(self._p(description))
        vecs = np.stack([self._embed(self._p(s)) for s in examples])
        avg = vecs.mean(axis=0)
        norm = math.sqrt(float((avg * avg).sum())) + 1e-12
        return avg / norm

    def classify(self, statement: str) -> dict:
        v = self._embed(self._q(statement))
        scored = sorted(
            ((name, float(np.dot(v, proto))) for name, proto in self.prototypes.items()),
            key=lambda x: x[1], reverse=True,
        )
        top_name, top_score = scored[0]
        neutral_score = float(np.dot(v, self.neutral))
        gap = scored[0][1] - scored[1][1] if len(scored) > 1 else 1.0
        return {
            "category": top_name,
            "score": top_score,
            "neutral": neutral_score,
            "margin": top_score - neutral_score,
            "gap": gap,
            "assign": (top_score - neutral_score) >= _margin_for(top_name),
            "top3": scored[:3],
        }


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
    except AttributeError:
        pass
    clf = E5Classifier()
    for s in (sys.argv[1:] or ["Heute war im Büro richtig viel Stress.",
                               "Hallo, wie geht es dir?"]):
        r = clf.classify(s)
        tag = r["category"] if r["assign"] else "— (neutral)"
        print(f'{tag:14s} margin={r["margin"]:+.4f}  :: "{s}"')
        print("   ", " | ".join(f"{n}={sc:.4f}" for n, sc in r["top3"]),
              f"| NEUTRAL={r['neutral']:.4f}")
