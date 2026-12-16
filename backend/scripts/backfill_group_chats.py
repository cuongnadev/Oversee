"""Idempotent backfill script to create missing attached group chats for all existing Workspaces and Projects.

Usage (from backend/):
    uv run python scripts/backfill_group_chats.py
"""

from __future__ import annotations

import sys
from pathlib import Path

BACKEND_SRC = Path(__file__).resolve().parents[1] / "src"
if str(BACKEND_SRC) not in sys.path:
    sys.path.insert(0, str(BACKEND_SRC))

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.session import SessionLocal
from app.models.chat import ChatConversation, ChatParticipant
from app.models.project import Project
from app.models.workspace import Workspace
from app.services.chat import (
    ensure_project_group_chat,
    ensure_workspace_group_chat,
)


def backfill_group_chats(db: Session) -> dict[str, int]:
    """Ensure every active Workspace and Project has its attached group chat and synced participants."""
    before_convs = int(db.scalar(select(func.count(ChatConversation.id))) or 0)
    before_parts = int(db.scalar(select(func.count(ChatParticipant.id))) or 0)

    workspaces = list(
        db.scalars(
            select(Workspace).where(Workspace.deleted_at.is_(None))
        ).all()
    )
    for ws in workspaces:
        ensure_workspace_group_chat(db, ws, sync_all_members=True)

    projects = list(
        db.scalars(
            select(Project).where(Project.deleted_at.is_(None))
        ).all()
    )
    for proj in projects:
        ensure_project_group_chat(db, proj, sync_all_members=True)

    db.commit()

    after_convs = int(db.scalar(select(func.count(ChatConversation.id))) or 0)
    after_parts = int(db.scalar(select(func.count(ChatParticipant.id))) or 0)

    return {
        "workspaces_scanned": len(workspaces),
        "projects_scanned": len(projects),
        "conversations_created": after_convs - before_convs,
        "participants_created": after_parts - before_parts,
        "total_conversations": after_convs,
        "total_participants": after_parts,
    }


def main() -> None:
    with SessionLocal() as db:
        summary = backfill_group_chats(db)
    print(
        f"Backfill complete: scanned {summary['workspaces_scanned']} workspaces & "
        f"{summary['projects_scanned']} projects -> created "
        f"{summary['conversations_created']} group chats & "
        f"{summary['participants_created']} participants "
        f"(totals: {summary['total_conversations']} conversations, "
        f"{summary['total_participants']} participants)."
    )


if __name__ == "__main__":
    main()
