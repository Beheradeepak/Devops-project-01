"""
FastAPI Backend - Notification Service
POST /notify/            → enqueues a Celery task
GET  /task_status/{id}  → returns task status / result
"""

import os
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from celery.result import AsyncResult

from worker import celery_app, send_notification

# ── Configuration from environment variables ──────────────────────────────────
ALLOWED_ORIGINS = os.getenv("ALLOWED_ORIGINS", "*").split(",")

# ── App setup ─────────────────────────────────────────────────────────────────
app = FastAPI(
    title="Notification Service",
    description="FastAPI + Celery background task demo",
    version="1.0.0",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=ALLOWED_ORIGINS,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ── Schemas ───────────────────────────────────────────────────────────────────
class NotifyRequest(BaseModel):
    message: str = "Hello, World!"
    recipient: str = "user@example.com"


class TaskResponse(BaseModel):
    task_id: str
    status: str


class TaskStatusResponse(BaseModel):
    task_id: str
    status: str
    result: object | None = None
    error: str | None = None


# ── Routes ────────────────────────────────────────────────────────────────────
@app.get("/health")
async def health_check():
    """Liveness probe endpoint."""
    return {"status": "ok", "service": "notification-api"}


@app.post("/notify/", response_model=TaskResponse, status_code=202)
async def notify(payload: NotifyRequest):
    """Enqueue a notification task and return its task_id immediately."""
    task = send_notification.delay(payload.message, payload.recipient)
    return TaskResponse(task_id=task.id, status="queued")


@app.get("/task_status/{task_id}", response_model=TaskStatusResponse)
async def get_task_status(task_id: str):
    """Poll for the status / result of a previously enqueued task."""
    result = AsyncResult(task_id, app=celery_app)

    if result.state == "PENDING":
        return TaskStatusResponse(task_id=task_id, status="pending")

    if result.state == "STARTED":
        return TaskStatusResponse(task_id=task_id, status="in_progress")

    if result.state == "SUCCESS":
        return TaskStatusResponse(
            task_id=task_id,
            status="completed",
            result=result.result,
        )

    if result.state == "FAILURE":
        return TaskStatusResponse(
            task_id=task_id,
            status="failed",
            error=str(result.result),
        )

    # RETRY / REVOKED / custom states
    return TaskStatusResponse(task_id=task_id, status=result.state.lower())
