# ── Stage 1: dependency builder ──────────────────────────────────────────────
FROM python:3.12-slim AS builder

WORKDIR /build

# Install only what pip needs to build wheels
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt


# ── Stage 2: runtime image ────────────────────────────────────────────────────
FROM python:3.12-slim AS runtime

LABEL org.opencontainers.image.title="notification-service"
LABEL org.opencontainers.image.description="FastAPI + Celery notification backend"

# Security: run as non-root user
RUN groupadd --gid 1001 appgroup \
    && useradd  --uid 1001 --gid appgroup --no-create-home appuser

WORKDIR /app

# Copy pre-built wheels from builder stage
COPY --from=builder /install /usr/local

# Copy application source
COPY backend/ ./

# Ensure non-root user owns the app directory
RUN chown -R appuser:appgroup /app

USER appuser

# ── Environment variable defaults (override at runtime) ──────────────────────
ENV REDIS_URL="redis://redis:6379/0" \
    ALLOWED_ORIGINS="*" \
    CELERY_TASK_SERIALIZER="json" \
    CELERY_RESULT_SERIALIZER="json" \
    CELERY_TASK_SOFT_TIME_LIMIT="300" \
    PORT="8000" \
    PYTHONUNBUFFERED="1" \
    PYTHONDONTWRITEBYTECODE="1"

EXPOSE 8000

# ── Healthcheck ───────────────────────────────────────────────────────────────
HEALTHCHECK --interval=15s --timeout=5s --start-period=10s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:${PORT}/health')"

# ── Default command: API server ───────────────────────────────────────────────
# Override with ["celery","-A","worker","worker","--loglevel=info"] for the worker
CMD ["sh", "-c", "uvicorn main:app --host 0.0.0.0 --port ${PORT}"]
