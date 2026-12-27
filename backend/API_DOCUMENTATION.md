# AccessBridge API

Generated from registered FastAPI routes. See `openapi.json` for exact request, response, enum and validation schemas.

Authentication uses `Authorization: Bearer <access_token>`. Staff accounts require administrator verification. Organization-owned resources are scoped to the authenticated organization; super administrators have global access.

Lists generally use `limit` (1–200) and `offset`, returning `items`, `total`, `limit`, `offset`. Errors return `code`, `message`, `detail` and optional field `errors`.

| Method | Path | Operation |
| --- | --- | --- |
| GET | `/health` | Health |
| GET | `/health/ready` | Readiness |
| POST | `/api/v1/auth/register` | Register |
| POST | `/api/v1/auth/login` | Login |
| POST | `/api/v1/auth/refresh` | Refresh Tokens |
| POST | `/api/v1/auth/logout` | Logout |
| GET | `/api/v1/auth/me` | Get Me |
| GET | `/api/v1/profile` | Get Profile |
| PATCH | `/api/v1/profile` | Update Profile |
| GET | `/api/v1/organizations` | List Organizations |
| POST | `/api/v1/organizations` | Create Organization |
| GET | `/api/v1/shelters` | List Shelters |
| POST | `/api/v1/shelters` | Create Shelter |
| GET | `/api/v1/organization/services` | List Organization Services |
| POST | `/api/v1/organization/services` | Create Organization Service |
| PATCH | `/api/v1/organization/services/{service_id}` | Toggle Organization Service |
| GET | `/api/v1/organization/dashboard` | Organization Dashboard |
| GET | `/api/v1/shelter-manager/dashboard` | Shelter Manager Dashboard |
| GET | `/api/v1/locations/operational` | List Operational Locations |
| GET | `/api/v1/map/locations` | List Operational Locations |
| POST | `/api/v1/beneficiaries` | Register Beneficiary |
| GET | `/api/v1/beneficiaries` | List Beneficiaries |
| POST | `/api/v1/beneficiaries/register` | Register Beneficiary |
| GET | `/api/v1/beneficiaries/me/dashboard` | Beneficiary Me Dashboard |
| GET | `/api/v1/beneficiaries/me/aid-history` | Beneficiary Me Aid History |
| GET | `/api/v1/beneficiaries/{beneficiary_id}` | Get Beneficiary |
| GET | `/api/v1/families` | List Families |
| POST | `/api/v1/families` | Create Family |
| GET | `/api/v1/needs` | List Needs |
| POST | `/api/v1/needs` | Create Need |
| GET | `/api/v1/needs/{need_id}` | Get Need |
| PATCH | `/api/v1/needs/{need_id}` | Update Need Status |
| POST | `/api/v1/needs/{need_id}/claim` | Claim Need |
| GET | `/api/v1/service-requests` | List Service Requests |
| POST | `/api/v1/service-requests` | Create Service Request |
| GET | `/api/v1/service-requests/{request_id}` | Get Service Request |
| PATCH | `/api/v1/service-requests/{request_id}` | Update Service Request |
| GET | `/api/v1/aid-records` | List Aid Records |
| POST | `/api/v1/aid-records` | Record Aid Distribution |
| GET | `/api/v1/aid-distributions` | List Aid Records |
| POST | `/api/v1/aid-distributions` | Record Aid Distribution |
| GET | `/api/v1/duplicates/warnings` | List Duplicate Warnings |
| POST | `/api/v1/duplicates/check` | Check Duplicates |
| POST | `/api/v1/shelter-manager/duplicates/{warning_id}/resolve` | Review Duplicate Warning |
| POST | `/api/v1/duplicates/warnings/{warning_id}/review` | Review Duplicate Warning |
| POST | `/api/v1/complaints/anonymous` | Submit Anonymous Complaint |
| GET | `/api/v1/complaints/track/{tracking_reference}` | Track Complaint |
| POST | `/api/v1/complaints` | Submit Confidential Complaint |
| GET | `/api/v1/complaints/mine` | List My Complaints |
| POST | `/api/v1/ai/complaints/format` | Format Complaint Draft |
| GET | `/api/v1/referrals` | List Referrals |
| POST | `/api/v1/referrals` | Create Referral |
| PATCH | `/api/v1/referrals/{referral_id}/status` | Update Referral Status |
| PATCH | `/api/v1/organization/referrals/{referral_id}/status` | Update Referral Status |
| GET | `/api/v1/field-visits` | List Field Visits |
| POST | `/api/v1/field-visits` | Create Field Visit |
| PATCH | `/api/v1/field-visits/{visit_id}/decision` | Decide Field Visit |
| POST | `/api/v1/admin/field-visits/{visit_id}/decision` | Decide Field Visit |
| GET | `/api/v1/opportunities` | List Opportunities |
| POST | `/api/v1/opportunities` | Create Opportunity |
| POST | `/api/v1/opportunities/{opportunity_id}/open-intent` | Record Opportunity Open Intent |
| GET | `/api/v1/notifications` | List Notifications |
| PATCH | `/api/v1/notifications/{notification_id}/read` | Mark Notification Read |
| POST | `/api/v1/notifications/read-all` | Mark All Notifications Read |
| POST | `/api/v1/notifications/devices` | Register Push Device |
| GET | `/api/v1/qr/beneficiary-token` | Get My Beneficiary Qr Token |
| POST | `/api/v1/qr/token` | Issue Qr Token |
| POST | `/api/v1/qr/verify` | Verify Qr Token |
| GET | `/api/v1/dashboard/summary` | Dashboard Summary |
| GET | `/api/v1/analytics/coverage` | Coverage Analytics |
| GET | `/api/v1/statistics` | Coverage Analytics |
| GET | `/api/v1/exports/aid-records.pdf` | Export Aid Records Pdf |
| GET | `/api/v1/exports/beneficiaries.pdf` | Export Beneficiaries Pdf |
| GET | `/api/v1/exports/summary.pdf` | Export Summary Pdf |
| GET | `/api/v1/admin/dashboard` | Admin Dashboard |
| GET | `/api/v1/admin/complaints/confidential` | List Confidential Complaints |
| PATCH | `/api/v1/admin/complaints/{complaint_id}` | Update Complaint Status |
| PATCH | `/api/v1/admin/organizations/{org_id}/status` | Update Organization Status |
| PATCH | `/api/v1/admin/users/{user_id}/verify` | Verify User Account |
| GET | `/api/v1/admin/audit-logs` | List Audit Logs |
| POST | `/api/v1/ocr/extract` | Extract Document |
| GET | `/api/v1/ocr/jobs/{job_id}` | Get Ocr Job |
| GET | `/api/v1/ocr/jobs/{job_id}/records` | Get Ocr Job Records |
| PATCH | `/api/v1/ocr/jobs/{job_id}/records/{record_id}` | Patch Ocr Record |
| POST | `/api/v1/ocr/jobs/{job_id}/approve` | Approve Ocr Job |
| POST | `/api/v1/ocr/jobs/{job_id}/cancel` | Cancel Ocr Job |
| POST | `/api/v1/ocr/retention/purge` | Purge Expired Ocr Documents |

## Verification limits

Route registration does not establish end-to-end correctness. Isolated tests cover selected workflows. PostgreSQL migration execution, concurrency and live Gemini integration remain unverified.
