"""Idempotent synthetic demo data seeder for AccessBridge.

SAFETY GUARDRAILS:
- Uses ONLY clearly labeled synthetic demo records (`is_demo=True`, `DEMO-*` codes).
- Repeatable without creating duplicate rows.
- STRICTLY refuses execution when `APP_ENV=production` or `ALLOW_DEMO_SEED=false`
  (unless explicitly called in test mode with `allow_in_test=True`).
"""

from __future__ import annotations

from datetime import date, timedelta

from sqlalchemy.orm import Session

from ..core.config import Settings
from ..core.security import hash_password, utc_now
from ..models.beneficiary import Beneficiary, ConsentRecord, Family, FamilyMember
from ..models.enums import (
    ConsentPurpose,
    NeedCategory,
    NeedStatus,
    NotificationCategory,
    OpportunityCategory,
    OrganizationStatus,
    ServiceCategory,
    ServiceRequestStatus,
    UrgencyLevel,
    UserRole,
)
from ..models.operations import AidRecord, Need, Service, ServiceRequest
from ..models.organization import Organization, Shelter
from ..models.support import Opportunity
from ..models.system import Notification
from ..models.user import User
from .duplicate_service import normalize_name_for_matching

DEMO_SEED_PASSWORD = "DemoUser123!"


