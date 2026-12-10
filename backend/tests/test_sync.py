from tests.conftest import auth, register


def ch(id, updated, device="a", data=None, deleted=False, type="task"):
    return {"id": id, "type": type, "data": data or {"v": updated}, "updated_at": updated, "created_at": 1,
            "deleted": deleted, "version": 1, "device_id": device}


def test_push_pull_lww_and_conflicts(client):
    h = auth(register(client))
    r = client.post("/sync/push", json={"changes": [ch("t1", 100), ch("t2", 100)]}, headers=h).json()
    assert r == {"accepted": ["t1", "t2"], "conflicts": []}
    # Reintento idempotente
    assert client.post("/sync/push", json={"changes": [ch("t1", 100)]}, headers=h).json()["accepted"] == ["t1"]
    # Versión más vieja → conflicto con la del servidor
    r = client.post("/sync/push", json={"changes": [ch("t1", 50, "b")]}, headers=h).json()
    assert r["accepted"] == [] and r["conflicts"][0]["updated_at"] == 100
    # Empate: gana el device_id mayor (orden determinista igual al cliente)
    r = client.post("/sync/push", json={"changes": [ch("t1", 100, "z", {"v": "z"})]}, headers=h).json()
    assert r["accepted"] == ["t1"]
    p = client.get("/sync/pull", headers=h).json()
    assert [c["id"] for c in p["changes"]] == ["t2", "t1"]
    assert p["changes"][1]["data"] == {"v": "z"}
    # Pull incremental desde el cursor
    client.post("/sync/push", json={"changes": [ch("t2", 200, deleted=True)]}, headers=h)
    p2 = client.get("/sync/pull", params={"cursor": p["cursor"]}, headers=h).json()
    assert [c["id"] for c in p2["changes"]] == ["t2"] and p2["changes"][0]["deleted"] is True


def test_pagination_and_isolation_between_users(client):
    a = auth(register(client))
    b = auth(register(client, "beto@uni.mx"))
    client.post("/sync/push", json={"changes": [ch(f"x{i}", 10 + i) for i in range(5)]}, headers=a)
    p = client.get("/sync/pull", params={"limit": 2}, headers=a).json()
    assert len(p["changes"]) == 2 and p["has_more"] is True
    seen = [c["id"] for c in p["changes"]]
    while p["has_more"]:
        p = client.get("/sync/pull", params={"limit": 2, "cursor": p["cursor"]}, headers=a).json()
        seen += [c["id"] for c in p["changes"]]
    assert seen == [f"x{i}" for i in range(5)]
    # Otro usuario no ve ni pisa los datos
    assert client.get("/sync/pull", headers=b).json()["changes"] == []
    client.post("/sync/push", json={"changes": [ch("x0", 999)]}, headers=b)
    assert client.get("/sync/pull", headers=a).json()["changes"][0]["updated_at"] == 10


def test_batch_limit(client):
    h = auth(register(client))
    assert client.post("/sync/push", json={"changes": [ch(f"i{i}", 1) for i in range(501)]}, headers=h).status_code == 422
