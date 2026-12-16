import pytest
from sqlalchemy.exc import IntegrityError

from app.core.config import Settings
from app.core.security import hash_password
from app.models import (
    ChatConversation,
    ChatConversationType,
    ChatMessage,
    ChatMessageAttachment,
    ChatMessageReference,
    ChatParticipant,
    ChatReferenceType,
    Document,
    Issue,
    NotificationType,
    Project,
    User,
    Workspace,
)


def test_chat_enums_and_cloudinary_settings(monkeypatch: pytest.MonkeyPatch) -> None:
    assert NotificationType.CHAT_MESSAGE.value == "chat_message"
    assert ChatConversationType.WORKSPACE_GROUP.value == "workspace_group"
    assert ChatConversationType.PROJECT_GROUP.value == "project_group"
    assert ChatConversationType.DIRECT.value == "direct"
    assert ChatReferenceType.ISSUE.value == "issue"
    assert ChatReferenceType.DOCUMENT.value == "document"

    monkeypatch.setenv("SECRET_KEY", "x" * 40)
    monkeypatch.setenv("CLOUDINARY_CLOUD_NAME", "demo-cloud")
    monkeypatch.setenv("CLOUDINARY_API_KEY", "123456")
    monkeypatch.setenv("CLOUDINARY_API_SECRET", "top-secret")
    monkeypatch.setenv("CLOUDINARY_UPLOAD_PRESET", "oversee_chat")

    cfg = Settings(_env_file=None)
    assert cfg.cloudinary_cloud_name == "demo-cloud"
    assert cfg.cloudinary_api_key == "123456"
    assert cfg.cloudinary_api_secret == "top-secret"
    assert cfg.cloudinary_upload_preset == "oversee_chat"
    assert cfg.cloudinary_configured is True


def test_chat_tables_persist_attachments_references_and_constraints(db_session) -> None:
    owner = User(
        email="chat_model_owner@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Chat Owner",
    )
    member = User(
        email="chat_model_member@example.com",
        hashed_password=hash_password("Password123!"),
        full_name="Chat Member",
    )
    db_session.add_all([owner, member])
    db_session.flush()

    ws = Workspace(name="Chat WS", slug="chat-model-ws", owner_id=owner.id)
    db_session.add(ws)
    db_session.flush()

    proj = Project(name="Chat Proj", key="CHT", workspace_id=ws.id)
    db_session.add(proj)
    db_session.flush()

    issue = Issue(
        project_id=proj.id,
        issue_number=1,
        title="Fix login bug",
        reporter_id=owner.id,
    )
    doc = Document(
        project_id=proj.id,
        title="Architecture RFC",
        content="Details here",
        author_id=owner.id,
    )
    db_session.add_all([issue, doc])
    db_session.flush()

    conv = ChatConversation(
        workspace_id=ws.id,
        project_id=proj.id,
        type=ChatConversationType.PROJECT_GROUP,
        name="Chat Proj",
        created_by=owner.id,
    )
    db_session.add(conv)
    db_session.flush()

    p_owner = ChatParticipant(conversation_id=conv.id, user_id=owner.id, can_send=True)
    p_member = ChatParticipant(
        conversation_id=conv.id, user_id=member.id, can_send=False
    )
    db_session.add_all([p_owner, p_member])
    db_session.flush()

    msg1 = ChatMessage(
        conversation_id=conv.id,
        sender_id=owner.id,
        content="Check this screenshot and RFC",
    )
    db_session.add(msg1)
    db_session.flush()

    att = ChatMessageAttachment(
        message_id=msg1.id,
        file_name="screen.png",
        url="https://res.cloudinary.com/demo/image/upload/v1/oversee/chat/screen.png",
        public_id="oversee/chat/screen",
        mime_type="image/png",
        file_size=1024,
        width=800,
        height=600,
    )
    ref_issue = ChatMessageReference(
        message_id=msg1.id,
        ref_type=ChatReferenceType.ISSUE,
        issue_id=issue.id,
        snapshot_key="CHT-1",
        snapshot_title="Fix login bug",
        quote_text="Login fails on retry",
    )
    ref_doc = ChatMessageReference(
        message_id=msg1.id,
        ref_type=ChatReferenceType.DOCUMENT,
        document_id=doc.id,
        snapshot_title="Architecture RFC",
    )
    msg2 = ChatMessage(
        conversation_id=conv.id,
        sender_id=owner.id,
        content="Following up",
        reply_to_message_id=msg1.id,
    )
    db_session.add_all([att, ref_issue, ref_doc, msg2])
    db_session.commit()

    assert p_member.can_send is False
    assert len(msg1.attachments) == 1
    assert len(msg1.references) == 2
    assert msg2.reply_to_message_id == msg1.id

    # Duplicate participant on same conversation violates unique constraint
    db_session.add(
        ChatParticipant(conversation_id=conv.id, user_id=owner.id, can_send=True)
    )
    with pytest.raises(IntegrityError):
        db_session.flush()
    db_session.rollback()
