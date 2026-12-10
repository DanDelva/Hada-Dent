"""Extracción de texto de documentos (PDF, DOCX, PPTX, TXT/MD)."""
from __future__ import annotations

import io


class UnsupportedDocument(ValueError):
    pass


def extract_pages(filename: str, data: bytes) -> list[tuple[int | None, str]]:
    """Devuelve [(página/diapositiva, texto)]."""
    ext = filename.lower().rsplit(".", 1)[-1] if "." in filename else ""
    if ext == "pdf":
        from pypdf import PdfReader

        reader = PdfReader(io.BytesIO(data))
        if reader.is_encrypted:
            raise UnsupportedDocument("El PDF está protegido con contraseña.")
        return [(i + 1, (p.extract_text() or "").strip()) for i, p in enumerate(reader.pages)]
    if ext == "docx":
        import docx

        d = docx.Document(io.BytesIO(data))
        return [(None, "\n\n".join(p.text for p in d.paragraphs if p.text.strip()))]
    if ext == "pptx":
        from pptx import Presentation

        prs = Presentation(io.BytesIO(data))
        out = []
        for i, slide in enumerate(prs.slides, start=1):
            parts = [sh.text_frame.text for sh in slide.shapes if getattr(sh, "has_text_frame", False) and sh.text_frame.text.strip()]
            out.append((i, "\n".join(parts)))
        return out
    if ext in ("txt", "md", "csv"):
        return [(None, data.decode("utf-8", errors="replace"))]
    raise UnsupportedDocument("Formato no soportado. Usa PDF, DOCX, PPTX, TXT o MD.")


def chunk_text(pages: list[tuple[int | None, str]], size: int = 900, overlap: int = 150) -> list[tuple[int | None, str]]:
    """Fragmenta por párrafos hasta ~size caracteres con solapamiento."""
    chunks: list[tuple[int | None, str]] = []
    for page, text in pages:
        paras = [p.strip() for p in text.replace("\r", "").split("\n\n") if p.strip()]
        buf = ""
        for para in paras:
            while len(para) > size:  # párrafo enorme
                if buf:
                    chunks.append((page, buf))
                    buf = ""
                chunks.append((page, para[:size]))
                para = para[size - overlap:]
            if len(buf) + len(para) + 2 > size and buf:
                chunks.append((page, buf))
                buf = buf[-overlap:] + "\n\n" + para if overlap else para
            else:
                buf = f"{buf}\n\n{para}" if buf else para
        if buf.strip():
            chunks.append((page, buf))
    return chunks
