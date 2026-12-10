from __future__ import annotations

from typing import Any, Literal

from pydantic import BaseModel, EmailStr, Field


class RegisterIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    display_name: str = Field(default="", max_length=120)
    invite_code: str | None = None
    teacher_code: str | None = None


class LoginIn(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshIn(BaseModel):
    refresh_token: str


class UserOut(BaseModel):
    id: str
    email: str
    display_name: str
    role: str


class TokenOut(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
    expires_in: int
    user: UserOut


class Change(BaseModel):
    id: str = Field(min_length=1, max_length=64)
    type: str = Field(min_length=1, max_length=64)
    data: dict[str, Any] = Field(default_factory=dict)
    updated_at: int
    created_at: int | None = None
    deleted: bool = False
    version: int = 1
    device_id: str = Field(default="", max_length=64)


class PushIn(BaseModel):
    changes: list[Change] = Field(max_length=500)


class PushOut(BaseModel):
    accepted: list[str]
    conflicts: list[Change]


class PullOut(BaseModel):
    changes: list[Change]
    cursor: str | None
    has_more: bool


class ChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=20000)


class ChatIn(BaseModel):
    messages: list[ChatMessage] = Field(min_length=1, max_length=40)
    use_documents: bool = True


class SourceOut(BaseModel):
    title: str
    snippet: str
    page: int | None = None


class ChatOut(BaseModel):
    answer: str
    grounded: bool
    provider: str
    sources: list[SourceOut]


class GenerateIn(BaseModel):
    kind: Literal["flashcards", "quiz", "study_plan", "summary", "concept_map", "material_list", "open_question"]
    topic: str | None = Field(default=None, max_length=500)
    text: str | None = Field(default=None, max_length=60000)
    extra: dict[str, Any] | None = None


class GroupIn(BaseModel):
    name: str = Field(min_length=2, max_length=120)
    description: str = Field(default="", max_length=500)


class JoinIn(BaseModel):
    code: str = Field(min_length=4, max_length=16)


class PostIn(BaseModel):
    text: str = Field(min_length=1, max_length=4000)
