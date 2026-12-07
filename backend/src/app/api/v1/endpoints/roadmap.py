import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, status
from sqlalchemy.orm import Session

from app.api.deps import get_current_user
from app.db.session import get_db
from app.models.user import User
from app.schemas.roadmap import (
    InitiativeCreate,
    InitiativeResponse,
    InitiativesHierarchyResponse,
    InitiativeUpdate,
    MilestoneCreate,
    MilestoneResponse,
    MilestoneUpdate,
    RoadmapResponse,
)
from app.services.roadmap import (
    create_initiative,
    create_milestone,
    delete_initiative,
    delete_milestone,
    get_initiatives_hierarchy,
    get_project_roadmap,
    list_milestones,
    update_initiative,
    update_milestone,
)

router = APIRouter()


@router.get(
    "/projects/{project_id}/initiatives/hierarchy",
    response_model=InitiativesHierarchyResponse,
    status_code=status.HTTP_200_OK,
    summary="Get Initiative -> Epics -> Issues hierarchy with auto-computed progress",
)
def get_project_initiatives_hierarchy(
    project_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> InitiativesHierarchyResponse:
    return get_initiatives_hierarchy(db=db, project_id=project_id, actor=current_user)


@router.post(
    "/projects/{project_id}/initiatives",
    response_model=InitiativeResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create an initiative in a project",
)
def create_project_initiative(
    project_id: uuid.UUID,
    data: InitiativeCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> InitiativeResponse:
    return create_initiative(
        db=db, project_id=project_id, actor=current_user, data=data
    )


@router.patch(
    "/initiatives/{initiative_id}",
    response_model=InitiativeResponse,
    status_code=status.HTTP_200_OK,
    summary="Update an initiative",
)
def patch_initiative(
    initiative_id: uuid.UUID,
    data: InitiativeUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> InitiativeResponse:
    return update_initiative(
        db=db, initiative_id=initiative_id, actor=current_user, data=data
    )


@router.delete(
    "/initiatives/{initiative_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete an initiative",
)
def remove_initiative(
    initiative_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    delete_initiative(db=db, initiative_id=initiative_id, actor=current_user)


@router.get(
    "/projects/{project_id}/milestones",
    response_model=list[MilestoneResponse],
    status_code=status.HTTP_200_OK,
    summary="List milestones in a project",
)
def get_project_milestones(
    project_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> list[MilestoneResponse]:
    return list_milestones(db=db, project_id=project_id, actor=current_user)


@router.post(
    "/projects/{project_id}/milestones",
    response_model=MilestoneResponse,
    status_code=status.HTTP_201_CREATED,
    summary="Create a milestone in a project",
)
def create_project_milestone(
    project_id: uuid.UUID,
    data: MilestoneCreate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MilestoneResponse:
    return create_milestone(db=db, project_id=project_id, actor=current_user, data=data)


@router.patch(
    "/milestones/{milestone_id}",
    response_model=MilestoneResponse,
    status_code=status.HTTP_200_OK,
    summary="Update a milestone",
)
def patch_milestone(
    milestone_id: uuid.UUID,
    data: MilestoneUpdate,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> MilestoneResponse:
    return update_milestone(
        db=db, milestone_id=milestone_id, actor=current_user, data=data
    )


@router.delete(
    "/milestones/{milestone_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Delete a milestone",
)
def remove_milestone(
    milestone_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> None:
    delete_milestone(db=db, milestone_id=milestone_id, actor=current_user)


@router.get(
    "/projects/{project_id}/roadmap",
    response_model=RoadmapResponse,
    status_code=status.HTTP_200_OK,
    summary="Get roadmap aggregation (epics, milestones, sprints)",
)
def get_roadmap(
    project_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    db: Annotated[Session, Depends(get_db)],
) -> RoadmapResponse:
    return get_project_roadmap(db=db, project_id=project_id, actor=current_user)
