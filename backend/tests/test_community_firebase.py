import time
from datetime import UTC, datetime, timedelta

import jwt
import pytest
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID

from sqlalchemy import select
from sqlalchemy.orm import Session

from app import security
from app.db import engine
from app.models import AuditLog
from app.config import get_settings
from tests.conftest import auth, register


def test_groups_roles_and_posts(client):
    admin = auth(register(client))  # primer usuario = admin
    alumno = auth(register(client, "alumno@uni.mx"))
    intruso = auth(register(client, "intruso@uni.mx"))
    assert client.post("/community/groups", json={"name": "Endodoncia I"}, headers=alumno).status_code == 403
    g = client.post("/community/groups", json={"name": "Endodoncia I", "description": "Grupo A"}, headers=admin).json()
    assert len(g["code"]) == 8
    j = client.post("/community/groups/join", json={"code": g["code"].lower()}, headers=alumno).json()
    assert j["my_role"] == "student" and "code" not in j
    assert client.post("/community/groups/join", json={"code": "NOEXISTE"}, headers=alumno).status_code == 404
    client.post(f"/community/groups/{g['id']}/posts", json={"text": "¿Cuándo es la práctica?"}, headers=alumno)
    client.post(f"/community/groups/{g['id']}/posts", json={"text": "El jueves."}, headers=admin)
    posts = client.get(f"/community/groups/{g['id']}/posts", headers=alumno).json()
    assert [p["text"] for p in posts] == ["El jueves.", "¿Cuándo es la práctica?"]
    assert posts[0]["author_role"] == "teacher"
    assert client.get(f"/community/groups/{g['id']}/posts", headers=intruso).status_code == 404
    assert client.post(f"/community/groups/{g['id']}/posts", json={"text": "x"}, headers=intruso).status_code == 404

    with Session(engine) as db:
        actions = set(db.scalars(select(AuditLog.action)))
    assert {"group_create", "group_join", "post_create"} <= actions


@pytest.fixture
def firebase_keys(monkeypatch):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "test")])
    now = datetime.now(UTC)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(1).not_valid_before(now - timedelta(days=1)).not_valid_after(now + timedelta(days=1))
            .sign(key, hashes.SHA256()))
    pem = cert.public_bytes(serialization.Encoding.PEM).decode()
    monkeypatch.setattr(security, "_firebase_certs", lambda: {"kid1": pem})
    monkeypatch.setattr(get_settings(), "firebase_project_id", "hada-test")
    return key


def fb_token(key, project="hada-test", kid="kid1", **claims):
    now = int(time.time())
    payload = {"iss": f"https://securetoken.google.com/{project}", "aud": project, "sub": "uid-123", "iat": now,
               "exp": now + 3600, "email": "fb@uni.mx", "email_verified": True, **claims}
    return jwt.encode(payload, key, algorithm="RS256", headers={"kid": kid})


def test_firebase_id_token_accepted_and_provisions_user(client, firebase_keys):
    h = {"Authorization": f"Bearer {fb_token(firebase_keys)}"}
    me = client.get("/auth/me", headers=h).json()
    assert me["email"] == "fb@uni.mx" and me["role"] == "student"
    # Mismo uid → mismo usuario; sincroniza normalmente.
    assert client.get("/auth/me", headers=h).json()["id"] == me["id"]
    assert client.get("/sync/pull", headers=h).status_code == 200


def test_firebase_token_with_wrong_audience_or_kid_rejected(client, firebase_keys):
    for tok in (fb_token(firebase_keys, project="otro"), fb_token(firebase_keys, kid="nope"),
                fb_token(firebase_keys, exp=int(time.time()) - 3600)):
        assert client.get("/auth/me", headers={"Authorization": f"Bearer {tok}"}).status_code == 401
