import io
import pytest
import numpy as np
import cv2
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text

from app.main import app
from app.database import Base, engine as async_engine, DATABASE_URL


@pytest.fixture(autouse=True)
def clean_db():
    sync_url = DATABASE_URL.replace("+aiosqlite", "")
    sync_engine = create_engine(sync_url)
    Base.metadata.create_all(sync_engine)
    with sync_engine.connect() as conn:
        conn.execute(text("DELETE FROM events"))
        conn.commit()
    yield
    sync_engine.dispose()


client = TestClient(app)


def test_health():
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


def test_create_event():
    body = {
        "timestamp": "2026-11-24T08:15:30Z",
        "type": "eyes_closed",
        "duration_seconds": 2.4,
    }
    response = client.post("/events", json=body)
    assert response.status_code == 201
    data = response.json()
    assert data["type"] == "eyes_closed"
    assert data["duration_seconds"] == 2.4
    assert "id" in data


def test_create_event_invalid_type():
    body = {
        "timestamp": "2026-11-24T08:15:30Z",
        "type": "invalid_type",
        "duration_seconds": 1.0,
    }
    response = client.post("/events", json=body)
    assert response.status_code == 422


def test_list_events_empty():
    response = client.get("/events")
    assert response.status_code == 200
    assert response.json() == []


def test_list_events_newest_first():
    old = {
        "timestamp": "2026-11-24T08:00:00Z",
        "type": "head_down",
        "duration_seconds": 3.0,
    }
    new = {
        "timestamp": "2026-11-24T09:00:00Z",
        "type": "eyes_closed",
        "duration_seconds": 1.5,
    }
    client.post("/events", json=old)
    client.post("/events", json=new)

    response = client.get("/events")
    data = response.json()
    assert len(data) == 2
    assert data[0]["type"] == "eyes_closed"
    assert data[1]["type"] == "head_down"


def test_analyze_no_face():
    img = np.zeros((100, 100, 3), dtype=np.uint8)
    _, buf = cv2.imencode(".jpg", img)
    response = client.post(
        "/analyze",
        files={"file": ("test.jpg", io.BytesIO(buf.tobytes()), "image/jpeg")},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["face_detected"] is False
