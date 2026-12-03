import re
import uuid
from typing import Any

import httpx
from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models.enums import IssuePriority
from app.models.issue import Issue
from app.models.sprint import Sprint
from app.schemas.ai import (
    VALID_TOP_LEVEL_TYPES,
    AiBacklogAuditRequest,
    AiBacklogAuditResponse,
    AiBacklogAuditSuggestion,
    AiChatRequest,
    AiChatResponse,
    AiIssueProposal,
    AiReferencedIssue,
    AiStatusResponse,
    AiTriageRequest,
    AiTriageResponse,
    TriageIssueType,
)
from app.services.ai_client import (
    AiProviderError,
    OpenAICompatibleClient,
    extract_json_object,
)
from app.services.ai_context import ProjectAiContext, build_project_context
from app.services.ai_fallback import (
    detect_issue_gaps,
    deterministic_backlog_audit,
    deterministic_chat_reply,
    deterministic_triage,
)


def _extract_verified_references(ctx: ProjectAiContext, text: str) -> list[AiReferencedIssue]:
    """Find all PROJECT_KEY-N mentions in text and keep only issues that exist in DB."""
    pattern = re.compile(rf"\b{re.escape(ctx.project.key)}-(\d+)\b", re.IGNORECASE)
    seen: set[int] = set()
    refs: list[AiReferencedIssue] = []
    for match in pattern.finditer(text):
        num = int(match.group(1))
        if num in seen:
            continue
        issue = ctx.issues_by_number.get(num)
        if issue is None:
            continue
        seen.add(num)
        refs.append(
            AiReferencedIssue(
                id=issue.id,
                issue_key=ctx.issue_key(issue),
                title=issue.title,
                status=issue.status,
                priority=issue.priority,
            )
        )
    return refs


def _normalize_issue_type(raw_value: Any) -> TriageIssueType:
    val = str(raw_value or "task").strip().lower()
    if val in VALID_TOP_LEVEL_TYPES:
        return val  # type: ignore[return-value]
    # Subtask requires parent_id in create_issue; normalize to top-level task
    return "task"


def _normalize_priority(raw_value: Any) -> IssuePriority:
    val = str(raw_value or "medium").strip().lower()
    aliases = {
        "critical": IssuePriority.URGENT,
        "blocker": IssuePriority.URGENT,
        "p0": IssuePriority.URGENT,
        "p1": IssuePriority.HIGH,
        "normal": IssuePriority.MEDIUM,
        "p2": IssuePriority.MEDIUM,
        "minor": IssuePriority.LOW,
        "p3": IssuePriority.LOW,
    }
    if val in aliases:
        return aliases[val]
    try:
        return IssuePriority(val)
    except ValueError:
        return IssuePriority.MEDIUM


def _normalize_estimate(raw_value: Any) -> float | None:
    if raw_value is None or raw_value == "":
        return None
    try:
        num = float(raw_value)
    except (TypeError, ValueError):
        return None
    if num < 0 or num > 100:
        return None
    return round(num, 1)


def get_ai_status(db: Session, project_id: uuid.UUID) -> AiStatusResponse:
    settings = get_settings()
    ctx = build_project_context(db, project_id)
    reachable = False
    if settings.ai_enabled:
        client = OpenAICompatibleClient(settings)
        reachable = client.is_reachable()

    return AiStatusResponse(
        enabled=settings.ai_enabled,
        provider_mode="llm" if (settings.ai_enabled and reachable) else "fallback",
        model=settings.ai_model,
        provider_host=settings.ai_provider_host,
        reachable=reachable,
        active_sprint_name=ctx.active_sprint.name if ctx.active_sprint else None,
        open_issues_count=len(ctx.open_issues),
        blocker_count=len(ctx.blocker_issues),
        stale_count=len(ctx.stale_issues),
        unestimated_backlog_count=len(ctx.unestimated_backlog_issues),
    )


def run_ai_chat(db: Session, project_id: uuid.UUID, data: AiChatRequest) -> AiChatResponse:
    settings = get_settings()
    ctx = build_project_context(db, project_id)
    lang_instruction = (
        "Respond in Vietnamese." if data.locale == "vi" else "Respond in English."
    )

    if settings.ai_enabled:
        system_prompt = (
            "You are Oversee AI Assistant, a concise, practical agile project-management copilot. "
            f"{lang_instruction} Use Markdown formatting. "
            f"Ground every claim strictly in the live project snapshot below. "
            f"Always cite real issue keys like {ctx.project.key}-1 when referring to tasks, "
            "and never invent issue numbers not present in the snapshot.\n\n"
            f"{ctx.to_prompt_summary()}"
        )
        messages: list[dict[str, str]] = [{"role": "system", "content": system_prompt}]
        for item in data.history[-12:]:
            messages.append({"role": item.role, "content": item.content})
        messages.append({"role": "user", "content": data.message})

        try:
            client = OpenAICompatibleClient(settings)
            reply, model_used = client.chat(messages, temperature=0.2)
            return AiChatResponse(
                reply=reply,
                referenced_issues=_extract_verified_references(ctx, reply),
                mode="llm",
                model=model_used,
                fallback_reason=None,
            )
        except (AiProviderError, httpx.HTTPError, ValueError) as exc:
            reason = str(exc) or "LLM provider unavailable"
    else:
        reason = "AI provider disabled via AI_ENABLED=false"

    reply = deterministic_chat_reply(ctx, data.message, data.locale)
    return AiChatResponse(
        reply=reply,
        referenced_issues=_extract_verified_references(ctx, reply),
        mode="fallback",
        model=None,
        fallback_reason=reason,
    )


