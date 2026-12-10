"""Autenticación: contraseñas Argon2, JWT propios y (opcional) ID tokens de Firebase."""
from __future__ import annotations

import secrets
import threading
import time
from datetime import UTC, datetime, timedelta

import httpx
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy import select
from sqlalchemy.orm import Session

from .config import get_settings
from .db import get_db
from .models import AuditLog, RefreshToken, User

_ph = PasswordHasher()
_bearer = HTTPBearer(auto_error=False)
ALG = "HS256"


def hash_password(p: str) -> str:
    return _ph.hash(p)


def verify_password(p: str, h: str | None) -> bool:
    if not h:
        return False
    try:
        return _ph.verify(h, p)
    except (VerifyMismatchError, InvalidHashError):
        return False


def create_access_token(user: User) -> tuple[str, int]:
    s = get_settings()
    ttl = s.access_ttl_minutes * 60
    now = int(time.time())
    token = jwt.encode(
        {"sub": user.id, "role": user.role, "typ": "access", "iat": now, "exp": now + ttl, "iss": "hada-dent"},
        s.jwt_secret,
        algorithm=ALG,
    )
    return token, ttl


def create_refresh_token(db: Session, user: User) -> str:
    s = get_settings()
    jti = secrets.token_urlsafe(32)
    exp = datetime.now(UTC) + timedelta(days=s.refresh_ttl_days)
    db.add(RefreshToken(jti=jti, user_id=user.id, expires_at=exp))
    return jwt.encode(
        {"sub": user.id, "jti": jti, "typ": "refresh", "exp": int(exp.timestamp()), "iss": "hada-dent"},
        s.jwt_secret,
        algorithm=ALG,
    )


def rotate_refresh_token(db: Session, token: str) -> User:
    """Valida y revoca el refresh token (rotación: cada uso emite uno nuevo)."""
    s = get_settings()
    try:
        payload = jwt.decode(token, s.jwt_secret, algorithms=[ALG], issuer="hada-dent")
    except jwt.PyJWTError as e:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión inválida o expirada") from e
    if payload.get("typ") != "refresh":
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token incorrecto")
    rt = db.get(RefreshToken, payload.get("jti"))
    if rt is None or rt.revoked:
        # Reutilización de un token revocado: se revocan todas las sesiones.
        if rt is not None:
            for t in db.scalars(select(RefreshToken).where(RefreshToken.user_id == rt.user_id)):
                t.revoked = True
            db.commit()
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Sesión revocada")
    rt.revoked = True
    user = db.get(User, payload["sub"])
    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Cuenta no disponible")
    return user


# ------------------------------------------------------------------ Firebase

_GOOGLE_CERTS = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"
_certs: dict[str, str] = {}
_certs_exp = 0.0
_certs_lock = threading.Lock()


def _firebase_certs() -> dict[str, str]:
    global _certs, _certs_exp
    with _certs_lock:
        if _certs and time.time() < _certs_exp:
            return _certs
        r = httpx.get(_GOOGLE_CERTS, timeout=10)
        r.raise_for_status()
        max_age = 3600
        for part in r.headers.get("cache-control", "").split(","):
            part = part.strip()
            if part.startswith("max-age="):
                max_age = int(part.split("=", 1)[1])
        _certs, _certs_exp = r.json(), time.time() + max_age
        return _certs


def verify_firebase_token(token: str, project_id: str, certs: dict[str, str] | None = None) -> dict:
    """Verifica un ID token de Firebase Auth según la documentación oficial
    (RS256, kid en certificados de Google, aud = project, iss = securetoken)."""
    header = jwt.get_unverified_header(token)
    if header.get("alg") != "RS256":
        raise jwt.InvalidTokenError("alg")
    pem = (certs or _firebase_certs()).get(header.get("kid", ""))
    if pem is None:
        raise jwt.InvalidTokenError("kid")
    from cryptography.x509 import load_pem_x509_certificate

    key = load_pem_x509_certificate(pem.encode()).public_key()
    payload = jwt.decode(
        token,
        key,
        algorithms=["RS256"],
        audience=project_id,
        issuer=f"https://securetoken.google.com/{project_id}",
        options={"require": ["exp", "iat", "sub"]},
        leeway=30,
    )
    if not payload.get("sub"):
        raise jwt.InvalidTokenError("sub")
    return payload


def _user_from_firebase(db: Session, payload: dict) -> User:
    uid = payload["sub"]
    user = db.scalar(select(User).where(User.firebase_uid == uid))
    if user:
        return user
    email = (payload.get("email") or f"{uid}@firebase.local").lower()
    user = db.scalar(select(User).where(User.email == email))
    if user and user.firebase_uid is None and payload.get("email_verified"):
        user.firebase_uid = uid  # vincular cuenta existente con correo verificado
    elif user is None:
        user = User(email=email, firebase_uid=uid, display_name=payload.get("name", ""), role="student")
        db.add(user)
    else:
        raise HTTPException(status.HTTP_409_CONFLICT, "El correo ya existe con otra cuenta. Verifica tu correo en Firebase.")
    db.commit()
    return user


def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer), db: Session = Depends(get_db)
) -> User:
    if creds is None:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Autenticación requerida", headers={"WWW-Authenticate": "Bearer"})
    s = get_settings()
    token = creds.credentials
    try:
        payload = jwt.decode(token, s.jwt_secret, algorithms=[ALG], issuer="hada-dent")
        if payload.get("typ") != "access":
            raise jwt.InvalidTokenError("typ")
        user = db.get(User, payload["sub"])
    except jwt.PyJWTError:
        if not s.firebase_project_id:
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token inválido o expirado") from None
        try:
            user = _user_from_firebase(db, verify_firebase_token(token, s.firebase_project_id))
        except (jwt.PyJWTError, httpx.HTTPError):
            raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Token inválido o expirado") from None
    if user is None or not user.is_active:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Cuenta no disponible")
    return user


def require_role(*roles: str):
    def dep(user: User = Depends(get_current_user)) -> User:
        if user.role not in roles:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "No tienes permiso para esta acción")
        return user

    return dep


def audit(db: Session, user_id: str | None, action: str, request: Request | None = None, **detail) -> None:
    ip = request.client.host if request and request.client else ""
    db.add(AuditLog(user_id=user_id, action=action, detail=detail, ip=ip))
