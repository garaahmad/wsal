"""Isolated recovery regressions; no live services or existing data are touched."""
import asyncio

import pytest
from alembic.config import Config
from fastapi.testclient import TestClient
from sqlalchemy import inspect, select

from alembic import command
from app.core.config import Settings
from app.core.database import Base, build_engine
from app.core.security import create_access_token, hash_password
from app.main import create_app
from app.models import AidRecord, Beneficiary, Organization, User
from app.schemas.ocr import ExtractedRecordFields
from app.services.duplicate_service import detect_duplicates_for_record
from app.services.gemini_ocr_service import (
    GeminiConfigurationError,
    GeminiInvalidJsonError,
    GoogleGeminiDocumentExtractor,
)


@pytest.fixture
def client():
    engine = build_engine('sqlite:///:memory:')
    app = create_app(settings=Settings(database_url='sqlite:///:memory:'), engine=engine,
                     auto_create_tables=True)
    with app.state.session_factory() as db:
        db.add_all([Organization(id='o1', code='ONE', name='One'),
                    Organization(id='o2', code='TWO', name='Two')])
        db.flush()
        for uid, role, org in [('admin', 'super_admin', None),
                               ('staff', 'field_worker', 'o1'),
                               ('other', 'field_worker', 'o2'),
                               ('unscoped', 'field_worker', None),
                               ('ben', 'beneficiary', 'o1')]:
            db.add(User(id=uid, full_name=uid, email=f'{uid}@example.org',
                        password_hash=hash_password('password123'), role=role,
                        organization_id=org, is_verified=True))
        db.flush()
        db.add_all([Beneficiary(id='b1', reference_code='AB1', organization_id='o1',
                               full_name='أحمد علي', normalized_name='احمد علي', user_id='ben'),
                    Beneficiary(id='b2', reference_code='AB2', organization_id='o2',
                                full_name='Other Person', normalized_name='other person')])
        db.commit()
    with TestClient(app) as c:
        yield c
    engine.dispose()


def auth(client, uid):
    with client.app.state.session_factory() as db:
        u = db.get(User, uid)
        token, _, _ = create_access_token(user_id=u.id, role=u.role,
                organization_id=u.organization_id, shelter_id=None,
                settings=client.app.state.settings)
    return {'Authorization': f'Bearer {token}'}


def test_auth_rotation_and_flutter_envelope(client):
    r = client.post('/api/v1/auth/login', json={'email': 'ben@example.org', 'password': 'password123'})
    assert r.status_code == 200
    body = r.json()
    assert {'user', 'access_token', 'refresh_token', 'expires_in', 'expires_at', 'token_type'} <= body.keys()
    assert body['user']['role'] == 'beneficiary'
    assert client.get('/api/v1/auth/me', headers=auth(client, 'ben')).json()['user']['id'] == 'ben'
    payload = {'refresh_token': body['refresh_token']}
    assert client.post('/api/v1/auth/refresh', json=payload).status_code == 200
    assert client.post('/api/v1/auth/refresh', json=payload).status_code == 401
    assert client.get('/api/v1/auth/me').status_code == 401


def test_unverified_staff_and_roles(client):
    r = client.post('/api/v1/auth/register', json={'full_name': 'Pending Staff', 'email': 'new@example.org',
        'password': 'password123', 'requested_role': 'field_worker', 'organization_id': 'o1'})
    assert r.status_code == 201
    assert client.get('/api/v1/beneficiaries', headers={'Authorization': 'Bearer '+r.json()['access_token']}).status_code == 403
    assert client.get('/api/v1/admin/dashboard', headers=auth(client, 'staff')).status_code == 403


def test_organization_isolation(client):
    r = client.get('/api/v1/beneficiaries', headers=auth(client, 'staff'))
    assert [b['id'] for b in r.json()['items']] == ['b1']
    assert client.get('/api/v1/beneficiaries/b2', headers=auth(client, 'staff')).status_code == 403
    assert client.get('/api/v1/families', headers=auth(client, 'unscoped')).json()['items'] == []
    assert client.get('/api/v1/needs', headers=auth(client, 'unscoped')).json()['items'] == []
    assert client.post('/api/v1/duplicates/check', headers=auth(client, 'unscoped'), json={'full_name': 'Other Person'}).status_code == 403