def run_ai_triage(db: Session, project_id: uuid.UUID, data: AiTriageRequest) -> AiTriageResponse:
    if data.sprint_id is not None:
        sprint = db.scalar(
            select(Sprint).where(
                Sprint.id == data.sprint_id,
                Sprint.project_id == project_id,
                Sprint.deleted_at.is_(None),
            )
        )
        if sprint is None:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Selected sprint does not belong to this project.",
            )

    settings = get_settings()
    ctx = build_project_context(db, project_id)
    lang_instruction = (
        "Write titles, descriptions, acceptance criteria, and rationale in Vietnamese."
        if data.locale == "vi"
        else "Write titles, descriptions, acceptance criteria, and rationale in English."
    )

    if settings.ai_enabled:
        system_prompt = (
            "You are Oversee Backlog Triage Assistant. Convert raw notes into up to 8 concrete, "
            "well-scoped top-level software issues. "
            f"{lang_instruction} "
            "Return ONLY a JSON object with keys 'summary' (string) and 'proposals' (array). "
            "Each proposal object must have: title, description (include a '## Acceptance Criteria' "
            "markdown checklist), type (one of: epic, story, task, bug — never subtask), "
            "priority (one of: lowest, low, medium, high, urgent), label (short category string), "
            "estimate (story points number e.g. 1, 2, 3, 5, 8), rationale (1 sentence).\n\n"
            f"Project Context:\n{ctx.to_prompt_summary()}"
        )
        messages = [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": data.raw_text},
        ]
        try:
            client = OpenAICompatibleClient(settings)
            raw_reply, model_used = client.chat(messages, temperature=0.2)
            parsed = extract_json_object(raw_reply)
            raw_proposals = parsed.get("proposals")
            if not isinstance(raw_proposals, list) or not raw_proposals:
                raise AiProviderError("LLM returned no proposals")

            proposals: list[AiIssueProposal] = []
            for item in raw_proposals[:8]:
                if not isinstance(item, dict):
                    continue
                title = str(item.get("title") or "").strip()[:255]
                if not title:
                    continue
                description = str(item.get("description") or title).strip()
                label_raw = item.get("label")
                label = str(label_raw).strip()[:50] if label_raw else None
                rationale_raw = item.get("rationale")
                rationale = str(rationale_raw).strip() if rationale_raw else None
                proposals.append(
                    AiIssueProposal(
                        title=title,
                        description=description,
                        type=_normalize_issue_type(item.get("type")),
                        priority=_normalize_priority(item.get("priority")),
                        label=label or None,
                        estimate=_normalize_estimate(item.get("estimate")),
                        sprint_id=data.sprint_id,
                        rationale=rationale,
                    )
                )

            if not proposals:
                raise AiProviderError("No valid issue proposals extracted")

            summary = str(parsed.get("summary") or f"Drafted {len(proposals)} issue proposal(s).")
            return AiTriageResponse(
                summary=summary,
                proposals=proposals,
                mode="llm",
                model=model_used,
                fallback_reason=None,
            )
        except (AiProviderError, httpx.HTTPError, ValueError) as exc:
            reason = str(exc) or "LLM triage failed"
    else:
        reason = "AI provider disabled via AI_ENABLED=false"

    summary, proposals = deterministic_triage(data.raw_text, data.sprint_id, data.locale)
    return AiTriageResponse(
        summary=summary,
        proposals=proposals,
        mode="fallback",
        model=None,
        fallback_reason=reason,
    )


