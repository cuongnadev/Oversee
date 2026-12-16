import enum


class RoleType(str, enum.Enum):
    """Member roles for Workspaces and Projects."""

    OWNER = "owner"
    ADMIN = "admin"
    MEMBER = "member"
    VIEWER = "viewer"


class Permission(str, enum.Enum):
    """Granular permissions governing operations across Oversee entities."""

    # Workspace permissions
    WORKSPACE_READ = "workspace:read"
    WORKSPACE_UPDATE = "workspace:update"
    WORKSPACE_DELETE = "workspace:delete"
    WORKSPACE_MANAGE_MEMBERS = "workspace:manage_members"

    # Project permissions
    PROJECT_CREATE = "project:create"
    PROJECT_READ = "project:read"
    PROJECT_UPDATE = "project:update"
    PROJECT_DELETE = "project:delete"
    PROJECT_MANAGE_MEMBERS = "project:manage_members"

    # Sprint permissions
    SPRINT_CREATE = "sprint:create"
    SPRINT_READ = "sprint:read"
    SPRINT_UPDATE = "sprint:update"
    SPRINT_DELETE = "sprint:delete"

    # Issue permissions
    ISSUE_CREATE = "issue:create"
    ISSUE_READ = "issue:read"
    ISSUE_UPDATE = "issue:update"
    ISSUE_DELETE = "issue:delete"
    ISSUE_COMMENT = "issue:comment"

    # Document permissions
    DOCUMENT_CREATE = "document:create"
    DOCUMENT_READ = "document:read"
    DOCUMENT_UPDATE = "document:update"
    DOCUMENT_DELETE = "document:delete"


class IssueType(str, enum.Enum):
    """Categorization types for Issues."""

    EPIC = "epic"
    STORY = "story"
    TASK = "task"
    BUG = "bug"
    SUBTASK = "subtask"


class IssueStatus(str, enum.Enum):
    """Workflow progress states for Issues."""

    BACKLOG = "backlog"
    TODO = "todo"
    IN_PROGRESS = "in_progress"
    IN_REVIEW = "in_review"
    DONE = "done"
    CANCELED = "canceled"


class IssuePriority(str, enum.Enum):
    """Priority levels for Issues."""

    LOWEST = "lowest"
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    URGENT = "urgent"


class SprintStatus(str, enum.Enum):
    """Lifecycle states for Sprints."""

    PLANNED = "planned"
    ACTIVE = "active"
    COMPLETED = "completed"
    CLOSED = "closed"


class IssueLinkType(str, enum.Enum):
    """Relation types for Issue links (internal issue-to-issue or external URL)."""

    RELATES_TO = "relates_to"
    BLOCKS = "blocks"
    BLOCKED_BY = "blocked_by"
    DUPLICATES = "duplicates"
    EXTERNAL = "external"


class NotificationType(str, enum.Enum):
    """Notification event categories for Inbox & Bell popover."""

    ASSIGNED = "assigned"
    MENTIONED = "mentioned"
    COMMENTED = "commented"
    STATUS_CHANGED = "status_changed"
    SPRINT_CHANGED = "sprint_changed"
    CHAT_MESSAGE = "chat_message"


class ChatConversationType(str, enum.Enum):
    """Conversation scope for in-app realtime chat."""

    WORKSPACE_GROUP = "workspace_group"
    PROJECT_GROUP = "project_group"
    DIRECT = "direct"


class ChatReferenceType(str, enum.Enum):
    """Entity type cited/quoted inside a chat message."""

    ISSUE = "issue"
    DOCUMENT = "document"


class InitiativeStatus(str, enum.Enum):
    """Lifecycle states for strategic Initiatives."""

    PLANNED = "planned"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    ON_HOLD = "on_hold"
    CANCELED = "canceled"


class MilestoneStatus(str, enum.Enum):
    """Lifecycle states for Roadmap Milestones."""

    PLANNED = "planned"
    REACHED = "reached"
    MISSED = "missed"
