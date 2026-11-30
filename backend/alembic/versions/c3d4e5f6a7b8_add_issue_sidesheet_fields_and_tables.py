"""add issue sidesheet fields and tables

Revision ID: c3d4e5f6a7b8
Revises: b2c3d4e5f6a7
Create Date: 2026-11-30 09:15:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "c3d4e5f6a7b8"
down_revision: str | Sequence[str] | None = "b2c3d4e5f6a7"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Upgrade schema with issue label and sidesheet collaboration tables."""
    op.add_column(
        "issues",
        sa.Column(
            "label",
            sa.String(length=50),
            nullable=True,
            comment="Single category label for issue (e.g. Frontend, Backend, Design)",
        ),
    )
    op.create_index("ix_issues_label", "issues", ["label"], unique=False)

    op.create_table(
        "issue_comments",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("issue_id", sa.Uuid(), nullable=False),
        sa.Column("author_id", sa.Uuid(), nullable=False),
        sa.Column("body", sa.Text(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["author_id"],
            ["users.id"],
            name="fk_issue_comments_author_id_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["issue_id"],
            ["issues.id"],
            name="fk_issue_comments_issue_id_issues",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_issue_comments"),
    )
    op.create_index("ix_issue_comments_issue_id", "issue_comments", ["issue_id"])
    op.create_index("ix_issue_comments_author_id", "issue_comments", ["author_id"])

    op.create_table(
        "issue_watchers",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("issue_id", sa.Uuid(), nullable=False),
        sa.Column("user_id", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["issue_id"],
            ["issues.id"],
            name="fk_issue_watchers_issue_id_issues",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_issue_watchers_user_id_users",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_issue_watchers"),
        sa.UniqueConstraint(
            "issue_id", "user_id", name="uq_issue_watchers_issue_user"
        ),
    )
    op.create_index("ix_issue_watchers_issue_id", "issue_watchers", ["issue_id"])
    op.create_index("ix_issue_watchers_user_id", "issue_watchers", ["user_id"])

    op.create_table(
        "issue_links",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("issue_id", sa.Uuid(), nullable=False),
        sa.Column("target_issue_id", sa.Uuid(), nullable=True),
        sa.Column("link_type", sa.String(length=30), nullable=False),
        sa.Column("url", sa.String(length=2048), nullable=True),
        sa.Column("title", sa.String(length=255), nullable=True),
        sa.Column("created_by", sa.Uuid(), nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["created_by"],
            ["users.id"],
            name="fk_issue_links_created_by_users",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["issue_id"],
            ["issues.id"],
            name="fk_issue_links_issue_id_issues",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["target_issue_id"],
            ["issues.id"],
            name="fk_issue_links_target_issue_id_issues",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_issue_links"),
    )
    op.create_index("ix_issue_links_issue_id", "issue_links", ["issue_id"])
    op.create_index(
        "ix_issue_links_target_issue_id", "issue_links", ["target_issue_id"]
    )
    op.create_index("ix_issue_links_created_by", "issue_links", ["created_by"])

    op.create_table(
        "issue_attachments",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("issue_id", sa.Uuid(), nullable=False),
        sa.Column("uploaded_by", sa.Uuid(), nullable=False),
        sa.Column("file_name", sa.String(length=255), nullable=False),
        sa.Column("file_url", sa.String(length=2048), nullable=False),
        sa.Column("mime_type", sa.String(length=120), nullable=True),
        sa.Column("file_size", sa.Integer(), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.text("(CURRENT_TIMESTAMP)"),
            nullable=False,
        ),
        sa.ForeignKeyConstraint(
            ["issue_id"],
            ["issues.id"],
            name="fk_issue_attachments_issue_id_issues",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["uploaded_by"],
            ["users.id"],
            name="fk_issue_attachments_uploaded_by_users",
            ondelete="RESTRICT",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_issue_attachments"),
    )
    op.create_index("ix_issue_attachments_issue_id", "issue_attachments", ["issue_id"])
    op.create_index(
        "ix_issue_attachments_uploaded_by", "issue_attachments", ["uploaded_by"]
    )


def downgrade() -> None:
    """Downgrade schema by removing sidesheet tables and issue label column."""
    op.drop_index("ix_issue_attachments_uploaded_by", table_name="issue_attachments")
    op.drop_index("ix_issue_attachments_issue_id", table_name="issue_attachments")
    op.drop_table("issue_attachments")

    op.drop_index("ix_issue_links_created_by", table_name="issue_links")
    op.drop_index("ix_issue_links_target_issue_id", table_name="issue_links")
    op.drop_index("ix_issue_links_issue_id", table_name="issue_links")
    op.drop_table("issue_links")

    op.drop_index("ix_issue_watchers_user_id", table_name="issue_watchers")
    op.drop_index("ix_issue_watchers_issue_id", table_name="issue_watchers")
    op.drop_table("issue_watchers")

    op.drop_index("ix_issue_comments_author_id", table_name="issue_comments")
    op.drop_index("ix_issue_comments_issue_id", table_name="issue_comments")
    op.drop_table("issue_comments")

    op.drop_index("ix_issues_label", table_name="issues")
    op.drop_column("issues", "label")
