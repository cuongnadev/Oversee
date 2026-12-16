"""add initiatives, milestones, and issues.initiative_id

Revision ID: e5f6a7b8c9d0
Revises: d4e5f6a7b8c9
Create Date: 2026-12-07 16:05:00.000000

"""

from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

# revision identifiers, used by Alembic.
revision: str = "e5f6a7b8c9d0"
down_revision: str | Sequence[str] | None = "d4e5f6a7b8c9"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    """Create initiatives and milestones tables and link issues.initiative_id."""
    op.create_table(
        "initiatives",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("project_id", sa.Uuid(), nullable=False),
        sa.Column("owner_id", sa.Uuid(), nullable=True),
        sa.Column("name", sa.String(length=200), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("status", sa.String(length=50), server_default="planned", nullable=False),
        sa.Column("color", sa.String(length=20), nullable=True),
        sa.Column("start_date", sa.DateTime(timezone=True), nullable=True),
        sa.Column("target_date", sa.DateTime(timezone=True), nullable=True),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["project_id"],
            ["projects.id"],
            name="fk_initiatives_project_id_projects",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["owner_id"],
            ["users.id"],
            name="fk_initiatives_owner_id_users",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_initiatives"),
    )
    op.create_index("ix_initiatives_project_id", "initiatives", ["project_id"])
    op.create_index("ix_initiatives_owner_id", "initiatives", ["owner_id"])
    op.create_index("ix_initiatives_status", "initiatives", ["status"])

    with op.batch_alter_table("issues") as batch_op:
        batch_op.add_column(
            sa.Column(
                "initiative_id",
                sa.Uuid(),
                nullable=True,
                comment="Optional strategic initiative linking an Epic",
            )
        )
        batch_op.create_foreign_key(
            "fk_issues_initiative_id_initiatives",
            "initiatives",
            ["initiative_id"],
            ["id"],
            ondelete="SET NULL",
        )
        batch_op.create_index("ix_issues_initiative_id", ["initiative_id"], unique=False)

    op.create_table(
        "milestones",
        sa.Column("id", sa.Uuid(), nullable=False),
        sa.Column("project_id", sa.Uuid(), nullable=False),
        sa.Column("epic_id", sa.Uuid(), nullable=True),
        sa.Column("name", sa.String(length=200), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("target_date", sa.DateTime(timezone=True), nullable=False),
        sa.Column("status", sa.String(length=50), server_default="planned", nullable=False),
        sa.Column(
            "created_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column(
            "updated_at",
            sa.DateTime(timezone=True),
            server_default=sa.func.now(),
            nullable=False,
        ),
        sa.Column("deleted_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["project_id"],
            ["projects.id"],
            name="fk_milestones_project_id_projects",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["epic_id"],
            ["issues.id"],
            name="fk_milestones_epic_id_issues",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id", name="pk_milestones"),
    )
    op.create_index("ix_milestones_project_id", "milestones", ["project_id"])
    op.create_index("ix_milestones_epic_id", "milestones", ["epic_id"])
    op.create_index("ix_milestones_target_date", "milestones", ["target_date"])
    op.create_index("ix_milestones_status", "milestones", ["status"])


def downgrade() -> None:
    """Drop milestones, remove issues.initiative_id, and drop initiatives."""
    op.drop_index("ix_milestones_status", table_name="milestones")
    op.drop_index("ix_milestones_target_date", table_name="milestones")
    op.drop_index("ix_milestones_epic_id", table_name="milestones")
    op.drop_index("ix_milestones_project_id", table_name="milestones")
    op.drop_table("milestones")

    with op.batch_alter_table("issues") as batch_op:
        batch_op.drop_index("ix_issues_initiative_id")
        batch_op.drop_constraint(
            "fk_issues_initiative_id_initiatives", type_="foreignkey"
        )
        batch_op.drop_column("initiative_id")

    op.drop_index("ix_initiatives_status", table_name="initiatives")
    op.drop_index("ix_initiatives_owner_id", table_name="initiatives")
    op.drop_index("ix_initiatives_project_id", table_name="initiatives")
    op.drop_table("initiatives")
