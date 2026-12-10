import os

os.environ.update({"ENV": "test", "DATABASE_URL": "sqlite://", "JWT_SECRET": "test-secret-" + "x" * 40, "AI_PROVIDER": "none"})

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.db import Base, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.routers import auth as auth_router  # noqa: E402


@pytest.fixture(autouse=True)
def fresh_db():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    auth_router._attempts.clear()
    yield


@pytest.fixture
def client():
    with TestClient(app) as c:
        yield c


def register(client, email="ana@uni.mx", password="contrasena-segura", **kw):
    r = client.post("/auth/register", json={"email": email, "password": password, "display_name": "Ana", **kw})
    assert r.status_code == 201, r.text
    return r.json()


def auth(tokens):
    return {"Authorization": f"Bearer {tokens['access_token']}"}
