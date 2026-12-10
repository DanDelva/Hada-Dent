import io

import docx
import pytest

from app.ai import providers
from app.ai.extract import chunk_text, extract_pages
from app.ai.rag import bm25, tokenize
from pydantic import ValidationError

from app.config import Settings, get_settings, is_local_url
from app.routers.ai import parse_json
from tests.conftest import auth, register


class FakeProvider:
    name = "fake"

    def __init__(self, reply="Respuesta [1]", ok=True):
        self.reply, self.ok, self.calls = reply, ok, []

    def available(self):
        return self.ok, "" if self.ok else "caído"

    def complete(self, system, messages, *, max_tokens=2048, json_mode=False):
        self.calls.append((system, messages, json_mode))
        return self.reply


@pytest.fixture
def fake(monkeypatch):
    f = FakeProvider()
    monkeypatch.setattr("app.routers.ai.get_provider", lambda: f)
    return f


def test_status_without_provider_is_unavailable_not_error(client):
    h = auth(register(client))
    s = client.get("/ai/status", headers=h).json()
    assert s["available"] is False and "AI_PROVIDER" in s["detail"]
    r = client.post("/ai/chat", json={"messages": [{"role": "user", "content": "hola"}]}, headers=h)
    assert r.status_code == 503


def test_chat_grounded_with_sources(client, fake):
    h = auth(register(client))
    d = docx.Document()
    d.add_paragraph("El hipoclorito de sodio disuelve tejido orgánico y es antimicrobiano.")
    d.add_paragraph("La clorhexidina tiene sustantividad.")
    buf = io.BytesIO()
    d.save(buf)
    r = client.post("/documents", files={"file": ("irrigantes.docx", buf.getvalue())}, headers=h)
    assert r.status_code == 201 and r.json()["chunks"] >= 1
    r = client.post("/ai/chat", json={"messages": [{"role": "user", "content": "¿Qué hace el hipoclorito?"}]}, headers=h).json()
    assert r["grounded"] is True and r["sources"][0]["title"] == "irrigantes.docx"
    assert "FRAGMENTOS" in fake.calls[-1][0] and "hipoclorito" in fake.calls[-1][0]
    # Sin coincidencias: admite falta de información sin llamar al modelo.
    n = len(fake.calls)
    r = client.post("/ai/chat", json={"messages": [{"role": "user", "content": "órbita de Júpiter"}]}, headers=h).json()
    assert r["grounded"] is False and "No encontré información suficiente" in r["answer"]
    assert len(fake.calls) == n
    # Respuesta general (sin documentos) marcada como no basada en fuentes.
    r = client.post("/ai/chat", json={"messages": [{"role": "user", "content": "x"}], "use_documents": False}, headers=h).json()
    assert r["grounded"] is False and r["sources"] == []


def test_quota(client, fake, monkeypatch):
    monkeypatch.setattr(get_settings(), "ai_daily_quota", 2)
    h = auth(register(client))
    body = {"messages": [{"role": "user", "content": "hola"}], "use_documents": False}
    assert [client.post("/ai/chat", json=body, headers=h).status_code for _ in range(3)] == [200, 200, 429]


def test_generate_validates_json(client, fake):
    h = auth(register(client))
    fake.reply = 'Aquí está:\n```json\n{"items":[{"front":"¿Qué es la conductometría?","back":"Determinar la longitud de trabajo"},{"front":"","back":"x"}]}\n```'
    r = client.post("/ai/generate", json={"kind": "flashcards", "topic": "endodoncia"}, headers=h).json()
    assert r["items"] == [{"front": "¿Qué es la conductometría?", "back": "Determinar la longitud de trabajo"}]
    assert fake.calls[-1][2] is True  # modo JSON
    fake.reply = "no es json"
    assert client.post("/ai/generate", json={"kind": "summary", "text": "abc"}, headers=h).status_code == 502
    assert client.post("/ai/generate", json={"kind": "summary"}, headers=h).status_code == 400
    fake.reply = '{"items":[{"name":"Guantes","qty":"2","unit":"caja","category":"Bioseguridad"}]}'
    r = client.post("/ai/generate", json={"kind": "material_list", "text": "2 cajas de guantes"}, headers=h).json()
    assert r["items"][0]["qty"] == 2.0


def test_documents_list_delete_and_limits(client, monkeypatch):
    h = auth(register(client))
    other = auth(register(client, "otro@uni.mx"))
    r = client.post("/documents", files={"file": ("a.txt", "Texto de prueba sobre resinas.".encode())}, headers=h).json()
    assert [d["id"] for d in client.get("/documents", headers=h).json()] == [r["id"]]
    assert client.get("/documents", headers=other).json() == []
    assert client.delete(f"/documents/{r['id']}", headers=other).status_code == 404
    assert client.delete(f"/documents/{r['id']}", headers=h).status_code == 204
    assert client.post("/documents", files={"file": ("a.exe", b"MZ")}, headers=h).status_code == 415
    assert client.post("/documents", files={"file": ("vacio.txt", b"   ")}, headers=h).status_code == 422
    monkeypatch.setattr(get_settings(), "upload_max_mb", 0)
    assert client.post("/documents", files={"file": ("a.txt", b"x")}, headers=h).status_code == 413


def test_rag_helpers():
    assert tokenize("Conductometría y Ápice") == ["conductometria", "apice"]
    docs = [(1, "a", 1, "La lima K se usa para instrumentar"), (2, "b", 2, "El dique de hule aísla el campo")]
    assert bm25("dique aislamiento", docs)[0].chunk_id == 2
    assert bm25("", docs) == []
    chunks = chunk_text([(1, "\n\n".join(["párrafo " * 40] * 5))], size=300, overlap=50)
    assert all(len(t) <= 360 for _, t in chunks) and len(chunks) > 3
    assert extract_pages("x.md", "# Título".encode()) == [(None, "# Título")]
    assert parse_json('texto {"a": 1} fin') == {"a": 1}


def test_provider_factory_defaults():
    assert isinstance(providers.get_provider(), providers.NoProvider)

    # Solo IA local y gratuita: se rechazan URLs de servicios en internet.
    for url in ["http://localhost:11434", "http://127.0.0.1:8080/v1", "http://ollama:11434",
                "http://192.168.1.20:8080/v1", "http://host.docker.internal:8080/v1", "http://mi-pc.local:11434", "http://[::1]:11434"]:
        assert is_local_url(url), url
    for url in ["https://api.openai.com/v1", "https://api.groq.com/openai/v1", "https://ollama.com",
                "http://8.8.8.8:8080", "http://[2001:4860::8888]:80", "no-es-url"]:
        assert not is_local_url(url), url
    with pytest.raises(ValidationError):
        Settings(openai_base_url="https://api.openai.com/v1")
    with pytest.raises(ValidationError):
        Settings(ai_provider="anthropic")