def run_ai_backlog_audit(
    db: Session,
    project_id: uuid.UUID,
    data: AiBacklogAuditRequest,
) -> AiBacklogAuditResponse:
    settings = get_settings()
    ctx = build_project_context(db, project_id)

    # Prioritize product backlog issues first, then open sprint issues
    candidates = sorted(
        ctx.open_issues,
        key=lambda i: (0 if i.sprint_id is None else 1, i.backlog_rank, i.issue_number),
    )
    flagged: list[tuple[Issue, list[str]]] = []
    for issue in candidates:
        gaps = detect_issue_gaps(issue)
        if gaps:
            flagged.append((issue, gaps))
        if len(flagged) >= data.max_items:
            break

    if not flagged:
        msg = (
            "Tất cả issue đang mở đều đã có mô tả, tiêu chí nghiệm thu, ước lượng và nhãn."
            if data.locale == "vi"
            else "All open issues already have descriptions, acceptance criteria, estimates, and labels."
        )
        return AiBacklogAuditResponse(
            summary=msg,
            audited_count=len(candidates),
            suggestions=[],
            mode="llm" if settings.ai_enabled else "fallback",
            model=settings.ai_model if settings.ai_enabled else None,
            fallback_reason=None,
        )

    if settings.ai_enabled:
        lang_instruction = (
            "Write suggested descriptions and rationale in Vietnamese."
            if data.locale == "vi"
            else "Write suggested descriptions and rationale in English."
        )
        items_text = "\n".join(
            f"- {ctx.issue_key(issue)} | title={issue.title} | gaps={','.join(gaps)} "
            f"| current_desc={(issue.description or '').strip()[:240]!r} "
            f"| current_est={issue.estimate} | current_label={issue.label}"
            for issue, gaps in flagged
        )
        system_prompt = (
            "You are Oversee Backlog Quality Auditor. For each flagged issue below, suggest ONLY "
            "the missing fields needed to fix its gaps. Never overwrite existing description text: "
            "if 'missing_acceptance_criteria' is flagged on an issue with an existing description, "
            "preserve the existing description text and append a '## Acceptance Criteria' checklist. "
            f"{lang_instruction} "
            "Return ONLY JSON: {\"summary\": \"...\", \"suggestions\": [{\"issue_key\": \"OVS-1\", "
            "\"suggested_description\": string|null, \"suggested_estimate\": number|null, "
            "\"suggested_label\": string|null, \"rationale\": string}]}.\n\n"
            f"Flagged Issues:\n{items_text}"
        )
        try:
            client = OpenAICompatibleClient(settings)
            raw_reply, model_used = client.chat(
                [{"role": "system", "content": system_prompt}],
                temperature=0.2,
            )
            parsed = extract_json_object(raw_reply)
            raw_items = parsed.get("suggestions")
            if not isinstance(raw_items, list):
                raise AiProviderError("LLM audit response missing 'suggestions' array")

            by_key = {
                str(item.get("issue_key") or "").upper(): item
                for item in raw_items
                if isinstance(item, dict)
            }
            suggestions: list[AiBacklogAuditSuggestion] = []
            for issue, gaps in flagged:
                key = ctx.issue_key(issue)
                llm_item = by_key.get(key.upper())
                if llm_item is None:
                    continue

                wants_desc = (
                    "missing_description" in gaps or "missing_acceptance_criteria" in gaps
                )
                raw_desc = llm_item.get("suggested_description")
                suggested_desc = str(raw_desc).strip() if (wants_desc and raw_desc) else None
                # Guarantee existing description text is preserved if only AC was missing
                existing_desc = (issue.description or "").strip()
                if (
                    suggested_desc
                    and existing_desc
                    and "missing_description" not in gaps
                    and existing_desc not in suggested_desc
                ):
                    suggested_desc = f"{existing_desc}\n\n{suggested_desc}"

                suggested_est = (
                    _normalize_estimate(llm_item.get("suggested_estimate"))
                    if "missing_estimate" in gaps
                    else None
                )
                raw_lbl = llm_item.get("suggested_label")
                suggested_lbl = (
                    str(raw_lbl).strip()[:50]
                    if ("missing_label" in gaps and raw_lbl)
                    else None
                )
                rationale = str(llm_item.get("rationale") or "").strip() or None

                suggestions.append(
                    AiBacklogAuditSuggestion(
                        issue_id=issue.id,
                        issue_key=key,
                        title=issue.title,
                        current_description=issue.description,
                        current_priority=issue.priority,
                        current_estimate=issue.estimate,
                        current_label=issue.label,
                        gaps=gaps,
                        suggested_description=suggested_desc,
                        suggested_estimate=suggested_est,
                        suggested_priority=None,
                        suggested_label=suggested_lbl,
                        rationale=rationale,
                    )
                )

            if suggestions:
                summary = str(
                    parsed.get("summary")
                    or f"Audited {len(candidates)} issues and prepared {len(suggestions)} patch suggestions."
                )
                return AiBacklogAuditResponse(
                    summary=summary,
                    audited_count=len(candidates),
                    suggestions=suggestions,
                    mode="llm",
                    model=model_used,
                    fallback_reason=None,
                )
            raise AiProviderError("LLM returned no matching issue suggestions")
        except (AiProviderError, httpx.HTTPError, ValueError) as exc:
            reason = str(exc) or "LLM backlog audit failed"
    else:
        reason = "AI provider disabled via AI_ENABLED=false"

    summary, suggestions = deterministic_backlog_audit(ctx, flagged, data.locale)
    return AiBacklogAuditResponse(
        summary=summary,
        audited_count=len(candidates),
        suggestions=suggestions,
        mode="fallback",
        model=None,
        fallback_reason=reason,
    )
