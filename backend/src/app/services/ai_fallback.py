import re
import uuid

from app.models.enums import IssuePriority, IssueStatus
from app.models.issue import Issue
from app.schemas.ai import (
    AiBacklogAuditSuggestion,
    AiIssueProposal,
    AiLocale,
    TriageIssueType,
)
from app.services.ai_context import ProjectAiContext

_BULLET_PREFIX_RE = re.compile(r"^\s*(?:[-*•]+|\d+[.)])\s*")
_AC_MARKER_RE = re.compile(r"(acceptance criteria|tiêu chí nghiệm thu|-\s*\[\s*[xX ]?\s*\])", re.IGNORECASE)


def detect_issue_gaps(issue: Issue) -> list[str]:
    """Identify objective quality gaps on an open issue."""
    gaps: list[str] = []
    desc = (issue.description or "").strip()
    if len(desc) < 30:
        gaps.append("missing_description")
    if not _AC_MARKER_RE.search(desc):
        gaps.append("missing_acceptance_criteria")
    if issue.estimate is None:
        gaps.append("missing_estimate")
    if not (issue.label or "").strip():
        gaps.append("missing_label")
    return gaps


def _infer_label_from_text(text: str) -> str:
    lower = text.lower()
    if any(k in lower for k in ("ui", "ux", "screen", "flutter", "css", "button", "drawer", "keyboard", "frontend", "mobile")):
        return "Frontend"
    if any(k in lower for k in ("api", "db", "sql", "auth", "token", "endpoint", "backend", "migration", "server")):
        return "Backend"
    if any(k in lower for k in ("test", "qa", "ci", "pipeline", "deploy", "docker")):
        return "DevOps"
    if any(k in lower for k in ("doc", "readme", "guide", "spec")):
        return "Docs"
    return "General"


def _infer_estimate_from_text(text: str, issue_type: str) -> float:
    lower = text.lower()
    if issue_type == "epic":
        return 8.0
    if any(k in lower for k in ("refactor", "migrate", "architecture", "redesign", "integration")):
        return 5.0
    if any(k in lower for k in ("fix", "typo", "tooltip", "label", "badge", "color")):
        return 2.0
    return 3.0


def build_ac_block(title: str, locale: AiLocale) -> str:
    if locale == "vi":
        return (
            "## Tiêu chí nghiệm thu\n"
            f"- [ ] Hành vi cho \"{title}\" hoạt động đúng như mô tả\n"
            "- [ ] Đã kiểm tra các trường hợp biên và quyền truy cập\n"
            "- [ ] Đã bổ sung hoặc cập nhật test tự động liên quan"
        )
    return (
        "## Acceptance Criteria\n"
        f"- [ ] Core behavior for \"{title}\" works as expected\n"
        "- [ ] Edge cases and role permissions are handled gracefully\n"
        "- [ ] Automated tests cover the change"
    )


def deterministic_chat_reply(
    ctx: ProjectAiContext,
    message: str,
    locale: AiLocale = "en",
) -> str:
    """Generate a live, DB-grounded Markdown answer without calling an external LLM."""
    lower = message.lower()
    is_vi = locale == "vi"

    if any(k in lower for k in ("standup", "activity", "yesterday", "today", "hôm nay", "hoạt động")):
        return _format_standup(ctx, is_vi)
    if any(k in lower for k in ("workload", "overload", "assignee", "capacity", "khối lượng", "phân bổ")):
        return _format_workload(ctx, is_vi)
    if any(k in lower for k in ("doc", "spec", "rfc", "tài liệu")):
        return _format_documents(ctx, is_vi)
    if any(k in lower for k in ("risk", "blocker", "stale", "stuck", "rủi ro", "tắc", "trễ")):
        return _format_sprint_risk(ctx, is_vi)
    return _format_project_overview(ctx, is_vi)


