from fastapi import APIRouter

from app.api.v1.endpoints import (
    ai,
    auth,
    auto_schedule,
    chat,
    documents,
    health,
    issues,
    notifications,
    projects,
    reports,
    roadmap,
    sprints,
    users,
    workspaces,
)

api_router = APIRouter()

api_router.include_router(health.router, prefix="/health", tags=["health"])
api_router.include_router(auth.router, prefix="/auth", tags=["auth"])
api_router.include_router(users.router, prefix="/users", tags=["users"])
api_router.include_router(
    notifications.router, prefix="/notifications", tags=["notifications"]
)
api_router.include_router(chat.router, prefix="/chat", tags=["chat"])
api_router.include_router(workspaces.router, prefix="/workspaces", tags=["workspaces"])
api_router.include_router(projects.router, prefix="/projects", tags=["projects"])
api_router.include_router(reports.router, prefix="/projects", tags=["reports"])
api_router.include_router(
    auto_schedule.router, prefix="/projects", tags=["auto-schedule"]
)
api_router.include_router(roadmap.router, tags=["roadmap"])
api_router.include_router(ai.router, prefix="/projects", tags=["ai"])
api_router.include_router(issues.router, prefix="/issues", tags=["issues"])
api_router.include_router(sprints.router, prefix="/sprints", tags=["sprints"])
api_router.include_router(documents.router, prefix="/documents", tags=["documents"])
