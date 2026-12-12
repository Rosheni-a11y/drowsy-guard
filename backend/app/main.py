from datetime import datetime
from enum import Enum
from typing import List

from fastapi import FastAPI, File, UploadFile
from pydantic import BaseModel

app = FastAPI(title="Drowsy Guard API")


# --- Models ---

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


# --- In-memory storage ---

events: List[EventOut] = []
next_id: int = 1


# --- Endpoints ---

@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/events", response_model=EventOut, status_code=201)
def create_event(event: EventIn):
    global next_id
    saved = EventOut(id=next_id, **event.model_dump())
    events.append(saved)
    next_id += 1
    return saved


@app.get("/events", response_model=List[EventOut])
def list_events():
    return sorted(events, key=lambda e: e.timestamp, reverse=True)


@app.post("/analyze")
async def analyze_frame(file: UploadFile = File(...)):
    from app.analysis import analyze_frame as do_analysis
    image_bytes = await file.read()
    result = do_analysis(image_bytes)
    return result