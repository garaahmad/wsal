"""Unified Arabic-aware & English duplicate detection service.

POLICY:
- Detects exact beneficiary reference matches, similar Arabic/English names,
  similar household/family details (phone or shelter + family size), and
  potential duplicate aid deliveries within a rolling window.
- NEVER automatically merges records (`auto_merge_allowed = False`).
"""

from __future__ import annotations

import re
import uuid
from datetime import date, datetime
from difflib import SequenceMatcher
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..models.beneficiary import Beneficiary, Family
from ..models.enums import DuplicateReason
from ..models.operations import AidRecord, DuplicateWarningRecord
from ..models.organization import Shelter
from ..schemas.ocr import ExtractedRecordFields, OcrDuplicateWarningSchema

_ARABIC_DIACRITICS_RE = re.compile(r"[\u064B-\u065F\u0670\u0640]")
_WHITESPACE_RE = re.compile(r"\s+")
_NON_DIGIT_RE = re.compile(r"\D+")


def normalize_name_for_matching(value: str | None) -> str:
    """Normalizes Arabic and Latin names ONLY for similarity comparison.

    Original Arabic spellings are NEVER altered in persisted records.
    """
    if not value:
        return ""
    text = value.strip().lower()
    text = _ARABIC_DIACRITICS_RE.sub("", text)
    text = (
        text.replace("أ", "ا")
        .replace("إ", "ا")
        .replace("آ", "ا")
        .replace("ة", "ه")
        .replace("ى", "ي")
        .replace("ؤ", "و")
        .replace("ئ", "ي")
    )
    text = _WHITESPACE_RE.sub(" ", text).strip()
    return text


def normalize_phone(value: str | None) -> str:
    if not value:
        return ""
    digits = _NON_DIGIT_RE.sub("", value)
    if digits.startswith("00970"):
        digits = digits[5:]
    elif digits.startswith("970") or digits.startswith("972"):
        digits = digits[3:]
    elif digits.startswith("0") and len(digits) == 10:
        digits = digits[1:]
    return digits


def _parse_iso_date(raw: str | date | None) -> date | None:
    if raw is None:
        return None
    if isinstance(raw, date) and not isinstance(raw, datetime):
        return raw
    if isinstance(raw, datetime):
        return raw.date()
    try:
        return datetime.fromisoformat(str(raw).strip()[:10]).date()
    except ValueError:
        return None


def _name_similarity(a: str | None, b: str | None) -> float:
    na = normalize_name_for_matching(a)
    nb = normalize_name_for_matching(b)
    if not na or not nb:
        return 0.0
    if na == nb:
        return 1.0
    return SequenceMatcher(None, na, nb).ratio()


def load_org_comparison_records(
    db: Session,
    *,
    organization_id: str | None,
    exclude_beneficiary_id: str | None = None,
) -> list[dict[str, Any]]:
    """Loads existing beneficiaries, families, and aid deliveries for org-scoped duplicate checks."""
    stmt = select(Beneficiary)
    if organization_id is not None:
        stmt = stmt.where(Beneficiary.organization_id == organization_id)
    if exclude_beneficiary_id is not None:
        stmt = stmt.where(Beneficiary.id != exclude_beneficiary_id)

    beneficiaries = list(db.scalars(stmt).all())
    if not beneficiaries:
        return []

    ben_ids = [b.id for b in beneficiaries]
    shelter_ids = {b.shelter_id for b in beneficiaries if b.shelter_id}
    shelters_by_id: dict[str, str] = {}
    if shelter_ids:
        for sh in db.scalars(select(Shelter).where(Shelter.id.in_(shelter_ids))).all():
            shelters_by_id[sh.id] = sh.name

    families_by_ben: dict[str, Family] = {}
    for fam in db.scalars(select(Family).where(Family.beneficiary_id.in_(ben_ids))).all():
        families_by_ben.setdefault(fam.beneficiary_id, fam)

    aid_by_ben: dict[str, list[AidRecord]] = {}
    for aid in db.scalars(select(AidRecord).where(AidRecord.beneficiary_id.in_(ben_ids))).all():
        aid_by_ben.setdefault(aid.beneficiary_id, []).append(aid)

    records: list[dict[str, Any]] = []
    for ben in beneficiaries:
        fam = families_by_ben.get(ben.id)
        shelter_name = shelters_by_id.get(ben.shelter_id or "") if ben.shelter_id else None
        base_entry = {
            "id": ben.id,
            "full_name": ben.full_name,
            "beneficiary_reference": ben.reference_code,
            "phone_number": ben.phone_number,
            "shelter": shelter_name,
            "family_size": fam.household_size if fam else None,
            "aid_category": None,
            "aid_delivery_date": None,
        }
        aid_list = aid_by_ben.get(ben.id, [])
        if not aid_list:
            records.append(base_entry)
        else:
            for aid in aid_list:
                records.append(
                    {
                        **base_entry,
                        "id": ben.id,
                        "aid_record_id": aid.id,
                        "aid_category": aid.aid_category,
                        "aid_delivery_date": aid.delivery_date.isoformat(),
                    }
                )
    return records


