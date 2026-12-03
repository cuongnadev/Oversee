import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user, require_project_permission
from app.db.session import get_db
from app.models.enums import Permission
from app.models.membership import ProjectMember
from app.models.user import User
from app.schemas.ai import (
    AiBacklogAuditRequest,
    AiBacklogAuditResponse,
    AiChatRequest,
    AiChatResponse,
    AiStatusResponse,
    AiTriageRequest,
    AiTriageResponse,
)
from app.services.ai import (
    get_ai_status,
    run_ai_backlog_audit,
    run_ai_chat,
    run_ai_triage,
)

router = APIRouter()


@router.get(
    "/{project_id}/ai/status",
    response_model=AiStatusResponse,
    status_code=status.HTTP_200_OK,
    summary="Get AI Assistant provider status and project health metrics",
)
def get_project_ai_status_endpoint(
    project_id: uuid.UUID,
    _member: Annotated[
        ProjectMember, Depends(require_project_permission(Permission.PROJECT_READ))
    ],
    _current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AiStatusResponse:
    return get_ai_status(db=db, project_id=project_id)


@router.post(
    "/{project_id}/ai/chat",
    response_model=AiChatResponse,
    status_code=status.HTTP_200_OK,
    summary="Chat with project-aware Sprint & Risk Copilot",
)
def project_ai_chat_endpoint(
    project_id: uuid.UUID,
    data: AiChatRequest,
    _member: Annotated[
        ProjectMember, Depends(require_project_permission(Permission.PROJECT_READ))
    ],
    _current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AiChatResponse:
    return run_ai_chat(db=db, project_id=project_id, data=data)


@router.post(
    "/{project_id}/ai/triage",
    response_model=AiTriageResponse,
    status_code=status.HTTP_200_OK,
    summary="Convert natural-language notes into structured issue proposals",
)
def project_ai_triage_endpoint(
    project_id: uuid.UUID,
    data: AiTriageRequest,
    _member: Annotated[
        ProjectMember, Depends(require_project_permission(Permission.PROJECT_READ))
    ],
    _current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AiTriageResponse:
    return run_ai_triage(db=db, project_id=project_id, data=data)


@router.post(
    "/{project_id}/ai/backlog-audit",
    response_model=AiBacklogAuditResponse,
    status_code=status.HTTP_200_OK,
    summary="Audit open issues for missing descriptions, AC, estimates, or labels",
)
def project_ai_backlog_audit_endpoint(
    project_id: uuid.UUID,
    data: AiBacklogAuditRequest,
    _member: Annotated[
        ProjectMember, Depends(require_project_permission(Permission.PROJECT_READ))
    ],
    _current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> AiBacklogAuditResponse:
    return run_ai_backlog_audit(db=db, project_id=project_id, data=data)
