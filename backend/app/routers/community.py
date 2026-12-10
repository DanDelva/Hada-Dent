from __future__ import annotations

import secrets

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..db import get_db
from ..models import Group, Membership, Post, User
from ..schemas import GroupIn, JoinIn, PostIn
from ..security import audit, get_current_user, require_role

router = APIRouter(prefix="/community", tags=["community"])
_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def _code() -> str:
    return "".join(secrets.choice(_ALPHABET) for _ in range(8))


def _membership(db: Session, group_id: str, user: User) -> Membership:
    m = db.get(Membership, (group_id, user.id))
    if m is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Grupo no encontrado")
    return m


def _group_out(g: Group, role: str) -> dict:
    out = {"id": g.id, "name": g.name, "description": g.description, "my_role": role}
    if role in ("teacher", "admin"):
        out["code"] = g.code
    return out


@router.get("/groups")
def my_groups(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[dict]:
    rows = db.execute(
        select(Group, Membership.role).join(Membership, Membership.group_id == Group.id).where(Membership.user_id == user.id)
        .order_by(Group.created_at.desc())
    ).all()
    return [_group_out(g, r) for g, r in rows]


@router.post("/groups", status_code=201)
def create_group(body: GroupIn, request: Request, user: User = Depends(require_role("teacher", "admin")), db: Session = Depends(get_db)) -> dict:
    g = Group(name=body.name.strip(), description=body.description.strip(), code=_code(), owner_id=user.id)
    db.add(g)
    db.flush()
    db.add(Membership(group_id=g.id, user_id=user.id, role="teacher"))
    audit(db, user.id, "group_create", request, group_id=g.id)
    db.commit()
    return _group_out(g, "teacher")


@router.post("/groups/join")
def join(body: JoinIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> dict:
    g = db.scalar(select(Group).where(Group.code == body.code.strip().upper()))
    if g is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Código de grupo no válido")
    m = db.get(Membership, (g.id, user.id))
    if m is None:
        m = Membership(group_id=g.id, user_id=user.id, role="student")
        db.add(m)
        audit(db, user.id, "group_join", request, group_id=g.id)
        db.commit()
    return _group_out(g, m.role)


@router.get("/groups/{group_id}/posts")
def posts(group_id: str, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[dict]:
    _membership(db, group_id, user)
    rows = db.execute(
        select(Post, User.display_name, Membership.role)
        .join(User, User.id == Post.author_id)
        .outerjoin(Membership, (Membership.group_id == Post.group_id) & (Membership.user_id == Post.author_id))
        .where(Post.group_id == group_id)
        .order_by(Post.created_at.desc())
        .limit(200)
    ).all()
    return [
        {"id": p.id, "text": p.text, "author_name": name or "Usuario", "author_role": role or "student",
         "created_at": p.created_at.isoformat()}
        for p, name, role in rows
    ]


@router.post("/groups/{group_id}/posts", status_code=201)
def create_post(group_id: str, body: PostIn, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> dict:
    _membership(db, group_id, user)
    p = Post(group_id=group_id, author_id=user.id, text=body.text.strip())
    db.add(p)
    db.flush()
    audit(db, user.id, "post_create", request, group_id=group_id, post_id=p.id)
    db.commit()
    return {"id": p.id}
