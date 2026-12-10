from __future__ import annotations

import json
import re
from datetime import UTC, datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..ai.providers import Msg, ProviderRefused, ProviderUnavailable, get_provider
from ..ai.rag import GENERATE_PROMPTS, SYSTEM_BASE, bm25, build_grounded_system
from ..config import get_settings
from ..db import get_db
from ..models import AiUsage, Chunk, Document, User
from ..schemas import ChatIn, ChatOut, GenerateIn, SourceOut
from ..security import get_current_user

router = APIRouter(prefix="/ai", tags=["ai"])

INSUFFICIENT = "No encontré información suficiente en tus documentos para responder con seguridad."


def _consume_quota(db: Session, user: User) -> None:
    s = get_settings()
    day = datetime.now(UTC).strftime("%Y-%m-%d")
    row = db.get(AiUsage, (user.id, day))
    if row is None:
        row = AiUsage(user_id=user.id, day=day, count=0)
        db.add(row)
    if row.count >= s.ai_daily_quota:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, f"Límite diario de {s.ai_daily_quota} solicitudes de IA alcanzado.")
    row.count += 1
    db.commit()


def _call(system: str, messages: list[Msg], **kw) -> str:
    p = get_provider()
    try:
        return p.complete(system, messages, **kw)
    except ProviderUnavailable as e:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, str(e)) from e
    except ProviderRefused as e:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(e)) from e


@router.get("/status")
def ai_status(user: User = Depends(get_current_user)) -> dict:
    p = get_provider()
    ok, detail = p.available()
    return {"available": ok, "provider": p.name, "detail": detail, "daily_quota": get_settings().ai_daily_quota}


def _user_chunks(db: Session, user_id: str) -> list[tuple[int, str, int | None, str]]:
    rows = db.execute(
        select(Chunk.id, Document.filename, Chunk.page, Chunk.text)
        .join(Document, Document.id == Chunk.document_id)
        .where(Chunk.user_id == user_id)
    ).all()
    return [(r[0], r[1], r[2], r[3]) for r in rows]


@router.post("/chat", response_model=ChatOut)
def chat(body: ChatIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> ChatOut:
    p = get_provider()
    ok, detail = p.available()
    if not ok:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, detail)
    question = next((m.content for m in reversed(body.messages) if m.role == "user"), "")
    msgs = [Msg(m.role, m.content) for m in body.messages]
    hits = []
    if body.use_documents:
        chunks = _user_chunks(db, user.id)
        if chunks:
            hits = bm25(question, chunks, k=get_settings().rag_top_k)
            if not hits:
                # Hay documentos pero ninguno es relevante: se admite sin gastar cuota.
                return ChatOut(answer=INSUFFICIENT + " Puedes desactivar 'Basar en mis documentos' para una respuesta general.",
                               grounded=False, provider=p.name, sources=[])
    _consume_quota(db, user)
    system = build_grounded_system(hits) if hits else SYSTEM_BASE
    answer = _call(system, msgs, max_tokens=1500)
    sources = [SourceOut(title=h.title, snippet=h.text[:240], page=h.page) for h in hits]
    return ChatOut(answer=answer.strip(), grounded=bool(hits), provider=p.name, sources=sources)


def parse_json(text: str) -> dict:
    """Extrae el primer objeto JSON de la respuesta del modelo."""
    text = text.strip()
    fence = re.search(r"```(?:json)?\s*(\{.*?\})\s*```", text, re.S)
    if fence:
        text = fence.group(1)
    start, end = text.find("{"), text.rfind("}")
    if start < 0 or end <= start:
        raise ValueError("sin JSON")
    return json.loads(text[start : end + 1])


def _validate(kind: str, d: dict) -> dict:
    if kind in ("flashcards",):
        items = [i for i in d.get("items", []) if isinstance(i, dict) and str(i.get("front", "")).strip() and str(i.get("back", "")).strip()]
        return {"items": [{"front": str(i["front"]).strip(), "back": str(i["back"]).strip()} for i in items[:30]]}
    if kind == "quiz":
        out = []
        for i in d.get("items", []):
            opts = i.get("options") if isinstance(i, dict) else None
            ans = i.get("answer") if isinstance(i, dict) else None
            if isinstance(opts, list) and len(opts) >= 2 and isinstance(ans, int) and 0 <= ans < len(opts):
                out.append({"prompt": str(i.get("prompt", "")), "options": [str(o) for o in opts], "answer": ans,
                            "explanation": str(i.get("explanation", ""))})
        return {"items": out}
    if kind == "material_list":
        out = []
        for i in d.get("items", []):
            if isinstance(i, dict) and str(i.get("name", "")).strip():
                try:
                    qty = float(i.get("qty", 1) or 1)
                except (TypeError, ValueError):
                    qty = 1.0
                out.append({"name": str(i["name"]).strip(), "qty": qty, "unit": str(i.get("unit", "pza")),
                            "category": str(i.get("category", "Otro")), "presentation": str(i.get("presentation", ""))})
        return {"items": out}
    if kind == "open_question":
        return {"question": str(d.get("question", "")), "answer": str(d.get("answer", ""))}
    return {"text": str(d.get("text", ""))}


@router.post("/generate")
def generate(body: GenerateIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> dict:
    p = get_provider()
    ok, detail = p.available()
    if not ok:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, detail)
    if not (body.topic or body.text):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Indica un tema o un texto.")
    _consume_quota(db, user)
    parts = [GENERATE_PROMPTS[body.kind]]
    if body.topic:
        parts.append(f"Tema: {body.topic}")
    if body.extra:
        parts.append(f"Datos adicionales: {json.dumps(body.extra, ensure_ascii=False)[:8000]}")
    if body.text:
        parts.append(f"Contenido de referencia:\n{body.text}")
    raw = _call(SYSTEM_BASE, [Msg("user", "\n\n".join(parts))], max_tokens=3000, json_mode=True)
    try:
        result = _validate(body.kind, parse_json(raw))
    except (ValueError, json.JSONDecodeError) as e:
        raise HTTPException(status.HTTP_502_BAD_GATEWAY, "La IA devolvió un formato inválido. Intenta de nuevo.") from e
    result["provider"] = p.name
    return result
