"""Domain enums shared by SQLAlchemy ORM models and Pydantic schemas."""

from __future__ import annotations

from enum import Enum


class UserRole(str, Enum):
    SUPER_ADMIN = "super_admin"
    SHELTER_MANAGER = "shelter_manager"
    ORGANIZATION_MANAGER = "organization_manager"
    FIELD_WORKER = "field_worker"
    BENEFICIARY = "beneficiary"

    @classmethod
    def self_registrable(cls) -> set["UserRole"]:
        return {
            cls.BENEFICIARY,
            cls.FIELD_WORKER,
            cls.ORGANIZATION_MANAGER,
            cls.SHELTER_MANAGER,
        }

    @classmethod
    def staff_roles(cls) -> set["UserRole"]:
        return {
            cls.SUPER_ADMIN,
            cls.SHELTER_MANAGER,
            cls.ORGANIZATION_MANAGER,
            cls.FIELD_WORKER,
        }


class OrganizationStatus(str, Enum):
    PENDING = "pending"
    ACTIVE = "active"
    SUSPENDED = "suspended"


class NeedCategory(str, Enum):
    FOOD = "food"
    WATER = "water"
    MEDICAL = "medical"
    SHELTER = "shelter"
    EDUCATION = "education"
    LEGAL = "legal"
    PSYCHOLOGICAL = "psychological"
    ACCESSIBILITY = "accessibility"
    HYGIENE = "hygiene"
    CASH = "cash"
    OTHER = "other"


class UrgencyLevel(str, Enum):
    LOW = "low"
    MEDIUM = "medium"
    HIGH = "high"
    CRITICAL = "critical"


class NeedStatus(str, Enum):
    SUBMITTED = "submitted"
    IN_REVIEW = "in_review"
    CLAIMED = "claimed"
    IN_PROGRESS = "in_progress"
    FULFILLED = "fulfilled"
    CLOSED = "closed"
    REJECTED = "rejected"


class ServiceCategory(str, Enum):
    MEDICAL = "medical"
    LEGAL = "legal"
    PSYCHOLOGICAL = "psychological"
    ACCESSIBILITY = "accessibility"
    FOOD = "food"
    SHELTER = "shelter"
    EDUCATION = "education"
    PROTECTION = "protection"
    GENERAL = "general"


class ServiceRequestStatus(str, Enum):
    SUBMITTED = "submitted"
    IN_REVIEW = "in_review"
    ASSIGNED = "assigned"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    CANCELLED = "cancelled"


class DuplicateReason(str, Enum):
    EXACT_BENEFICIARY_REFERENCE = "exact_beneficiary_reference"
    SIMILAR_NAME = "similar_name"
    SIMILAR_FAMILY_INFO = "similar_family_info"
    POTENTIAL_DUPLICATE_AID = "potential_duplicate_aid"


class DuplicateWarningStatus(str, Enum):
    OPEN = "open"
    CONFIRMED_SEPARATE = "confirmed_separate"
    CONFIRMED_DUPLICATE = "confirmed_duplicate"
    DISMISSED = "dismissed"


class ComplaintCategory(str, Enum):
    SERVICE_QUALITY = "service_quality"
    MISCONDUCT = "misconduct"
    PROTECTION = "protection"
    DISCRIMINATION = "discrimination"
    CORRUPTION = "corruption"
    SAFETY = "safety"
    OTHER = "other"


class ComplaintStatus(str, Enum):
    SUBMITTED = "submitted"
    UNDER_REVIEW = "under_review"
    ESCALATED = "escalated"
    RESOLVED = "resolved"
    CLOSED = "closed"


class ReferralStatus(str, Enum):
    PENDING = "pending"
    ACCEPTED = "accepted"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"
    DECLINED = "declined"


class FieldVisitStatus(str, Enum):
    REQUESTED = "requested"
    APPROVED = "approved"
    REJECTED = "rejected"
    SCHEDULED = "scheduled"
    COMPLETED = "completed"
    CANCELLED = "cancelled"


class OpportunityCategory(str, Enum):
    TRAINING = "training"
    EMPLOYMENT = "employment"
    EDUCATION = "education"
    GRANT = "grant"
    VOLUNTEER = "volunteer"
    SUPPORT = "support"


class NotificationCategory(str, Enum):
    SYSTEM = "system"
    OPERATIONS = "operations"
    SECURITY = "security"
    AID = "aid"
    COMPLAINT = "complaint"
    REFERRAL = "referral"
    FIELD_VISIT = "field_visit"


class ConsentPurpose(str, Enum):
    BENEFICIARY_REGISTRATION = "beneficiary_registration"
    DATA_SHARING = "data_sharing"
    OCR_AI_PROCESSING = "ocr_ai_processing"
    CONFIDENTIAL_COMPLAINT = "confidential_complaint"


class DocumentType(str, Enum):
    FAMILY_REGISTRATION_LIST = "family_registration_list"
    HUMANITARIAN_AID_DISTRIBUTION_LIST = "humanitarian_aid_distribution_list"
    SHELTER_POPULATION_RECORD = "shelter_population_record"
    MEDICAL_ACCESSIBILITY_NEEDS_LIST = "medical_accessibility_needs_list"
    EDUCATIONAL_SERVICE_RECORD = "educational_service_record"
    LEGAL_ASSISTANCE_RECORD = "legal_assistance_record"
    ORGANIZATION_SPREADSHEET_PDF = "organization_spreadsheet_pdf"
    SCANNED_ARABIC_DOCUMENT = "scanned_arabic_document"
    ENGLISH_DOCUMENT = "english_document"
    UNKNOWN = "unknown"


class OcrJobStatus(str, Enum):
    QUEUED = "queued"
    PROCESSING = "processing"
    PENDING_REVIEW = "pending_review"
    APPROVED = "approved"
    CANCELLED = "cancelled"
    FAILED = "failed"


class RecordVerificationState(str, Enum):
    UNVERIFIED_MODEL_OUTPUT = "unverified_model_output"
    HUMAN_EDITED_UNVERIFIED = "human_edited_unverified"
    HUMAN_VERIFIED = "human_verified"
    IMPORTED = "imported"
    EXCLUDED = "excluded"