def _format_sprint_risk(ctx: ProjectAiContext, is_vi: bool) -> str:
    sprint_name = ctx.active_sprint.name if ctx.active_sprint else ("Chưa có" if is_vi else "None")
    lines = [
        f"### {'Phân tích rủi ro Sprint' if is_vi else 'Sprint Risk Summary'} — {sprint_name}",
        "",
        f"- **{'Issue đang mở' if is_vi else 'Open issues'}:** {len(ctx.open_issues)}",
        f"- **{'Ưu tiên Urgent/High chưa xong' if is_vi else 'Urgent/High blockers'}:** {len(ctx.blocker_issues)}",
        f"- **{'Tồn đọng In Progress ≥ 3 ngày' if is_vi else 'Stale In Progress (≥ 3 days)'}:** {len(ctx.stale_issues)}",
        f"- **{'Backlog chưa ước lượng' if is_vi else 'Unestimated backlog items'}:** {len(ctx.unestimated_backlog_issues)}",
    ]
    if ctx.blocker_issues:
        lines.append("")
        lines.append(f"#### {'Các blocker cần ưu tiên' if is_vi else 'Top Blockers'}")
        for issue in ctx.blocker_issues[:6]:
            assignee = issue.assignee.full_name if issue.assignee else ("Chưa giao" if is_vi else "Unassigned")
            lines.append(
                f"- **{ctx.issue_key(issue)}** (`{issue.priority.value}` · `{issue.status.value}`): "
                f"{issue.title} — *{assignee}*"
            )
    if ctx.stale_issues:
        lines.append("")
        lines.append(f"#### {'Công việc đang bị kẹt' if is_vi else 'Stale In-Progress Tasks'}")
        for issue in ctx.stale_issues[:5]:
            lines.append(f"- **{ctx.issue_key(issue)}**: {issue.title}")
    if ctx.blocking_links:
        lines.append("")
        lines.append(f"#### {'Liên kết phụ thuộc chặn' if is_vi else 'Blocking Dependencies'}")
        for link in ctx.blocking_links[:5]:
            if link.issue and link.target_issue:
                lines.append(
                    f"- **{ctx.issue_key(link.issue)}** `{link.link_type.value}` **{ctx.issue_key(link.target_issue)}**"
                )
    return "\n".join(lines)


def _format_standup(ctx: ProjectAiContext, is_vi: bool) -> str:
    sprint_name = ctx.active_sprint.name if ctx.active_sprint else ctx.project.name
    in_progress = [i for i in ctx.open_issues if i.status == IssueStatus.IN_PROGRESS]
    in_review = [i for i in ctx.open_issues if i.status == IssueStatus.IN_REVIEW]
    lines = [
        f"### {'Bản nháp Standup' if is_vi else 'Daily Standup Draft'} — {sprint_name}",
        "",
        f"#### {'Hoạt động gần đây' if is_vi else 'Recent Updates'}",
    ]
    if ctx.recent_activities:
        for act in ctx.recent_activities[:6]:
            actor = act.actor.full_name if act.actor else "System"
            ref = f"**{ctx.project.key}-{act.issue.issue_number}**" if act.issue else str(act.issue_id)
            lines.append(f"- {actor}: `{act.action}` on {ref} (`{act.old_value or '-'}` → `{act.new_value or '-'}`)")
    else:
        lines.append("- " + ("Chưa có hoạt động nào được ghi nhận gần đây." if is_vi else "No recent activity logged yet."))

    lines.append("")
    lines.append(f"#### {'Đang thực hiện / Review' if is_vi else 'In Progress & In Review'}")
    active_items = (in_progress + in_review)[:8]
    if active_items:
        for issue in active_items:
            assignee = issue.assignee.full_name if issue.assignee else ("Chưa giao" if is_vi else "Unassigned")
            lines.append(f"- **{ctx.issue_key(issue)}** (`{issue.status.value}`): {issue.title} — *{assignee}*")
    else:
        lines.append("- " + ("Không có task nào đang thực hiện." if is_vi else "No tasks currently in progress."))

    if ctx.blocker_issues:
        lines.append("")
        lines.append(f"#### {'Điểm nghẽn cần hỗ trợ' if is_vi else 'Blockers & Attention Needed'}")
        for issue in ctx.blocker_issues[:4]:
            lines.append(f"- **{ctx.issue_key(issue)}** (`{issue.priority.value}`): {issue.title}")
    return "\n".join(lines)


