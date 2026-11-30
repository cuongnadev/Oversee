import subprocess
import sys
from pathlib import Path

import pytest
from sqlalchemy import create_engine, inspect
from sqlalchemy.exc import IntegrityError

from app.core.security import hash_password
from app.models import (
    Issue,
    IssueAttachment,
    IssueComment,
    IssueLink,
    IssueLinkType,
    IssueWatcher,
    Project,
    User,
    Workspace,
)

BACKEND_DIR = Path(__file__).resolve().parent.parent


def _seed_issue(db_session):
    owner = User(
        email="sidesheet_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Sidesheet Owner",
    )
    other = User(
        email="sidesheet_other@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Other Member",
    )
    db_session.add_all([owner, other])
    db_session.flush()

    ws = Workspace(name="SideSheet WS", slug="sidesheet-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()

    proj = Project(name="SideSheet Proj", key="SSP", workspace_id=ws.id)
    db_session.add(proj)
    db_session.flush()

    issue1 = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Primary Issue",
        label="Frontend",
        reporter_id=owner.id,
    )
    issue2 = Issue(
        project_id=proj.id,
        issue_number=2,
        title="Linked Target Issue",
        reporter_id=owner.id,
    )
    db_session.add_all([issue1, issue2])
    db_session.commit()
    return owner, other, proj, issue1, issue2


def test_issue_label_and_extra_tables_persist(db_session):
    owner, other, _proj, issue1, issue2 = _seed_issue(db_session)

    assert issue1.label == "Frontend"

    comment = IssueComment(
        issue_id=issue1.id,
        author_id=owner.id,
        body="First discussion comment",
    )
    watcher = IssueWatcher(issue_id=issue1.id, user_id=owner.id)
    internal_link = IssueLink(
        issue_id=issue1.id,
        target_issue_id=issue2.id,
        link_type=IssueLinkType.BLOCKS,
        created_by=owner.id,
    )
    external_link = IssueLink(
        issue_id=issue1.id,
        link_type=IssueLinkType.EXTERNAL,
        url="https://example.com/spec",
        title="Spec Doc",
        created_by=owner.id,
    )
    attachment = IssueAttachment(
        issue_id=issue1.id,
        uploaded_by=owner.id,
        file_name="mockup.png",
        file_url="https://cdn.example.com/mockup.png",
        mime_type="image/png",
        file_size=4096,
    )

    db_session.add_all([comment, watcher, internal_link, external_link, attachment])
    db_session.commit()

    db_session.refresh(issue1)
    assert len(issue1.comments) == 1
    assert issue1.comments[0].body == "First discussion comment"
    assert len(issue1.watchers) == 1
    assert issue1.watchers[0].user_id == owner.id
    assert len(issue1.links) == 2
    assert len(issue1.attachments) == 1
    assert issue1.attachments[0].file_name == "mockup.png"

    # Unique constraint on (issue_id, user_id) for watchers
    dup_watcher = IssueWatcher(issue_id=issue1.id, user_id=owner.id)
    with pytest.raises(IntegrityError):
        with db_session.begin_nested():
            db_session.add(dup_watcher)
            db_session.flush()

    # Different user can watch the same issue
    second_watcher = IssueWatcher(issue_id=issue1.id, user_id=other.id)
    db_session.add(second_watcher)
    db_session.commit()


def test_alembic_sidesheet_migration_upgrade_and_downgrade(tmp_path):
    db_file = tmp_path / "alembic_sidesheet.sqlite3"
    db_url = f"sqlite:///{db_file.as_posix()}"

    alembic_exe = Path(sys.executable).parent / "alembic.exe"
    if not alembic_exe.exists():
        alembic_exe = Path(sys.executable).parent / "alembic"

    def run_alembic(*args: str):
        result = subprocess.run(
            [str(alembic_exe), "-x", f"url={db_url}", *args],
            cwd=BACKEND_DIR,
            capture_output=True,
            text=True,
            check=False,
        )
        assert result.returncode == 0, f"alembic {args} failed:\n{result.stdout}\n{result.stderr}"

    run_alembic("upgrade", "head")

    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert {"issue_comments", "issue_watchers", "issue_links", "issue_attachments"} <= tables
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "label" in issue_cols
    finally:
        engine.dispose()

    run_alembic("downgrade", "b2c3d4e5f6a7")

    engine = create_engine(db_url)
    try:
        insp = inspect(engine)
        tables = set(insp.get_table_names())
        assert not ({"issue_comments", "issue_watchers", "issue_links", "issue_attachments"} & tables)
        issue_cols = {c["name"] for c in insp.get_columns("issues")}
        assert "label" not in issue_cols
    finally:
        engine.dispose()

    run_alembic("upgrade", "head")
