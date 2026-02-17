"""
Celery Worker - Background Task Processor
Reads broker / backend URLs from environment variables so the same image
works locally (docker-compose) and in the cloud (ECS / Cloud Run).
"""

import os
import time
import logging

from celery import Celery

logger = logging.getLogger(__name__)

# ── Configuration from environment variables ──────────────────────────────────
REDIS_URL = os.getenv("REDIS_URL", "redis://localhost:6379/0")
TASK_SERIALIZER = os.getenv("CELERY_TASK_SERIALIZER", "json")
RESULT_SERIALIZER = os.getenv("CELERY_RESULT_SERIALIZER", "json")
TASK_SOFT_TIME_LIMIT = int(os.getenv("CELERY_TASK_SOFT_TIME_LIMIT", "300"))

# ── Celery app ────────────────────────────────────────────────────────────────
celery_app = Celery(
    "notification_worker",
    broker=REDIS_URL,
    backend=REDIS_URL,
)

celery_app.conf.update(
    task_serializer=TASK_SERIALIZER,
    result_serializer=RESULT_SERIALIZER,
    accept_content=["json"],
    timezone="UTC",
    enable_utc=True,
    task_soft_time_limit=TASK_SOFT_TIME_LIMIT,
    # Keep results for 1 hour so the frontend can poll after completion
    result_expires=3600,
    # Visibility timeout should exceed the longest task duration
    broker_transport_options={"visibility_timeout": 3600},
)


# ── Tasks ─────────────────────────────────────────────────────────────────────
@celery_app.task(bind=True, name="send_notification", max_retries=3)
def send_notification(self, message: str, recipient: str) -> dict:
    """
    Simulates sending a notification (e.g. email / push / SMS).
    The 5-second sleep gives the frontend time to demonstrate live polling.
    """
    try:
        logger.info("Processing notification for %s", recipient)

        # Simulate async work (network call, template rendering, etc.)
        time.sleep(5)

        payload = {
            "status": "sent",
            "recipient": recipient,
            "message": message,
            "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }

        logger.info("Notification sent to %s", recipient)
        return payload

    except Exception as exc:
        logger.exception("Failed to send notification to %s", recipient)
        # Exponential back-off: 5s, 25s, 125s
        raise self.retry(exc=exc, countdown=5 ** (self.request.retries + 1))