def seed_demo_data(
    db: Session,
    *,
    settings: Settings,
    allow_in_test: bool = False,
) -> dict[str, int]:
    """Populates deterministic synthetic demo records safely and idempotently."""
    if settings.is_production:
        raise RuntimeError(
            "Refusing to run synthetic demo seed against a production database."
        )
    if not allow_in_test and not settings.allow_demo_seed:
        raise RuntimeError(
            "Demo seeding is disabled. Set ALLOW_DEMO_SEED=true in a non-production environment."
        )

    now = utc_now()
    counts = {
        "organizations": 0,
        "shelters": 0,
        "users": 0,
        "families": 0,
        "needs": 0,
        "aid_records": 0,
        "service_requests": 0,
        "notifications": 0,
    }

    # 1. 5 Synthetic Humanitarian Organizations
    org_specs = [
        ("demo-org-1", "DEMO-ORG-01", "Demo Hope Medical Relief", "North Region"),
        ("demo-org-2", "DEMO-ORG-02", "Demo Al-Amal Food & Water", "Central Region"),
        ("demo-org-3", "DEMO-ORG-03", "Demo Safe Shelter Network", "South Region"),
        ("demo-org-4", "DEMO-ORG-04", "Demo Protection & Legal Aid", "Central Region"),
        ("demo-org-5", "DEMO-ORG-05", "Demo Inclusive Education Hub", "North Region"),
    ]
    for org_id, code, name, region in org_specs:
        if db.get(Organization, org_id) is None:
            db.add(
                Organization(
                    id=org_id,
                    code=code,
                    name=name,
                    description=f"Synthetic demo organization ({region}).",
                    contact_email=f"{code.lower()}@demo.accessbridge.local",
                    contact_phone="+970590000100",
                    region=region,
                    status=OrganizationStatus.ACTIVE.value,
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            counts["organizations"] += 1
    db.flush()

    # 2. 3 Synthetic Shelters
    shelter_specs = [
        ("demo-sh-1", "DEMO-SH-01", "Demo Al-Amal School Shelter", "Central Region", 31.5017, 34.4668, 120, "demo-org-3"),
        ("demo-sh-2", "DEMO-SH-02", "Demo Al-Noor Community Center", "North Region", 31.5280, 34.4820, 95, "demo-org-1"),
        ("demo-sh-3", "DEMO-SH-03", "Demo Al-Salam Relief Camp", "South Region", 31.3462, 34.3032, 150, "demo-org-2"),
    ]
    for sh_id, code, name, region, lat, lng, cap, org_id in shelter_specs:
        if db.get(Shelter, sh_id) is None:
            db.add(
                Shelter(
                    id=sh_id,
                    code=code,
                    name=name,
                    region=region,
                    address=f"{region} Sector {code[-2:]} (Synthetic Demo)",
                    latitude=lat,
                    longitude=lng,
                    capacity_families=cap,
                    organization_id=org_id,
                    contact_phone="+970590000200",
                    utilities=["water", "solar_power", "first_aid"],
                    is_active=True,
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            counts["shelters"] += 1
    db.flush()

    # 3. 5 Demo Users (one per role)
    demo_pw_hash = hash_password(DEMO_SEED_PASSWORD)
    user_specs = [
        ("demo-usr-admin", "Demo Super Admin", "admin@demo.accessbridge.local", UserRole.SUPER_ADMIN, "demo-org-1", None),
        ("demo-usr-shelter", "Demo Shelter Manager", "shelter@demo.accessbridge.local", UserRole.SHELTER_MANAGER, "demo-org-3", "demo-sh-1"),
        ("demo-usr-org", "Demo Org Manager", "org@demo.accessbridge.local", UserRole.ORGANIZATION_MANAGER, "demo-org-2", None),
        ("demo-usr-worker", "Demo Field Worker", "worker@demo.accessbridge.local", UserRole.FIELD_WORKER, "demo-org-1", "demo-sh-2"),
        ("demo-usr-ben", "Demo Beneficiary", "beneficiary@demo.accessbridge.local", UserRole.BENEFICIARY, "demo-org-3", "demo-sh-1"),
    ]
    for uid, full_name, email, role, org_id, sh_id in user_specs:
        if db.get(User, uid) is None:
            db.add(
                User(
                    id=uid,
                    full_name=full_name,
                    email=email,
                    password_hash=demo_pw_hash,
                    role=role.value,
                    phone="+970590000300",
                    organization_id=org_id,
                    shelter_id=sh_id,
                    is_verified=True,
                    is_active=True,
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            counts["users"] += 1
    db.flush()

    # 4. 20 Synthetic Beneficiary Families (+ consent & members)
    demo_names = [
        "عائلة أحمد العلي (تجريبي)",
        "عائلة فاطمة الحسن (تجريبي)",
        "عائلة محمود النجار (تجريبي)",
        "عائلة ليلى منصور (تجريبي)",
        "عائلة خالد السالم (تجريبي)",
        "عائلة سارة الخطيب (تجريبي)",
        "عائلة يوسف نصار (تجريبي)",
        "عائلة هدى رامي (تجريبي)",
        "عائلة عمر الشريف (تجريبي)",
        "عائلة مريم عودة (تجريبي)",
        "Demo Family Khalid 11",
        "Demo Family Nadia 12",
        "Demo Family Tariq 13",
        "Demo Family Rana 14",
        "Demo Family Sami 15",
        "Demo Family Dina 16",
        "Demo Family Bilal 17",
        "Demo Family Yasmin 18",
        "Demo Family Hasan 19",
        "Demo Family Noor 20",
    ]
    for i, family_label in enumerate(demo_names, start=1):
        ben_id = f"demo-ben-{i:02d}"
        fam_id = f"demo-fam-{i:02d}"
        org_id = f"demo-org-{((i - 1) % 5) + 1}"
        sh_id = f"demo-sh-{((i - 1) % 3) + 1}"
        linked_user = "demo-usr-ben" if i == 1 else None

        if db.get(Beneficiary, ben_id) is None:
            db.add(
                Beneficiary(
                    id=ben_id,
                    reference_code=f"DEMO-AB-2026-{i:04d}",
                    user_id=linked_user,
                    organization_id=org_id,
                    shelter_id=sh_id,
                    full_name=family_label,
                    normalized_name=normalize_name_for_matching(family_label),
                    phone_number=f"+97059100{i:04d}",
                    is_verified=True,
                    is_demo=True,
                    created_by_user_id="demo-usr-worker",
                    created_at=now,
                    updated_at=now,
                )
            )
            db.flush()
            db.add(
                Family(
                    id=fam_id,
                    reference_code=f"DEMO-FAM-2026-{i:04d}",
                    beneficiary_id=ben_id,
                    organization_id=org_id,
                    shelter_id=sh_id,
                    family_name=family_label,
                    head_of_household_name=family_label,
                    household_size=(i % 5) + 3,
                    special_notes="Synthetic demo household record.",
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            db.flush()
            db.add(
                FamilyMember(
                    id=f"demo-mem-{i:02d}-1",
                    family_id=fam_id,
                    full_name=f"Synthetic Dependent {i}",
                    relationship_to_head="child",
                    age=(i % 12) + 2,
                    has_disability=(i % 4 == 0),
                    created_at=now,
                )
            )
            db.add(
                ConsentRecord(
                    id=f"demo-cns-{i:02d}",
                    beneficiary_id=ben_id,
                    organization_id=org_id,
                    purpose=ConsentPurpose.BENEFICIARY_REGISTRATION.value,
                    granted=True,
                    consent_version="1.0",
                    captured_by_user_id="demo-usr-worker",
                    metadata_json={"is_demo": True},
                    captured_at=now,
                )
            )
            counts["families"] += 1
    db.flush()

    # 5. 30 Synthetic Sample Needs
    need_categories = [
        NeedCategory.FOOD,
        NeedCategory.WATER,
        NeedCategory.MEDICAL,
        NeedCategory.SHELTER,
        NeedCategory.HYGIENE,
        NeedCategory.ACCESSIBILITY,
        NeedCategory.EDUCATION,
        NeedCategory.LEGAL,
        NeedCategory.PSYCHOLOGICAL,
    ]
    urgencies = [UrgencyLevel.LOW, UrgencyLevel.MEDIUM, UrgencyLevel.HIGH, UrgencyLevel.CRITICAL]
    for i in range(1, 31):
        need_id = f"demo-need-{i:02d}"
        if db.get(Need, need_id) is None:
            ben_idx = ((i - 1) % 20) + 1
            org_id = f"demo-org-{((ben_idx - 1) % 5) + 1}"
            sh_id = f"demo-sh-{((ben_idx - 1) % 3) + 1}"
            cat = need_categories[(i - 1) % len(need_categories)]
            urg = urgencies[(i - 1) % len(urgencies)]
            status_val = NeedStatus.FULFILLED.value if i <= 8 else NeedStatus.SUBMITTED.value
            db.add(
                Need(
                    id=need_id,
                    reference_code=f"DEMO-ND-2026-{i:04d}",
                    beneficiary_id=f"demo-ben-{ben_idx:02d}",
                    organization_id=org_id,
                    shelter_id=sh_id,
                    claimed_by_organization_id=org_id if i <= 12 else None,
                    category=cat.value,
                    urgency=urg.value,
                    description=f"Synthetic demo {cat.value} support request #{i}.",
                    attachments=[],
                    status=status_val,
                    created_by_user_id="demo-usr-worker",
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            counts["needs"] += 1
    db.flush()

    # 6. 15 Synthetic Aid Records
    aid_categories = ["food_parcel", "hygiene_kit", "medical_voucher", "clean_water", "blanket_pack"]
    base_day = date.today()
    for i in range(1, 16):
        aid_id = f"demo-aid-{i:02d}"
        if db.get(AidRecord, aid_id) is None:
            ben_idx = ((i - 1) % 15) + 1
            org_id = f"demo-org-{((ben_idx - 1) % 5) + 1}"
            sh_id = f"demo-sh-{((ben_idx - 1) % 3) + 1}"
            db.add(
                AidRecord(
                    id=aid_id,
                    reference_code=f"DEMO-AID-2026-{i:04d}",
                    beneficiary_id=f"demo-ben-{ben_idx:02d}",
                    organization_id=org_id,
                    shelter_id=sh_id,
                    aid_category=aid_categories[(i - 1) % len(aid_categories)],
                    quantity=(i % 3) + 1,
                    unit="package",
                    delivery_date=base_day - timedelta(days=i),
                    notes=f"Synthetic demo aid delivery #{i}.",
                    delivered_by_user_id="demo-usr-worker",
                    duplicate_override_acknowledged=False,
                    is_demo=True,
                    created_at=now,
                )
            )
            counts["aid_records"] += 1
    db.flush()

    # 7. Sample Services, Service Requests (including Legal & Psychological), Opportunities & Notifications
    service_specs = [
        ("demo-svc-1", "demo-org-1", ServiceCategory.MEDICAL, "Demo Mobile Clinic Consultation"),
        ("demo-svc-2", "demo-org-4", ServiceCategory.LEGAL, "Demo Civil Documentation Legal Aid"),
        ("demo-svc-3", "demo-org-4", ServiceCategory.PSYCHOLOGICAL, "Demo Confidential Psychosocial Support"),
        ("demo-svc-4", "demo-org-5", ServiceCategory.EDUCATION, "Demo Youth Learning Space"),
    ]
    for sid, oid, cat, sname in service_specs:
        if db.get(Service, sid) is None:
            db.add(
                Service(
                    id=sid,
                    organization_id=oid,
                    name=sname,
                    category=cat.value,
                    description=f"Synthetic demo {cat.value} service.",
                    is_active=True,
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
    db.flush()

    sr_specs = [
        ("demo-sr-01", "demo-ben-01", "demo-org-1", "demo-sh-1", "demo-svc-1", ServiceCategory.MEDICAL, False, "Demo Chronic Medication Refill"),
        ("demo-sr-02", "demo-ben-02", "demo-org-4", "demo-sh-2", "demo-svc-2", ServiceCategory.LEGAL, True, "Demo Lost ID Legal Consultation"),
        ("demo-sr-03", "demo-ben-03", "demo-org-4", "demo-sh-3", "demo-svc-3", ServiceCategory.PSYCHOLOGICAL, True, "Demo Child Trauma Counseling"),
        ("demo-sr-04", "demo-ben-04", "demo-org-5", "demo-sh-1", "demo-svc-4", ServiceCategory.EDUCATION, False, "Demo School Enrollment Support"),
        ("demo-sr-05", "demo-ben-05", "demo-org-3", "demo-sh-2", None, ServiceCategory.ACCESSIBILITY, False, "Demo Mobility Ramp Assessment"),
        ("demo-sr-06", "demo-ben-06", "demo-org-2", "demo-sh-3", None, ServiceCategory.FOOD, False, "Demo Infant Nutrition Follow-Up"),
    ]
    for srid, bid, oid, shid, svcid, cat, conf, title in sr_specs:
        if db.get(ServiceRequest, srid) is None:
            db.add(
                ServiceRequest(
                    id=srid,
                    reference_code=f"DEMO-SR-{srid[-2:]}",
                    beneficiary_id=bid,
                    organization_id=oid,
                    shelter_id=shid,
                    service_id=svcid,
                    category=cat.value,
                    urgency=UrgencyLevel.HIGH.value if conf else UrgencyLevel.MEDIUM.value,
                    title=title,
                    description=f"Synthetic demo service request for {cat.value}.",
                    is_confidential=conf,
                    status=ServiceRequestStatus.SUBMITTED.value,
                    created_by_user_id="demo-usr-worker",
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )
            counts["service_requests"] += 1

    opp_specs = [
        ("demo-opp-01", "demo-org-5", OpportunityCategory.TRAINING, "Demo Digital Literacy Workshop"),
        ("demo-opp-02", "demo-org-2", OpportunityCategory.VOLUNTEER, "Demo Community Distribution Volunteer"),
        ("demo-opp-03", "demo-org-1", OpportunityCategory.EDUCATION, "Demo First-Aid Certification Track"),
    ]
    for opid, oid, cat, title in opp_specs:
        if db.get(Opportunity, opid) is None:
            db.add(
                Opportunity(
                    id=opid,
                    organization_id=oid,
                    title=title,
                    category=cat.value,
                    description="Synthetic demo opportunity for testing opportunity browsing.",
                    location="Central Region (Demo)",
                    deadline=base_day + timedelta(days=30),
                    is_active=True,
                    is_demo=True,
                    created_at=now,
                    updated_at=now,
                )
            )

    notif_specs = [
        ("demo-ntf-01", "demo-usr-ben", "demo-org-3", NotificationCategory.AID, "Demo Aid Scheduled", "تم جدولة مساعدة تجريبية", "Your synthetic demo food parcel is ready.", "طرد المساعدة التجريبي جاهز للاستلام."),
        ("demo-ntf-02", "demo-usr-worker", "demo-org-1", NotificationCategory.FIELD_VISIT, "Demo Field Visit Assigned", "تم إسناد زيارة ميدانية تجريبية", "Review intake records at Demo Al-Noor Center.", "راجع سجلات الاستقبال في مركز النور التجريبي."),
        ("demo-ntf-03", "demo-usr-shelter", "demo-org-3", NotificationCategory.OPERATIONS, "Demo Shelter Sync Ready", "جاهزية مزامنة الملجأ التجريبي", "3 synthetic demo shelters are active.", "3 ملاجئ تجريبية نشطة حالياً."),
        ("demo-ntf-04", "demo-usr-org", "demo-org-2", NotificationCategory.OPERATIONS, "Demo Needs Queue Updated", "تحديث قائمة الاحتياجات التجريبية", "30 synthetic demo needs are ready for review.", "30 احتياجاً تجريبياً جاهزة للمراجعة."),
        ("demo-ntf-05", "demo-usr-admin", "demo-org-1", NotificationCategory.SECURITY, "Demo Audit Trail Active", "سجل التدقيق التجريبي نشط", "All demo records are clearly marked is_demo=true.", "جميع السجلات التجريبية موسومة بوضوح."),
    ]
    for nid, uid, oid, cat, ten, tar, ben, bar in notif_specs:
        if db.get(Notification, nid) is None:
            db.add(
                Notification(
                    id=nid,
                    user_id=uid,
                    organization_id=oid,
                    category=cat.value,
                    title_en=ten,
                    title_ar=tar,
                    body_en=ben,
                    body_ar=bar,
                    is_read=False,
                    metadata_json={"is_demo": True},
                    is_demo=True,
                    created_at=now,
                )
            )
            counts["notifications"] += 1

    db.commit()
    return counts
