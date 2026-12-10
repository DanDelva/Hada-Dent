from __future__ import annotations

from fastapi import APIRouter, Depends, File, HTTPException, Request, UploadFile, status
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from ..ai.extract import UnsupportedDocument, chunk_text, extract_pages
from ..config import get_settings
from ..db import get_db
from ..models import Chunk, Document, User
from ..security import audit, get_current_user

router = APIRouter(prefix="/documents", tags=["documents"])


@router.post("", status_code=201)
async def upload(request: Request, file: UploadFile = File(...), user: User = Depends(get_current_user),
                 db: Session = Depends(get_db)) -> dict:
    limit = get_settings().upload_max_mb * 1024 * 1024
    data = await file.read(limit + 1)
    if len(data) > limit:
        raise HTTPException(status.HTTP_413_CONTENT_TOO_LARGE, f"El archivo supera {get_settings().upload_max_mb} MB")
    name = (file.filename or "documento").replace("/", "_")[:255]
    try:
        pages = extract_pages(name, data)
    except UnsupportedDocument as e:
        raise HTTPException(status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, str(e)) from e
    except Exception as e:  # archivo dañado
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "No se pudo leer el documento") from e
    chunks = chunk_text(pages)
    if not chunks:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT,
                            "No se encontró texto. Si es un PDF escaneado, aplica OCR antes de subirlo.")
    doc = Document(user_id=user.id, filename=name, mime=file.content_type or "", size=len(data), chunks=len(chunks))
    db.add(doc)
    db.flush()
    db.add_all(Chunk(document_id=doc.id, user_id=user.id, idx=i, page=p, text=t) for i, (p, t) in enumerate(chunks))
    audit(db, user.id, "document_upload", request, document_id=doc.id, size=len(data))
    db.commit()
    return {"id": doc.id, "filename": name, "chunks": len(chunks)}


@router.get("")
def list_documents(user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> list[dict]:
    docs = db.scalars(select(Document).where(Document.user_id == user.id).order_by(Document.created_at.desc())).all()
    return [{"id": d.id, "filename": d.filename, "size": d.size, "chunks": d.chunks, "created_at": d.created_at.isoformat()} for d in docs]


@router.delete("/{doc_id}", status_code=204)
def delete_document(doc_id: str, request: Request, user: User = Depends(get_current_user), db: Session = Depends(get_db)) -> None:
    doc = db.get(Document, doc_id)
    if doc is None or doc.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Documento no encontrado")
    db.execute(delete(Chunk).where(Chunk.document_id == doc_id))
    db.delete(doc)
    audit(db, user.id, "document_delete", request, document_id=doc_id)
    db.commit()