def _format_workload(ctx: ProjectAiContext, is_vi: bool) -> str:
    lines = [
        f"### {'Phân bổ khối lượng công việc' if is_vi else 'Team Workload Balance'} — {ctx.project.name}",
        "",
        "| " + ("Thành viên | Issue mở | Điểm (SP)" if is_vi else "Member | Open Issues | Story Points") + " |",
        "| --- | ---: | ---: |",
    ]
    for w in ctx.workloads:
        lines.append(f"| {w.name} | {w.open_issues} | {w.total_points:.1f} |")
    if not ctx.workloads:
        lines.append("| — | 0 | 0.0 |")

    unassigned = next((w for w in ctx.workloads if w.user_id is None), None)
    if unassigned and unassigned.open_issues > 0:
        lines.append("")
        lines.append(
            f"> {'Lưu ý' if is_vi else 'Note'}: {unassigned.open_issues} "
            + ("issue đang mở chưa có người phụ trách." if is_vi else "open issue(s) are currently unassigned.")
        )
    return "\n".join(lines)


def _format_documents(ctx: ProjectAiContext, is_vi: bool) -> str:
    lines = [
        f"### {'Tóm tắt tài liệu dự án' if is_vi else 'Project Documents Summary'} — {ctx.project.name}",
        "",
    ]
    if not ctx.documents:
        lines.append(
            "Chưa có tài liệu nào trong dự án này."
            if is_vi
            else "No project documents have been created yet."
        )
        return "\n".join(lines)
    for doc in ctx.documents[:8]:
        snippet = (doc.content or "").strip().replace("\n", " ")[:180]
        lines.append(f"- **{doc.title}**: {snippet or ('(Trống)' if is_vi else '(Empty)')}")
    return "\n".join(lines)


def _format_project_overview(ctx: ProjectAiContext, is_vi: bool) -> str:
    header = _format_sprint_risk(ctx, is_vi)
    extra = [
        "",
        f"#### {'Tải công việc hiện tại' if is_vi else 'Current Workload Snapshot'}",
    ]
    for w in ctx.workloads[:5]:
        extra.append(f"- **{w.name}**: {w.open_issues} open ({w.total_points:.1f} SP)")
    return header + "\n" + "\n".join(extra)


