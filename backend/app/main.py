"""HaDa Dent API: sincronización, IA opcional (RAG), documentos y comunidad."""
from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from . import models  # noqa: F401  (registra tablas)
from .config import get_settings
from .db import Base, SessionLocal, engine
from .routers import ai, auth, community, documents, sync


@asynccontextmanager
async def lifespan(_: FastAPI):
    s = get_settings()
    # En desarrollo/pruebas se crean las tablas; en producción usar Alembic.
    if s.env != "production":
        Base.metadata.create_all(engine)
    yield


app = FastAPI(title="HaDa Dent API", version="1.0.0", lifespan=lifespan)
_s = get_settings()
app.add_middleware(
    CORSMiddleware,
    allow_origins=_s.cors_list,
    allow_credentials=False,  # autenticación por Bearer, no cookies
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["Authorization", "Content-Type"],
)


@app.middleware("http")
async def security_headers(request, call_next):
    resp = await call_next(request)
    resp.headers.setdefault("X-Content-Type-Options", "nosniff")
    resp.headers.setdefault("X-Frame-Options", "DENY")
    resp.headers.setdefault("Referrer-Policy", "no-referrer")
    resp.headers.setdefault("Cache-Control", "no-store")
    return resp


for r in (auth.router, sync.router, ai.router, documents.router, community.router):
    app.include_router(r)


@app.get("/health")
def health() -> dict:
    with SessionLocal() as db:
        db.execute(text("SELECT 1"))
    return {"status": "ok", "ai_provider": get_settings().ai_provider}
