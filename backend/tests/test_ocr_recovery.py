from datetime import timedelta

from sqlalchemy import select
from test_recovery import auth, client  # noqa: F401

from app.core.security import utc_now
from app.models import Beneficiary, OcrExtractedRecord, OcrJob


def test_ocr_requires_approval_and_imports_once(client):  # noqa: F811
    with client.app.state.session_factory() as db:
        db.add(OcrJob(job_id='job', organization_id='o1', created_by_user_id='staff',
            file_name='synthetic.pdf', mime_type='application/pdf', size_bytes=5,
            model_used='test', retention_expires_at=utc_now()+timedelta(hours=1),
            consent_confirmed=True))
        db.flush()
        db.add(OcrExtractedRecord(record_id='row', job_id='job', organization_id='o1',
            fields_json={'full_name':'Synthetic Person'}, verification_state='human_verified'))
        db.commit()
    url = '/api/v1/ocr/jobs/job/approve'
    assert client.post(url, headers=auth(client,'other'), json={'human_approved':True}).status_code == 403
    assert client.post(url, headers=auth(client,'staff'), json={'human_approved':False}).status_code == 400
    r = client.post(url, headers=auth(client,'staff'), json={'human_approved':True})
    assert r.status_code == 200, r.text
    assert r.json()['imported_count'] == 1
    assert client.post(url, headers=auth(client,'staff'), json={'human_approved':True}).status_code == 422
    with client.app.state.session_factory() as db:
        assert len(db.scalars(select(Beneficiary).where(Beneficiary.source_ocr_job_id=='job')).all()) == 1