def deterministic_triage(
    raw_text: str,
    sprint_id: uuid.UUID | None,
    locale: AiLocale = "en",
) -> tuple[str, list[AiIssueProposal]]:
    """Parse bulleted/line-separated notes into structured top-level issue proposals."""
    raw_lines = [line.strip() for line in raw_text.splitlines() if line.strip()]
    if len(raw_lines) == 1 and ". " in raw_lines[0]:
        raw_lines = [part.strip() for part in raw_lines[0].split(". ") if len(part.strip()) >= 4]

    proposals: list[AiIssueProposal] = []
    for raw_line in raw_lines[:8]:
        cleaned = _BULLET_PREFIX_RE.sub("", raw_line).strip()
        if len(cleaned) < 3:
            continue
        lower = cleaned.lower()
        issue_type: TriageIssueType = "task"
        if any(k in lower for k in ("bug", "fix", "crash", "error", "broken", "lỗi", "sửa")):
            issue_type = "bug"
        elif any(k in lower for k in ("as a ", "user can", "allow user", "feature", "tính năng")):
            issue_type = "story"
        elif any(k in lower for k in ("epic:", "initiative", "phase ")):
            issue_type = "epic"

        priority = IssuePriority.MEDIUM
        if any(k in lower for k in ("urgent", "critical", "p0", "blocker", "asap", "khẩn")):
            priority = IssuePriority.URGENT
        elif any(k in lower for k in ("high", "important", "p1", "quan trọng", "ưu tiên")):
            priority = IssuePriority.HIGH
        elif any(k in lower for k in ("minor", "nice to have", "low", "nhỏ")):
            priority = IssuePriority.LOW

        title = cleaned[:255]
        label = _infer_label_from_text(cleaned)
        estimate = _infer_estimate_from_text(cleaned, issue_type)
        description = (
            f"{cleaned}\n\n{build_ac_block(title, locale)}"
        )
        rationale = (
            "Được tách tự động từ ghi chú đầu vào (chế độ phân tích nội bộ)."
            if locale == "vi"
            else "Parsed from input notes using deterministic triage fallback."
        )
        proposals.append(
            AiIssueProposal(
                title=title,
                description=description,
                type=issue_type,
                priority=priority,
                label=label,
                estimate=estimate,
                sprint_id=sprint_id,
                rationale=rationale,
            )
        )

    summary = (
        f"Đã tạo {len(proposals)} đề xuất issue từ ghi chú (chế độ phân tích nội bộ)."
        if locale == "vi"
        else f"Drafted {len(proposals)} issue proposal(s) from your notes (local fallback)."
    )
    return summary, proposals


def deterministic_backlog_audit(
    ctx: ProjectAiContext,
    flagged: list[tuple[Issue, list[str]]],
    locale: AiLocale = "en",
) -> tuple[str, list[AiBacklogAuditSuggestion]]:
    """Build non-destructive gap-filling patch suggestions for flagged issues."""
    suggestions: list[AiBacklogAuditSuggestion] = []
    for issue, gaps in flagged:
        existing_desc = (issue.description or "").strip()
        suggested_desc: str | None = None

        if "missing_description" in gaps:
            intro = (
                f"Triển khai yêu cầu: {issue.title}."
                if locale == "vi"
                else f"Implement and verify: {issue.title}."
            )
            base_text = f"{existing_desc}\n\n{intro}".strip() if existing_desc else intro
            suggested_desc = f"{base_text}\n\n{build_ac_block(issue.title, locale)}"
        elif "missing_acceptance_criteria" in gaps:
            # Preserve existing description verbatim and append Acceptance Criteria
            suggested_desc = f"{existing_desc}\n\n{build_ac_block(issue.title, locale)}"

        suggested_estimate = (
            _infer_estimate_from_text(f"{issue.title} {existing_desc}", issue.type.value)
            if "missing_estimate" in gaps
            else None
        )
        suggested_label = (
            _infer_label_from_text(f"{issue.title} {existing_desc}")
            if "missing_label" in gaps
            else None
        )

        rationale = (
            f"Bổ sung các trường còn thiếu: {', '.join(gaps)}."
            if locale == "vi"
            else f"Fills detected quality gaps: {', '.join(gaps)}."
        )

        suggestions.append(
            AiBacklogAuditSuggestion(
                issue_id=issue.id,
                issue_key=ctx.issue_key(issue),
                title=issue.title,
                current_description=issue.description,
                current_priority=issue.priority,
                current_estimate=issue.estimate,
                current_label=issue.label,
                gaps=gaps,
                suggested_description=suggested_desc,
                suggested_estimate=suggested_estimate,
                suggested_priority=None,
                suggested_label=suggested_label,
                rationale=rationale,
            )
        )

    summary = (
        f"Phát hiện {len(suggestions)} issue cần bổ sung thông tin (chế độ phân tích nội bộ)."
        if locale == "vi"
        else f"Found {len(suggestions)} issue(s) with quality gaps (local fallback)."
    )
    return summary, suggestions
