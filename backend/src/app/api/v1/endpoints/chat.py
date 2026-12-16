import inspect
import logging
import uuid
from typing import Annotated

from fastapi import (
    APIRouter,
    Depends,
    File,
    Query,
    UploadFile,
    WebSocket,
    WebSocketDisconnect,
    status,
)
from sqlalchemy import select
from sqlalchemy.orm import Session
from starlette.concurrency import run_in_threadpool

from app.api.deps import get_current_user
from app.core.security import (
    TOKEN_TYPE_ACCESS,
    TokenExpiredError,
    TokenInvalidError,
    decode_token,
)
from app.db.session import SessionLocal, get_db
from app.models.user import User
from app.schemas.chat import (
    ChatAttachmentResponse,
    ChatConversationResponse,
    ChatMessageCreate,
    ChatMessagePageResponse,
    ChatMessageResponse,
    ChatParticipantPermissionUpdate,
    ChatParticipantResponse,
    CitableItemResponse,
    DirectConversationCreate,
)
from app.services.chat import (
    get_or_create_direct_conversation,
    list_conversation_messages,
    list_conversation_participants,
    list_workspace_conversations,
    mark_conversation_read,
    search_citable_entities,
    send_chat_message,
    update_participant_send_permission,
    verify_can_send_in_conversation,
)
from app.services.chat_realtime import chat_ws_manager
from app.services.cloudinary_upload import (
    MAX_CHAT_IMAGE_BYTES,
    upload_chat_image_to_cloudinary,
)

router = APIRouter()
logger = logging.getLogger(__name__)


def _verify_active_ws_user(websocket: WebSocket, user_id: uuid.UUID) -> bool:
    """Verify user exists and is active using a short-lived DB session released before WS loop."""
    override = websocket.app.dependency_overrides.get(get_db)
    if override is not None:
        result = override()
        if inspect.isgenerator(result):
            try:
                session = next(result)
                user = session.scalar(
                    select(User).where(
                        User.id == user_id,
                        User.deleted_at.is_(None),
                        User.is_active.is_(True),
                    )
                )
                return user is not None
            finally:
                result.close()
        user = result.scalar(
            select(User).where(
                User.id == user_id,
                User.deleted_at.is_(None),
                User.is_active.is_(True),
            )
        )
        return user is not None

    with SessionLocal() as session:
        user = session.scalar(
            select(User).where(
                User.id == user_id,
                User.deleted_at.is_(None),
                User.is_active.is_(True),
            )
        )
        return user is not None


@router.websocket("/ws")
async def chat_websocket_endpoint(
    websocket: WebSocket,
    token: str | None = Query(default=None),
) -> None:
    """Authenticate JWT with a short-lived DB check and stream realtime chat events."""
    raw_token = token
    if not raw_token:
        auth_header = websocket.headers.get("authorization", "")
        if auth_header.lower().startswith("bearer "):
            raw_token = auth_header[7:].strip()

    if not raw_token:
        await websocket.close(code=4401)
        return

    try:
        payload = decode_token(
            raw_token,
            expected_type=TOKEN_TYPE_ACCESS,
            check_revocation=True,
        )
        user_id = uuid.UUID(str(payload["sub"]))
    except (TokenExpiredError, TokenInvalidError, ValueError):
        await websocket.close(code=4401)
        return

    is_valid_user = await run_in_threadpool(_verify_active_ws_user, websocket, user_id)
    if not is_valid_user:
        await websocket.close(code=4401)
        return

    await chat_ws_manager.connect(user_id, websocket)
    try:
        while True:
            incoming = await websocket.receive_json()
            if isinstance(incoming, dict) and incoming.get("event") == "ping":
                await websocket.send_json({"event": "pong"})
    except WebSocketDisconnect:
        pass
    except RuntimeError as exc:
        logger.debug("WebSocket closed unexpectedly for user %s: %s", user_id, exc)
    finally:
        chat_ws_manager.disconnect(user_id, websocket)


