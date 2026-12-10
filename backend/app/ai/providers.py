"""Capa de abstracción de proveedores de IA.

Las claves viven solo en variables de entorno del servidor. Cambiar de
proveedor no afecta a la app ni al resto del backend.
"""
from __future__ import annotations

from dataclasses import dataclass
from typing import Protocol

import httpx

from ..config import Settings, get_settings


class ProviderUnavailable(Exception):
    """El proveedor no está configurado o no responde (→ HTTP 503)."""


class ProviderRefused(Exception):
    """El proveedor declinó la solicitud por políticas de seguridad."""


@dataclass
class Msg:
    role: str  # user | assistant
    content: str


class AIProvider(Protocol):
    name: str

    def available(self) -> tuple[bool, str]: ...

    def complete(self, system: str, messages: list[Msg], *, max_tokens: int = 2048, json_mode: bool = False) -> str: ...


class NoProvider:
    name = "none"

    def available(self) -> tuple[bool, str]:
        return False, "No hay proveedor de IA configurado en el servidor (AI_PROVIDER=none)."

    def complete(self, system, messages, *, max_tokens=2048, json_mode=False) -> str:
        raise ProviderUnavailable("IA desactivada en el servidor")


class OllamaProvider:
    """Modelos locales con Ollama (MIT). Sin costo ni envío de datos a terceros."""

    def __init__(self, s: Settings):
        self.url = s.ollama_url.rstrip("/")
        self.model = s.ollama_model
        self.timeout = s.ai_timeout_seconds
        self.name = f"ollama:{self.model}"

    def available(self) -> tuple[bool, str]:
        try:
            r = httpx.get(f"{self.url}/api/tags", timeout=5)
            r.raise_for_status()
            names = [m.get("name", "") for m in r.json().get("models", [])]
            if not any(n == self.model or n.startswith(self.model + ":") for n in names):
                return False, f"El modelo '{self.model}' no está descargado en Ollama (ollama pull {self.model})."
            return True, ""
        except httpx.HTTPError as e:
            return False, f"Ollama no responde: {e.__class__.__name__}"

    def complete(self, system, messages, *, max_tokens=2048, json_mode=False) -> str:
        body = {
            "model": self.model,
            "stream": False,
            "messages": [{"role": "system", "content": system}] + [{"role": m.role, "content": m.content} for m in messages],
            "options": {"num_predict": max_tokens, "temperature": 0.2},
        }
        if json_mode:
            body["format"] = "json"
        try:
            r = httpx.post(f"{self.url}/api/chat", json=body, timeout=self.timeout)
            r.raise_for_status()
            return r.json()["message"]["content"]
        except httpx.HTTPError as e:
            raise ProviderUnavailable(f"Ollama: {e.__class__.__name__}") from e


class OpenAICompatibleProvider:
    """Cualquier servidor con API compatible (llama.cpp server, vLLM, LM Studio…)."""

    def __init__(self, s: Settings):
        self.base = s.openai_base_url.rstrip("/")
        self.key = s.openai_api_key
        self.model = s.openai_model
        self.timeout = s.ai_timeout_seconds
        self.name = f"openai_compatible:{self.model}"

    def _headers(self) -> dict[str, str]:
        return {"Authorization": f"Bearer {self.key}"} if self.key else {}

    def available(self) -> tuple[bool, str]:
        try:
            r = httpx.get(f"{self.base}/models", headers=self._headers(), timeout=5)
            r.raise_for_status()
            return True, ""
        except httpx.HTTPError as e:
            return False, f"Servidor de modelos no responde: {e.__class__.__name__}"

    def complete(self, system, messages, *, max_tokens=2048, json_mode=False) -> str:
        body = {
            "model": self.model,
            "max_tokens": max_tokens,
            "temperature": 0.2,
            "messages": [{"role": "system", "content": system}] + [{"role": m.role, "content": m.content} for m in messages],
        }
        if json_mode:
            body["response_format"] = {"type": "json_object"}
        try:
            r = httpx.post(f"{self.base}/chat/completions", json=body, headers=self._headers(), timeout=self.timeout)
            r.raise_for_status()
            return r.json()["choices"][0]["message"]["content"]
        except (httpx.HTTPError, KeyError, IndexError) as e:
            raise ProviderUnavailable(f"Proveedor compatible: {e.__class__.__name__}") from e


class AnthropicProvider:
    """Claude mediante el SDK oficial `anthropic` (opcional, de pago por uso)."""

    def __init__(self, s: Settings):
        self.key = s.anthropic_api_key
        self.model = s.anthropic_model
        self.effort = s.anthropic_effort
        self.timeout = s.ai_timeout_seconds
        self.name = f"anthropic:{self.model}"
        self._client = None

    def _c(self):
        if self._client is None:
            import anthropic

            self._client = anthropic.Anthropic(api_key=self.key, timeout=self.timeout, max_retries=2)
        return self._client

    def available(self) -> tuple[bool, str]:
        if not self.key:
            return False, "Falta ANTHROPIC_API_KEY en el servidor."
        return True, ""

    def complete(self, system, messages, *, max_tokens=2048, json_mode=False) -> str:
        import anthropic

        if not self.key:
            raise ProviderUnavailable("Falta ANTHROPIC_API_KEY")
        try:
            # Respaldo del lado del servidor si el modelo declina por políticas.
            r = self._c().beta.messages.create(
                model=self.model,
                max_tokens=max(max_tokens, 4096),
                system=system,
                messages=[{"role": m.role, "content": m.content} for m in messages],
                output_config={"effort": self.effort},
                betas=["server-side-fallback-2026-07-01"],
                fallbacks="default",
            )
        except anthropic.RateLimitError as e:
            raise ProviderUnavailable("Límite de uso del proveedor alcanzado") from e
        except anthropic.APIStatusError as e:
            raise ProviderUnavailable(f"Proveedor respondió {e.status_code}") from e
        except anthropic.APIConnectionError as e:
            raise ProviderUnavailable("Sin conexión con el proveedor") from e
        if r.stop_reason == "refusal":
            raise ProviderRefused("El proveedor declinó responder esta solicitud.")
        return "".join(b.text for b in r.content if b.type == "text")


_cache: dict[str, AIProvider] = {}


def get_provider(s: Settings | None = None) -> AIProvider:
    s = s or get_settings()
    if s.ai_provider in _cache:
        return _cache[s.ai_provider]
    p: AIProvider = {
        "none": lambda: NoProvider(),
        "ollama": lambda: OllamaProvider(s),
        "openai_compatible": lambda: OpenAICompatibleProvider(s),
        "anthropic": lambda: AnthropicProvider(s),
    }[s.ai_provider]()
    _cache[s.ai_provider] = p
    return p