def test_aid_transaction_and_duplicate_guard(client):
    payload = {'beneficiary_id': 'b1', 'aid_category': 'food', 'quantity': 1, 'unit': 'box'}
    headers = auth(client, 'staff')
    assert client.post('/api/v1/aid-records', headers=headers, json=payload).status_code == 201
    assert client.post('/api/v1/aid-records', headers=headers, json=payload).status_code == 409
    with client.app.state.session_factory() as db:
        assert len(db.scalars(select(AidRecord)).all()) == 1
    assert client.post('/api/v1/aid-records', headers=headers, json={**payload, 'beneficiary_id':'b2'}).status_code == 403
    assert client.post('/api/v1/aid-records', headers=headers, json={**payload, 'need_id':'missing'}).status_code == 422


def test_complaint_privacy(client):
    r = client.post('/api/v1/complaints/anonymous', json={'category':'other', 'subject':'Private issue', 'description':'Confidential narrative text'})
    assert r.status_code == 201
    body = client.get('/api/v1/complaints/track/'+r.json()['tracking_reference']).json()
    assert not {'subject','description','submitted_by_user_id'} & body.keys()
    assert client.get('/api/v1/admin/complaints/confidential', headers=auth(client,'staff')).status_code == 403
    admin_view = client.get('/api/v1/admin/complaints/confidential', headers=auth(client,'admin')).json()
    assert admin_view['items'][0]['submitted_by_user_id'] is None


def test_arabic_duplicates():
    warnings = detect_duplicates_for_record(ExtractedRecordFields(full_name='أحمد علي'),
               [{'id':'existing', 'full_name':'احمد علي'}])
    assert warnings and warnings[0].auto_merge_allowed is False


def test_gemini_failures():
    extractor = GoogleGeminiDocumentExtractor(Settings())
    with pytest.raises(GeminiConfigurationError):
        asyncio.run(extractor.extract_document(file_bytes=b'%PDF-', mime_type='application/pdf'))
    with pytest.raises(GeminiInvalidJsonError):
        extractor.validate_raw_response('invalid-json')


def test_formatter_fallback(client):
    r = client.post('/api/v1/ai/complaints/format', headers=auth(client, 'ben'), json={'raw_text':'Please review this complaint'})
    assert r.status_code == 200
    assert r.json()['review_required'] and not r.json()['ai_assisted']


def test_migration_roundtrip(tmp_path, monkeypatch):
    # Isolated SQLite file; never uses the configured application database.
    monkeypatch.setenv('DATABASE_URL', 'sqlite:///'+str(tmp_path/'migration.db'))
    cfg = Config('alembic.ini')
    command.upgrade(cfg, 'head')
    e = build_engine('sqlite:///'+str(tmp_path/'migration.db'))
    assert set(Base.metadata.tables) <= set(inspect(e).get_table_names())
    command.downgrade(cfg, 'base')
    assert not (set(Base.metadata.tables) & set(inspect(e).get_table_names()))
    command.upgrade(cfg, 'head')
    e.dispose()


def test_openapi_contract(client):
    schema = client.get('/openapi.json').json()
    assert '/api/v1/ocr/jobs/{job_id}/approve' in schema['paths']
    assert '/api/v1/auth/login' in schema['paths']
    r = client.post('/api/v1/auth/login', json={})
    assert r.status_code == 422 and {'message','code','errors'} <= r.json().keys()


def test_unscoped_exports_and_analytics_denied(client):
    for url in ['/api/v1/exports/aid-records.pdf', '/api/v1/statistics']:
        assert client.get(url, headers=auth(client, 'unscoped')).status_code == 403
    assert client.get('/api/v1/dashboard/summary', headers=auth(client,'ben')).status_code == 403
    r = client.get('/api/v1/exports/aid-records.pdf', headers=auth(client,'staff'))
    assert r.status_code == 200 and r.content.startswith(b'%PDF-')


def test_qr_scope(client):
    r = client.get('/api/v1/qr/beneficiary-token', headers=auth(client,'ben'))
    assert r.status_code == 200
    token = r.json()['token']
    assert client.post('/api/v1/qr/verify', headers=auth(client,'staff'), json={'token':token}).json()['valid']
    assert client.post('/api/v1/qr/verify', headers=auth(client,'other'), json={'token':token}).status_code == 403


def test_registered_module_reads(client):
    headers = auth(client, 'admin')
    for path in ['organizations', 'shelters', 'families', 'needs', 'service-requests',
                 'aid-records', 'referrals', 'field-visits', 'opportunities',
                 'notifications', 'duplicates/warnings', 'statistics', 'admin/dashboard']:
        response = client.get('/api/v1/'+path, headers=headers)
        assert response.status_code == 200, (path, response.text)
