"""User notification inbox and push device registration endpoints."""

from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.dependencies import get_current_user, get_db
from ...core.exceptions import AppError
from ...core.security import utc_now
from ...models.system import Notification, PushDevice
from ...models.user import User
from ...schemas.common import MessageResponse, PaginatedResponse
from ...schemas.system import NotificationResponse, PushDeviceRegisterRequest

router = APIRouter(tags=["Notifications"])


@router.get("/notifications", response_model=PaginatedResponse[NotificationResponse])
def list_notifications(
    unread_only: bool = False,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[NotificationResponse]:
    stmt = select(Notification).where(Notification.user_id == current_user.id)
    if unread_only:
        stmt = stmt.where(Notification.is_read.is_(False))
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(Notification.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[NotificationResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.patch("/notifications/{notification_id}/read", response_model=NotificationResponse)
def mark_notification_read(
    notification_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NotificationResponse:
    notif = db.get(Notification, notification_id)
    if notif is None or notif.user_id != current_user.id:
        raise AppError(
            "Notification not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="not_found",
        )
    notif.is_read = True
    notif.read_at = utc_now()
    db.commit()
    db.refresh(notif)
    return NotificationResponse.model_validate(notif)


@router.post("/notifications/read-all", response_model=MessageResponse)
def mark_all_notifications_read(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MessageResponse:
    now = utc_now()
    rows = db.scalars(
        select(Notification).where(
            Notification.user_id == current_user.id,
            Notification.is_read.is_(False),
        )
    ).all()
    for notif in rows:
        notif.is_read = True
        notif.read_at = now
    db.commit()
    return MessageResponse(message=f"Marked {len(rows)} notification(s) as read.")


@router.post(
    "/notifications/devices",
    response_model=MessageResponse,
    status_code=status.HTTP_201_CREATED,
)
def register_push_device(
    payload: PushDeviceRegisterRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MessageResponse:
    existing = db.scalar(
        select(PushDevice).where(PushDevice.device_token == payload.device_token.strip())
    )
    now = utc_now()
    if existing is not None:
        existing.user_id = current_user.id
        existing.platform = payload.platform
        existing.updated_at = now
    else:
        db.add(
            PushDevice(
                id=f"dev-{uuid.uuid4().hex[:14]}",
                user_id=current_user.id,
                device_token=payload.device_token.strip(),
                platform=payload.platform,
                created_at=now,
                updated_at=now,
            )
        )
    db.commit()
    return MessageResponse(message="Device registered for notifications.")
