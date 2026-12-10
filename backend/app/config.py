"""Configuración por variables de entorno. Ningún secreto vive en el código."""
from __future__ import annotations

import secrets
import warnings
from functools import lru_cache
from typing import Literal

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    env: Literal["development", "production", "test"] = "development"
    database_url: str = "sqlite:///./hada_dent.db"
    jwt_secret: str = ""
    access_ttl_minutes: int = 30
    refresh_ttl_days: int = 30
    cors_origins: str = "*"

    # Registro: abierto o solo con código de invitación institucional.
    registration_code: str = ""
    teacher_code: str = ""

    # Firebase (opcional): aceptar ID tokens de Firebase Auth del proyecto.
    firebase_project_id: str = ""

    # IA (opcional). none | ollama | openai_compatible | anthropic
    ai_provider: Literal["none", "ollama", "openai_compatible", "anthropic"] = "none"
    ai_timeout_seconds: float = 60.0
    ai_daily_quota: int = 100
    ollama_url: str = "http://localhost:11434"
    ollama_model: str = "llama3.2"
    openai_base_url: str = "http://localhost:8080/v1"
    openai_api_key: str = ""
    openai_model: str = "local-model"
    anthropic_api_key: str = ""
    anthropic_model: str = "claude-opus-5-5"
    anthropic_effort: Literal["low", "medium", "high", "xhigh", "max"] = "medium"

    upload_max_mb: int = 25
    rag_top_k: int = 5

    @field_validator("jwt_secret")
    @classmethod
    def _secret(cls, v: str) -> str:
        return v.strip()

    @property
    def cors_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    s = Settings()
    if not s.jwt_secret:
        if s.env == "production":
            raise RuntimeError("JWT_SECRET es obligatorio en producción (mínimo 32 caracteres aleatorios).")
        warnings.warn("JWT_SECRET no definido: se usa uno aleatorio temporal (las sesiones no sobreviven reinicios).")
        s.jwt_secret = secrets.token_urlsafe(48)
    elif s.env == "production" and len(s.jwt_secret) < 32:
        raise RuntimeError("JWT_SECRET debe tener al menos 32 caracteres.")
    return s
