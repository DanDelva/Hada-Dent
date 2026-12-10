from __future__ import annotations

import hmac
import time
from collections import defaultdict, deque

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ..config import get_settings
from ..db import get_db
from ..models import User
from ..schemas import LoginIn, RefreshIn, RegisterIn, TokenOut, UserOut
from ..security import (
    audit,
    create_access_token,
    create_refresh_token,
    get_current_user,
    hash_password,
    rotate_refresh_token,
    verify_password,
)

router = APIRouter(prefix="/auth", tags=["auth"])

# Limitador simple de intentos de inicio de sesión (por IP + correo).
_attempts: dict[str, deque[float]] = defaultdict(deque)
_WINDOW, _MAX = 300, 10


def _throttle(key: str) -> None:
    q = _attempts[key]
    now = time.monotonic()
    while q and now - q[0] > _WINDOW:
        q.popleft()
    if len(q) >= _MAX:
        raise HTTPException(status.HTTP_429_TOO_MANY_REQUESTS, "Demasiados intentos. Espera unos minutos.")
    q.append(now)


def _tokens(db: Session, user: User) -> TokenOut:
    access, ttl = create_access_token(user)
    refresh = create_refresh_token(db, user)
    db.commit()
    return TokenOut(
        access_token=access,
        refresh_token=refresh,
        expires_in=ttl,
        user=UserOut(id=user.id, email=user.email, display_name=user.display_name, role=user.role),
    )


def _eq(a: str, b: str) -> bool:
    return hmac.compare_digest(a.encode(), b.encode())


@router.post("/register", response_model=TokenOut, status_code=201)
def register(body: RegisterIn, request: Request, db: Session = Depends(get_db)) -> TokenOut:
    s = get_settings()
    _throttle(f"reg:{request.client.host if request.client else ''}")
    if s.registration_code and not _eq(body.invite_code or "", s.registration_code):
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Código de invitación requerido")
    email = body.email.lower()
    if db.scalar(select(User).where(User.email == email)):
        raise HTTPException(status.HTTP_409_CONFLICT, "Ese correo ya tiene una cuenta")
    role = "teacher" if s.teacher_code and _eq(body.teacher_code or "", s.teacher_code) else "student"
    first = db.scalar(select(User.id).limit(1)) is None
    user = User(email=email, password_hash=hash_password(body.password), display_name=body.display_name.strip(),
                role="admin" if first else role)
    db.add(user)
    db.flush()
    audit(db, user.id, "register", request, role=user.role)
    return _tokens(db, user)


@router.post("/login", response_model=TokenOut)
def login(body: LoginIn, request: Request, db: Session = Depends(get_db)) -> TokenOut:
    email = body.email.lower()
    _throttle(f"login:{request.client.host if request.client else ''}:{email}")
    user = db.scalar(select(User).where(User.email == email))
    if user is None or not verify_password(body.password, user.password_hash) or not user.is_active:
        audit(db, None, "login_failed", request)
        db.commit()
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Correo o contraseña incorrectos")
    audit(db, user.id, "login", request)
    return _tokens(db, user)


@router.post("/refresh", response_model=TokenOut)
def refresh(body: RefreshIn, db: Session = Depends(get_db)) -> TokenOut:
    user = rotate_refresh_token(db, body.refresh_token)
    return _tokens(db, user)


@router.get("/me", response_model=UserOut)
def me(user: User = Depends(get_current_user)) -> UserOut:
    return UserOut(id=user.id, email=user.email, display_name=user.display_name, role=user.role)
