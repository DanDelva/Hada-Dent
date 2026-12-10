from app.config import get_settings
from tests.conftest import auth, register


def test_register_login_refresh_rotation(client):
    t = register(client)
    assert t["user"]["role"] == "admin"  # el primer usuario administra
    assert client.get("/auth/me", headers=auth(t)).json()["email"] == "ana@uni.mx"
    assert client.post("/auth/register", json={"email": "ANA@uni.mx", "password": "otra-clave-123"}).status_code == 409
    assert client.post("/auth/login", json={"email": "ana@uni.mx", "password": "mala"}).status_code == 401
    t2 = client.post("/auth/login", json={"email": "Ana@Uni.mx", "password": "contrasena-segura"}).json()
    r = client.post("/auth/refresh", json={"refresh_token": t2["refresh_token"]})
    assert r.status_code == 200
    # Reutilizar un refresh token revocado invalida todas las sesiones.
    assert client.post("/auth/refresh", json={"refresh_token": t2["refresh_token"]}).status_code == 401
    assert client.post("/auth/refresh", json={"refresh_token": r.json()["refresh_token"]}).status_code == 401


def test_requires_auth_and_rejects_bad_tokens(client):
    assert client.get("/sync/pull").status_code == 401
    assert client.get("/sync/pull", headers={"Authorization": "Bearer basura"}).status_code == 401
    t = register(client)
    # Un refresh token no sirve como access token.
    assert client.get("/sync/pull", headers={"Authorization": f"Bearer {t['refresh_token']}"}).status_code == 401


def test_password_policy_and_throttle(client):
    assert client.post("/auth/register", json={"email": "a@b.mx", "password": "corta"}).status_code == 422
    register(client)
    codes = [client.post("/auth/login", json={"email": "ana@uni.mx", "password": "x"}).status_code for _ in range(12)]
    assert codes[-1] == 429


def test_teacher_code_and_invite(client, monkeypatch):
    register(client)  # admin
    s = get_settings()
    monkeypatch.setattr(s, "teacher_code", "DOCENTE-2026")
    monkeypatch.setattr(s, "registration_code", "UNI")
    assert client.post("/auth/register", json={"email": "x@u.mx", "password": "12345678x"}).status_code == 403
    t = register(client, "prof@u.mx", invite_code="UNI", teacher_code="DOCENTE-2026")
    assert t["user"]["role"] == "teacher"
    t = register(client, "alu@u.mx", invite_code="UNI", teacher_code="incorrecto")
    assert t["user"]["role"] == "student"


def test_security_headers(client):
    r = client.get("/health")
    assert r.json()["status"] == "ok"
    assert r.headers["x-content-type-options"] == "nosniff"
