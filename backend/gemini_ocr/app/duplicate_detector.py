"""Duplicate detection comparing Gemini-extracted records against AccessBridge records.

POLICY:
- Identifies exact beneficiary reference matches, similar names (Arabic-aware),
  similar family information, and potential duplicate aid records.
- NEVER automatically merges records (`auto_merge_allowed = False`).
"""

from __future__ import annotations

import re
import uuid
from datetime import date, datetime
from difflib import SequenceMatcher
from typing import Any

from .schemas import (
    DuplicateMatchReason,
    DuplicateWarningSchema,
    ExtractedRecordFields,
)

_ARABIC_DIACRITICS_RE = re.compile(r"[\u064B-\u065F\u0670\u0640]")
_WHITESPACE_RE = re.compile(r"\s+")
_NON_DIGIT_RE = re.compile(r"\D+")


def normalize_name_for_matching(value: str | None) -> str:
    """Normalizes Arabic and Latin names ONLY for similarity comparison.

    Original Arabic spellings are NEVER altered in stored extracted records.
    """
    if not value:
        return ""
    text = value.strip().lower()
    text = _ARABIC_DIACRITICS_RE.sub("", text)
    # Standard Arabic character normalization for fuzzy comparison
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


def _parse_iso_date(raw: str | None) -> date | None:
    if not raw:
        return None
    try:
        return datetime.fromisoformat(raw.strip()[:10]).date()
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


def detect_duplicates_for_record(
    candidate: ExtractedRecordFields,
    existing_records: list[dict[str, Any]],
    *,
    aid_window_days: int = 14,
) -> list[DuplicateWarningSchema]:
    """Compares one extracted record against existing AccessBridge records."""
    warnings: list[DuplicateWarningSchema] = []

    cand_ref = (candidate.beneficiary_reference or "").strip().lower()
    cand_phone = normalize_phone(candidate.phone_number)
    cand_shelter = normalize_name_for_matching(candidate.shelter)
    cand_aid = (candidate.aid_category or "").strip().lower()
    cand_aid_date = _parse_iso_date(candidate.aid_delivery_date)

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

        # 1. Potential duplicate aid (same beneficiary/name + same aid category within window)
        is_same_person_signal = ref_match or name_score >= 0.80 or phone_match
        if is_same_person_signal and cand_aid and ex_aid and cand_aid == ex_aid:
            within_window = True
            if cand_aid_date and ex_aid_date:
                within_window = abs((cand_aid_date - ex_aid_date).days) <= aid_window_days
            if within_window:
                matched_fields = ["aid_category"]
                if ref_match:
                    matched_fields.append("beneficiary_reference")
                if name_score >= 0.80:
                    matched_fields.append("full_name")
                if cand_aid_date and ex_aid_date:
                    matched_fields.append("aid_delivery_date")
                score = 0.98 if ref_match else round(max(0.85, name_score), 3)
                warnings.append(
                    DuplicateWarningSchema(
                        warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                        reason=DuplicateMatchReason.POTENTIAL_DUPLICATE_AID,
                        existing_record_id=existing_id,
                        existing_display_name=ex_name,
                        existing_beneficiary_reference=existing.get(
                            "beneficiary_reference"
                        ),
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
            warnings.append(
                DuplicateWarningSchema(
                    warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                    reason=DuplicateMatchReason.EXACT_BENEFICIARY_REFERENCE,
                    existing_record_id=existing_id,
                    existing_display_name=ex_name,
                    existing_beneficiary_reference=existing.get(
                        "beneficiary_reference"
                    ),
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

        # 3. Similar name match (Arabic & English)
        if name_score >= 0.78:
            matched_fields = ["full_name"]
            if shelter_match:
                matched_fields.append("shelter")
            if family_size_match:
                matched_fields.append("family_size")
            if phone_match:
                matched_fields.append("phone_number")
            warnings.append(
                DuplicateWarningSchema(
                    warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                    reason=DuplicateMatchReason.SIMILAR_NAME,
                    existing_record_id=existing_id,
                    existing_display_name=ex_name,
                    existing_beneficiary_reference=existing.get(
                        "beneficiary_reference"
                    ),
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

        # 4. Similar family information (phone match OR shelter + family size)
        if phone_match or (shelter_match and family_size_match):
            matched_fields = []
            if phone_match:
                matched_fields.append("phone_number")
            if shelter_match:
                matched_fields.append("shelter")
            if family_size_match:
                matched_fields.append("family_size")
            score = 0.88 if phone_match else 0.76
            warnings.append(
                DuplicateWarningSchema(
                    warning_id=f"dup-{uuid.uuid4().hex[:12]}",
                    reason=DuplicateMatchReason.SIMILAR_FAMILY_INFO,
                    existing_record_id=existing_id,
                    existing_display_name=ex_name,
                    existing_beneficiary_reference=existing.get(
                        "beneficiary_reference"
                    ),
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
