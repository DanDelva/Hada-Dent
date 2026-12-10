"""Configuración por variables de entorno. Ningún secreto vive en el código."""
from __future__ import annotations

import ipaddress
import secrets
import warnings
from functools import lru_cache
from typing import Literal
from urllib.parse import urlsplit

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


def is_local_url(url: str) -> bool:
    """True si la URL apunta a tu equipo o a tu red privada.

    Evita conectar por error la IA a un servicio en internet que pueda cobrar.
    """
    try:
        host = (urlsplit(url).hostname or "").lower()
    except ValueError:
        return False
    if not host:
        return False
    try:
        ip = ipaddress.ip_address(host)
    except ValueError:
        # Nombres: localhost, Docker, mDNS (.local) o de un solo nivel (servicios de Compose / LAN).
        return host in {"localhost", "host.docker.internal"} or host.endswith(".local") or "." not in host
    return ip.is_loopback or ip.is_private or ip.is_link_local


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

    # IA (opcional y SIEMPRE gratuita): none | ollama | openai_compatible.
    # Solo se aceptan servidores locales (tu equipo o tu red), sin APIs de pago.
    ai_provider: Literal["none", "ollama", "openai_compatible"] = "none"
    ai_timeout_seconds: float = 60.0
    ai_daily_quota: int = 100
    ollama_url: str = "http://localhost:11434"
    ollama_model: str = "llama3.2"
    openai_base_url: str = "http://localhost:8080/v1"
    openai_api_key: str = ""
    openai_model: str = "local-model"

    upload_max_mb: int = 25
    rag_top_k: int = 5

    @field_validator("ollama_url", "openai_base_url")
    @classmethod
    def _solo_local(cls, v: str) -> str:
        if not is_local_url(v):
            raise ValueError(
                "Solo se permiten servidores de IA locales y gratuitos (localhost, red privada o "
                f"nombre de servicio de Docker). URL rechazada: {v!r}"
            )
        return v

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
