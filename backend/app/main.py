from contextlib import asynccontextmanager
from datetime import datetime
from enum import Enum
from typing import List, Optional

from fastapi import FastAPI, File, HTTPException, UploadFile
from pydantic import BaseModel
from sqlalchemy import select
from sqlalchemy.orm import selectinload

from app.database import async_session, init_db, EventRecord, TripRecord


# --- Lifespan: runs on startup ---

@asynccontextmanager
async def lifespan(app: FastAPI):
    await init_db()
    yield


app = FastAPI(title="Drowsy Guard API", lifespan=lifespan)


# --- Pydantic models ---

class EventType(str, Enum):
    eyes_closed = "eyes_closed"
    head_down = "head_down"
    head_tilt = "head_tilt"
    head_turn = "head_turn"
    no_face = "no_face"
    yawning = "yawning"


class EventIn(BaseModel):
    timestamp: datetime
    type: EventType
    duration_seconds: float
    trip_id: Optional[int] = None


class EventOut(BaseModel):
    id: int
    timestamp: datetime
    type: str
    duration_seconds: float
    trip_id: Optional[int] = None


class TripOut(BaseModel):
    id: int
    start_time: datetime
    end_time: Optional[datetime] = None
    events: List[EventOut] = []


# --- Endpoints ---

@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/trips", response_model=TripOut, status_code=201)
async def start_trip():
    async with async_session() as session:
        trip = TripRecord(start_time=datetime.utcnow())
        session.add(trip)
        await session.commit()
        await session.refresh(trip)
        return TripOut(id=trip.id, start_time=trip.start_time)


@app.patch("/trips/{trip_id}", response_model=TripOut)
async def end_trip(trip_id: int):
    async with async_session() as session:
        trip = await session.get(TripRecord, trip_id)
        if not trip:
            raise HTTPException(status_code=404, detail="Trip not found")
        trip.end_time = datetime.utcnow()
        await session.commit()
        await session.refresh(trip)
        return TripOut(
            id=trip.id,
            start_time=trip.start_time,
            end_time=trip.end_time,
        )


@app.get("/trips", response_model=List[TripOut])
async def list_trips():
    async with async_session() as session:
        result = await session.execute(
            select(TripRecord)
            .options(selectinload(TripRecord.events))
            .order_by(TripRecord.start_time.desc())
        )
        trips = result.scalars().all()
        return [
            TripOut(
                id=t.id,
                start_time=t.start_time,
                end_time=t.end_time,
                events=[
                    EventOut(
                        id=e.id,
                        timestamp=e.timestamp,
                        type=e.type,
                        duration_seconds=e.duration_seconds,
                        trip_id=e.trip_id,
                    )
                    for e in sorted(t.events, key=lambda e: e.timestamp, reverse=True)
                ],
            )
            for t in trips
        ]


@app.post("/events", response_model=EventOut, status_code=201)
async def create_event(event: EventIn):
    async with async_session() as session:
        record = EventRecord(
            timestamp=event.timestamp,
            type=event.type.value,
            duration_seconds=event.duration_seconds,
            trip_id=event.trip_id,
        )
        session.add(record)
        await session.commit()
        await session.refresh(record)
        return EventOut(
            id=record.id,
            timestamp=record.timestamp,
            type=record.type,
            duration_seconds=record.duration_seconds,
            trip_id=record.trip_id,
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
                trip_id=r.trip_id,
            )
            for r in records
        ]


@app.post("/analyze")
async def analyze_frame(file: UploadFile = File(...)):
    from app.analysis import analyze_frame as do_analysis
    image_bytes = await file.read()
    result = do_analysis(image_bytes)
    return result
