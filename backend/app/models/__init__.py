"""Export all ORM models so Alembic and SQLAlchemy metadata register every table."""

from .beneficiary import Beneficiary, ConsentRecord, Family, FamilyMember
from .ocr import OcrExtractedRecord, OcrJob
from .operations import AidRecord, DuplicateWarningRecord, Need, Service, ServiceRequest
from .organization import Organization, Shelter
from .support import Complaint, FieldVisit, Opportunity, Referral
from .system import AuditLog, Notification, PushDevice, QrToken
from .user import RefreshToken, User

__all__ = [
    "AidRecord",
    "AuditLog",
    "Beneficiary",
    "Complaint",
    "ConsentRecord",
    "DuplicateWarningRecord",
    "Family",
    "FamilyMember",
    "FieldVisit",
    "Need",
    "Notification",
    "OcrExtractedRecord",
    "OcrJob",
    "Opportunity",
    "Organization",
    "PushDevice",
    "QrToken",
    "Referral",
    "RefreshToken",
    "Service",
    "ServiceRequest",
    "Shelter",
    "User",
]
