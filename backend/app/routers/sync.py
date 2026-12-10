"""Sincronización local-first: push con LWW y pull incremental por cursor."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Query
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..db import get_db
from ..models import Record, User, UserSeq
from ..schemas import Change, PullOut, PushIn, PushOut
from ..security import get_current_user

router = APIRouter(prefix="/sync", tags=["sync"])


def is_newer(a_updated: int, a_device: str, b_updated: int, b_device: str) -> bool:
    """Orden total determinista idéntico al cliente (updated_at, device_id)."""
    if a_updated != b_updated:
        return a_updated > b_updated
    return a_device > b_device


def _to_change(r: Record) -> Change:
    return Change(id=r.id, type=r.type, data=r.data, updated_at=r.updated_at, created_at=r.created_at,
                  deleted=r.deleted, version=r.version, device_id=r.device_id)


def _next_seq(db: Session, user_id: str) -> int:
    row = db.execute(select(UserSeq).where(UserSeq.user_id == user_id).with_for_update()).scalar_one_or_none()
    if row is None:
        row = UserSeq(user_id=user_id, seq=0)
        db.add(row)
    row.seq += 1
    db.flush()
    return row.seq


@router.post("/push", response_model=PushOut)
def push(body: PushIn, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> PushOut:
    accepted: list[str] = []
    conflicts: list[Change] = []
    seen: set[str] = set()
    for c in body.changes:
        if c.id in seen:  # duplicados en el mismo lote
            continue
        seen.add(c.id)
        cur = db.get(Record, (user.id, c.id))
        if cur is not None:
            same = cur.updated_at == c.updated_at and cur.device_id == c.device_id
            if same:
                accepted.append(c.id)  # reintento idempotente
                continue
            if not is_newer(c.updated_at, c.device_id, cur.updated_at, cur.device_id):
                conflicts.append(_to_change(cur))
                continue
        seq = _next_seq(db, user.id)
        if cur is None:
            db.add(Record(user_id=user.id, id=c.id, type=c.type, data=c.data, created_at=c.created_at or c.updated_at,
                          updated_at=c.updated_at, deleted=c.deleted, version=c.version, device_id=c.device_id,
                          server_seq=seq))
        else:
            cur.type, cur.data, cur.updated_at = c.type, c.data, c.updated_at
            cur.deleted, cur.version, cur.device_id, cur.server_seq = c.deleted, c.version, c.device_id, seq
        accepted.append(c.id)
    db.commit()
    return PushOut(accepted=accepted, conflicts=conflicts)


@router.get("/pull", response_model=PullOut)
def pull(
    cursor: str | None = None,
    limit: int = Query(200, ge=1, le=500),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PullOut:
    after = int(cursor) if cursor and cursor.isdigit() else 0
    rows = db.scalars(
        select(Record)
        .where(Record.user_id == user.id, Record.server_seq > after)
        .order_by(Record.server_seq)
        .limit(limit + 1)
    ).all()
    page = rows[:limit]
    return PullOut(
        changes=[_to_change(r) for r in page],
        cursor=str(page[-1].server_seq) if page else cursor,
        has_more=len(rows) > limit,
    )
