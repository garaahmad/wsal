"""Root API v1 router combining every AccessBridge module."""

from __future__ import annotations

from fastapi import APIRouter

from .v1 import (
    admin,
    aid,
    analytics,
    auth,
    beneficiaries,
    complaints,
    duplicates,
    exports,
    field_visits,
    needs,
    notifications,
    ocr,
    opportunities,
    organizations,
    qr,
    referrals,
    services,
)

api_v1_router = APIRouter(prefix="/api/v1")

for sub_router in (
    auth.router,
    organizations.router,
    beneficiaries.router,
    needs.router,
    services.router,
    aid.router,
    duplicates.router,
    complaints.router,
    referrals.router,
    field_visits.router,
    opportunities.router,
    notifications.router,
    qr.router,
    analytics.router,
    exports.router,
    admin.router,
    ocr.router,
):
    api_v1_router.include_router(sub_router)