@router.get(
    "/workspaces/{workspace_id}/conversations",
    response_model=list[ChatConversationResponse],
    status_code=status.HTTP_200_OK,
    summary="List chat conversations in a workspace",
)
def list_conversations_endpoint(
    workspace_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> list[ChatConversationResponse]:
    return list_workspace_conversations(db, workspace_id, current_user)


@router.post(
    "/workspaces/{workspace_id}/direct",
    response_model=ChatConversationResponse,
    status_code=status.HTTP_200_OK,
    summary="Get or create a 1-1 direct chat with a workspace member",
)
def create_direct_conversation_endpoint(
    workspace_id: uuid.UUID,
    data: DirectConversationCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> ChatConversationResponse:
    return get_or_create_direct_conversation(
        db, workspace_id, current_user, data.target_user_id
    )


@router.get(
    "/conversations/{conversation_id}/messages",
    response_model=ChatMessagePageResponse,
    status_code=status.HTTP_200_OK,
    summary="List paginated message history for a conversation",
)
def list_messages_endpoint(
    conversation_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    before_id: Annotated[uuid.UUID | None, Query()] = None,
) -> ChatMessagePageResponse:
    return list_conversation_messages(
        db, conversation_id, current_user, limit=limit, before_id=before_id
    )


@router.post(
    "/conversations/{conversation_id}/messages",
    response_model=ChatMessageResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Send a chat message (text, Cloudinary images, Issue/Document citations)",
)
async def send_message_endpoint(
    conversation_id: uuid.UUID,
    data: ChatMessageCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> ChatMessageResponse:
    message, recipient_ids = send_chat_message(db, conversation_id, current_user, data)
    await chat_ws_manager.broadcast_to_users(
        recipient_ids,
        {
            "event": "chat.message_created",
            "conversation_id": str(conversation_id),
            "message": message.model_dump(mode="json"),
        },
    )
    return message


@router.post(
    "/conversations/{conversation_id}/read",
    status_code=status.HTTP_200_OK,
    summary="Mark a conversation as read for the current user",
)
async def mark_read_endpoint(
    conversation_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> dict[str, str]:
    read_at = mark_conversation_read(db, conversation_id, current_user)
    await chat_ws_manager.broadcast_to_users(
        [current_user.id],
        {
            "event": "chat.read_receipt",
            "conversation_id": str(conversation_id),
            "user_id": str(current_user.id),
            "read_at": read_at.isoformat(),
        },
    )
    return {"status": "ok", "read_at": read_at.isoformat()}


@router.get(
    "/conversations/{conversation_id}/participants",
    response_model=list[ChatParticipantResponse],
    status_code=status.HTTP_200_OK,
    summary="List participants and send permissions for a conversation",
)
def list_participants_endpoint(
    conversation_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> list[ChatParticipantResponse]:
    return list_conversation_participants(db, conversation_id, current_user)


@router.patch(
    "/conversations/{conversation_id}/participants/{user_id}",
    response_model=ChatParticipantResponse,
    status_code=status.HTTP_200_OK,
    summary="Grant or revoke send permission for a group chat participant (Owner/Leader only)",
)
async def update_participant_permission_endpoint(
    conversation_id: uuid.UUID,
    user_id: uuid.UUID,
    data: ChatParticipantPermissionUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> ChatParticipantResponse:
    participant, recipient_ids = update_participant_send_permission(
        db,
        conversation_id,
        current_user,
        user_id,
        can_send=data.can_send,
    )
    await chat_ws_manager.broadcast_to_users(
        recipient_ids,
        {
            "event": "chat.participant_updated",
            "conversation_id": str(conversation_id),
            "participant": participant.model_dump(mode="json"),
        },
    )
    return participant


@router.post(
    "/conversations/{conversation_id}/images",
    response_model=ChatAttachmentResponse,
    status_code=status.HTTP_200_OK,
    summary="Upload an image-only attachment to Cloudinary for a chat conversation",
)
async def upload_chat_image_endpoint(
    conversation_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    file: Annotated[UploadFile, File(...)],
) -> ChatAttachmentResponse:
    verify_can_send_in_conversation(db, conversation_id, current_user)
    raw_bytes = await file.read(MAX_CHAT_IMAGE_BYTES + 1)
    uploaded = await run_in_threadpool(
        upload_chat_image_to_cloudinary,
        file_bytes=raw_bytes,
        file_name=file.filename or "image.png",
        content_type=file.content_type,
    )
    return ChatAttachmentResponse(
        file_name=uploaded.file_name,
        url=uploaded.url,
        public_id=uploaded.public_id,
        mime_type=uploaded.mime_type,
        file_size=uploaded.file_size,
        width=uploaded.width,
        height=uploaded.height,
    )


@router.get(
    "/workspaces/{workspace_id}/citable",
    response_model=list[CitableItemResponse],
    status_code=status.HTTP_200_OK,
    summary="Search accessible Issues and Documents to cite in chat",
)
def search_citable_endpoint(
    workspace_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
    project_id: Annotated[uuid.UUID | None, Query()] = None,
    q: Annotated[str | None, Query()] = None,
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
) -> list[CitableItemResponse]:
    return search_citable_entities(
        db,
        workspace_id,
        current_user,
        project_id=project_id,
        query=q,
        limit=limit,
    )
