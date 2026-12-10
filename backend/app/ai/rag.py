"""Recuperación BM25 (implementación propia, sin dependencias) y prompts."""
from __future__ import annotations

import math
import re
import unicodedata
from collections import Counter
from dataclasses import dataclass

_STOP = set(
    "el la los las de del y o u en un una unos unas que por para con sin se es al lo como cual cuales cuando donde mi me su sus a e "
    "son hay este esta estos estas ese esa eso ser fue sobre entre tambien mas muy ya no si le les nos".split()
)


def normalize(s: str) -> str:
    s = unicodedata.normalize("NFD", s.lower())
    return "".join(c for c in s if unicodedata.category(c) != "Mn")


def tokenize(s: str) -> list[str]:
    return [w for w in re.findall(r"[a-z0-9]+", normalize(s)) if len(w) > 1 and w not in _STOP]


@dataclass
class Hit:
    chunk_id: int
    score: float
    title: str
    page: int | None
    text: str


def bm25(query: str, docs: list[tuple[int, str, int | None, str]], k: int = 5, k1: float = 1.5, b: float = 0.75) -> list[Hit]:
    """docs = [(chunk_id, title, page, text)]."""
    q = tokenize(query)
    if not q or not docs:
        return []
    toks = [tokenize(d[3]) for d in docs]
    n = len(docs)
    avgdl = sum(len(t) for t in toks) / n or 1
    df: Counter[str] = Counter()
    for t in toks:
        df.update(set(t))
    hits: list[Hit] = []
    for (cid, title, page, text), t in zip(docs, toks):
        tf = Counter(t)
        score = 0.0
        for w in set(q):
            if w not in tf:
                continue
            idf = math.log(1 + (n - df[w] + 0.5) / (df[w] + 0.5))
            score += idf * tf[w] * (k1 + 1) / (tf[w] + k1 * (1 - b + b * len(t) / avgdl))
        if score > 0:
            hits.append(Hit(cid, score, title, page, text))
    hits.sort(key=lambda h: h.score, reverse=True)
    return hits[:k]


SYSTEM_BASE = (
    "Eres Mentor HaDa, tutor académico para estudiantes de odontología en español. "
    "Responde de forma clara, estructurada y breve. Reglas obligatorias: "
    "1) No inventes datos, dosis, ni referencias bibliográficas. "
    "2) Si la información no es suficiente para responder con seguridad, dilo explícitamente y sugiere consultar la bibliografía o al docente. "
    "3) Tus respuestas son apoyo de estudio y no sustituyen la supervisión clínica ni el criterio del docente. "
    "4) No solicites ni proceses datos que identifiquen a pacientes."
)


def build_grounded_system(hits: list[Hit]) -> str:
    ctx = "\n\n".join(
        f"[{i + 1}] {h.title}{f', p. {h.page}' if h.page else ''}:\n{h.text}" for i, h in enumerate(hits)
    )
    return (
        SYSTEM_BASE
        + " 5) Basa tu respuesta ÚNICAMENTE en los fragmentos de documentos proporcionados y cita las fuentes como [n]. "
        "Si los fragmentos no contienen la respuesta, responde exactamente que no hay información suficiente en los documentos.\n\n"
        f"FRAGMENTOS:\n{ctx}"
    )


GENERATE_PROMPTS: dict[str, str] = {
    "flashcards": 'Genera entre 5 y 12 tarjetas de estudio. Responde SOLO JSON: {"items":[{"front":"pregunta","back":"respuesta breve"}]}',
    "quiz": 'Genera 5 preguntas de opción múltiple con 4 opciones. Responde SOLO JSON: {"items":[{"prompt":"...","options":["a","b","c","d"],"answer":0,"explanation":"..."}]}',
    "study_plan": 'Propón un plan de estudio realista por días, priorizando lo urgente y con descansos. Responde SOLO JSON: {"text":"plan en texto con viñetas"}',
    "summary": 'Resume el contenido en viñetas claras. Responde SOLO JSON: {"text":"resumen"}',
    "concept_map": 'Crea un mapa conceptual jerárquico como esquema con sangría de dos espacios por nivel. Responde SOLO JSON: {"text":"esquema"}',
    "open_question": 'Genera una pregunta abierta de razonamiento clínico-académico y su respuesta modelo. Responde SOLO JSON: {"question":"...","answer":"..."}',
    "material_list": 'Convierte la lista de materiales en datos estructurados. Unidades válidas: pza, caja, paquete, jeringa, frasco, ml, g, kit. Categorías válidas: Consumible, Restaurador, Endodoncia, Impresión, Bioseguridad, Laboratorio, Instrumental, Libros, Otro. Responde SOLO JSON: {"items":[{"name":"...","qty":1,"unit":"pza","category":"Otro","presentation":""}]}',
}
