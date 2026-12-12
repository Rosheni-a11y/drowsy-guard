from contextlib import asynccontextmanager
from datetime import datetime
from enum import Enum
from typing import List

from fastapi import FastAPI, File, UploadFile
from pydantic import BaseModel
from sqlalchemy import select

from app.database import async_session, init_db, EventRecord


# --- Lifespan: runs on startup ---

@asynccontextmanager
async def lifespan(app: FastAPI):
    await init_db()
    yield


app = FastAPI(title="Drowsy Guard API", lifespan=lifespan)


# --- Pydantic models (for request/response validation) ---

class EventType(str, Enum):
    eyes_closed = "eyes_closed"
    head_down = "head_down"
    no_face = "no_face"
    yawning = "yawning"


class EventIn(BaseModel):
    timestamp: datetime
    type: EventType
    duration_seconds: float


class EventOut(EventIn):
    id: int


# --- Endpoints ---

@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/events", response_model=EventOut, status_code=201)
async def create_event(event: EventIn):
    async with async_session() as session:
        record = EventRecord(
            timestamp=event.timestamp,
            type=event.type.value,
            duration_seconds=event.duration_seconds,
        )
        session.add(record)
        await session.commit()
        await session.refresh(record)
        return EventOut(
            id=record.id,
            timestamp=record.timestamp,
            type=record.type,
            duration_seconds=record.duration_seconds,
        )


@app.get("/events", response_model=List[EventOut])
async def list_events():
    async with async_session() as session:
        result = await session.execute(
            select(EventRecord).order_by(EventRecord.timestamp.desc())
        )
        records = result.scalars().all()
        return [
            EventOut(
                id=r.id,
                timestamp=r.timestamp,
                type=r.type,
                duration_seconds=r.duration_seconds,
            )
            for r in records
        ]


@app.post("/analyze")
async def analyze_frame(file: UploadFile = File(...)):
    from app.analysis import analyze_frame as do_analysis
    image_bytes = await file.read()
    result = do_analysis(image_bytes)
    return result