def detect_duplicates_for_record(
    candidate: ExtractedRecordFields,
    existing_records: list[dict[str, Any]],
    *,
    aid_window_days: int = 14,
) -> list[OcrDuplicateWarningSchema]:
    """Compares one candidate record against existing AccessBridge records."""
    warnings: list[OcrDuplicateWarningSchema] = []

    cand_ref = (candidate.beneficiary_reference or "").strip().lower()
    cand_phone = normalize_phone(candidate.phone_number)
    cand_shelter = normalize_name_for_matching(candidate.shelter)
    cand_aid = (candidate.aid_category or "").strip().lower()
    cand_aid_date = _parse_iso_date(candidate.aid_delivery_date)

    seen_pairs: set[tuple[str, str]] = set()

    for existing in existing_records:
        existing_id = str(existing["id"])
        ex_ref = str(existing.get("beneficiary_reference") or "").strip().lower()
        ex_name = existing.get("full_name")
        ex_phone = normalize_phone(existing.get("phone_number"))
        ex_shelter = normalize_name_for_matching(existing.get("shelter"))
        ex_family_size = existing.get("family_size")
        ex_aid = str(existing.get("aid_category") or "").strip().lower()
        ex_aid_date = _parse_iso_date(existing.get("aid_delivery_date"))

        ref_match = bool(cand_ref and ex_ref and cand_ref == ex_ref)
        name_score = _name_similarity(candidate.full_name, ex_name)
        phone_match = bool(cand_phone and ex_phone and cand_phone == ex_phone)
        shelter_match = bool(cand_shelter and ex_shelter and cand_shelter == ex_shelter)
        family_size_match = (
            candidate.family_size is not None
            and ex_family_size is not None
            and int(candidate.family_size) == int(ex_family_size)
        )

        # 1. Potential duplicate aid delivery
        is_same_person_signal = ref_match or name_score >= 0.80 or phone_match
        if is_same_person_signal and cand_aid and ex_aid and cand_aid == ex_aid:
            within_window = True
            if cand_aid_date and ex_aid_date:
                within_window = abs((cand_aid_date - ex_aid_date).days) <= aid_window_days
            if within_window:
                pair_key = (existing_id, DuplicateReason.POTENTIAL_DUPLICATE_AID.value)
                if pair_key not in seen_pairs:
                    seen_pairs.add(pair_key)
                    matched_fields = ["aid_category"]
                    if ref_match:
                        matched_fields.append("beneficiary_reference")
                    if name_score >= 0.80:
                        matched_fields.append("full_name")
                    if cand_aid_date and ex_aid_date:
                        matched_fields.append("aid_delivery_date")
                    score = 0.98 if ref_match else round(max(0.85, name_score), 3)
                    warnings.append(
                        OcrDuplicateWarningSchema(
                            warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                            reason=DuplicateReason.POTENTIAL_DUPLICATE_AID,
                            existing_record_id=existing_id,
                            existing_display_name=ex_name,
                            existing_beneficiary_reference=existing.get("beneficiary_reference"),
                            existing_shelter=existing.get("shelter"),
                            existing_aid_category=existing.get("aid_category"),
                            existing_aid_delivery_date=existing.get("aid_delivery_date"),
                            matched_fields=matched_fields,
                            match_score=min(1.0, score),
                            summary=(
                                "Potential duplicate humanitarian aid delivery detected for "
                                "this beneficiary and aid category. Review required — no auto-merge."
                            ),
                            auto_merge_allowed=False,
                        )
                    )
                continue

        # 2. Exact beneficiary reference match
        if ref_match:
            pair_key = (existing_id, DuplicateReason.EXACT_BENEFICIARY_REFERENCE.value)
            if pair_key not in seen_pairs:
                seen_pairs.add(pair_key)
                warnings.append(
                    OcrDuplicateWarningSchema(
                        warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                        reason=DuplicateReason.EXACT_BENEFICIARY_REFERENCE,
                        existing_record_id=existing_id,
                        existing_display_name=ex_name,
                        existing_beneficiary_reference=existing.get("beneficiary_reference"),
                        existing_shelter=existing.get("shelter"),
                        existing_aid_category=existing.get("aid_category"),
                        existing_aid_delivery_date=existing.get("aid_delivery_date"),
                        matched_fields=["beneficiary_reference"],
                        match_score=1.0,
                        summary=(
                            "Exact beneficiary reference already exists in AccessBridge. "
                            "Manual verification required — records are never auto-merged."
                        ),
                        auto_merge_allowed=False,
                    )
                )
            continue

        # 3. Similar Arabic or English name match
        if name_score >= 0.78:
            pair_key = (existing_id, DuplicateReason.SIMILAR_NAME.value)
            if pair_key not in seen_pairs:
                seen_pairs.add(pair_key)
                matched_fields = ["full_name"]
                if shelter_match:
                    matched_fields.append("shelter")
                if family_size_match:
                    matched_fields.append("family_size")
                if phone_match:
                    matched_fields.append("phone_number")
                warnings.append(
                    OcrDuplicateWarningSchema(
                        warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                        reason=DuplicateReason.SIMILAR_NAME,
                        existing_record_id=existing_id,
                        existing_display_name=ex_name,
                        existing_beneficiary_reference=existing.get("beneficiary_reference"),
                        existing_shelter=existing.get("shelter"),
                        existing_aid_category=existing.get("aid_category"),
                        existing_aid_delivery_date=existing.get("aid_delivery_date"),
                        matched_fields=matched_fields,
                        match_score=round(min(1.0, name_score), 3),
                        summary=(
                            "Similar beneficiary name found in existing records. "
                            "Verify whether this is the same individual — no auto-merge."
                        ),
                        auto_merge_allowed=False,
                    )
                )
            continue

        # 4. Similar family details (phone OR shelter + family size)
        if phone_match or (shelter_match and family_size_match):
            pair_key = (existing_id, DuplicateReason.SIMILAR_FAMILY_INFO.value)
            if pair_key not in seen_pairs:
                seen_pairs.add(pair_key)
                matched_fields = []
                if phone_match:
                    matched_fields.append("phone_number")
                if shelter_match:
                    matched_fields.append("shelter")
                if family_size_match:
                    matched_fields.append("family_size")
                score = 0.88 if phone_match else 0.76
                warnings.append(
                    OcrDuplicateWarningSchema(
                        warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                        reason=DuplicateReason.SIMILAR_FAMILY_INFO,
                        existing_record_id=existing_id,
                        existing_display_name=ex_name,
                        existing_beneficiary_reference=existing.get("beneficiary_reference"),
                        existing_shelter=existing.get("shelter"),
                        existing_aid_category=existing.get("aid_category"),
                        existing_aid_delivery_date=existing.get("aid_delivery_date"),
                        matched_fields=matched_fields,
                        match_score=score,
                        summary=(
                            "Similar household details (phone or shelter & family size) "
                            "matched an existing record. Manual review required."
                        ),
                        auto_merge_allowed=False,
                    )
                )

    warnings.sort(key=lambda w: w.match_score, reverse=True)
    return warnings


def persist_duplicate_warnings(
    db: Session,
    *,
    organization_id: str | None,
    entity_type: str,
    source_entity_id: str,
    warnings: list[OcrDuplicateWarningSchema],
) -> list[DuplicateWarningRecord]:
    created: list[DuplicateWarningRecord] = []
    for item in warnings:
        rec = DuplicateWarningRecord(
            id=item.warning_id,
            organization_id=organization_id,
            entity_type=entity_type,
            source_entity_id=source_entity_id,
            matched_entity_id=item.existing_record_id,
            reason=item.reason.value,
            matched_fields=item.matched_fields,
            match_score=item.match_score,
            summary=item.summary,
        )
        db.add(rec)
        created.append(rec)
    return created
