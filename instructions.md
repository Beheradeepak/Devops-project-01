# 🐳 Running the Notification Service Locally (Docker)

> **Prerequisites:** Docker Engine ≥ 24, Docker Compose plugin v2 (`docker compose`)

---

## 1. Clone & Configure

```bash
git clone https://github.com/<your-org>/notification-service.git
cd notification-service

# Copy the env template and edit as needed
cp .env.example .env
```

The default values in `.env.example` work out-of-the-box for local development.
You only need to change them if you want custom ports or a different Redis URL.

---

## 2. Build Images

```bash
# Build all images (API + Worker share the same image; Frontend uses Nginx)
docker compose build

# Or build with no cache (useful after changing requirements.txt)
docker compose build --no-cache

# Build a specific service
docker compose build api
docker compose build frontend
```

---

## 3. Start the Full Stack

```bash
# Start all services in the foreground (see all logs)
docker compose up

# Start in the background (detached)
docker compose up -d

# Start and always rebuild first
docker compose up --build
```

Services started:
| Container        | Port on host | Description                      |
|------------------|:------------:|----------------------------------|
| `notify-redis`   | 6379         | Redis broker + result backend    |
| `notify-api`     | 8000         | FastAPI (uvicorn)                |
| `notify-worker`  | —            | Celery worker                    |
| `notify-frontend`| 3000         | Nginx serving index.html         |

---

## 4. Access the App

| What              | URL                                      |
|-------------------|------------------------------------------|
| **Frontend UI**   | http://localhost:3000                    |
| **API docs**      | http://localhost:8000/docs               |
| **API health**    | http://localhost:8000/health             |
| **POST notify**   | `POST http://localhost:8000/notify/`     |
| **GET status**    | `GET http://localhost:8000/task_status/{id}` |

Open `http://localhost:3000` in your browser, fill in recipient + message, and click **Send & Watch Task** to see live polling in action.

---

## 5. View Logs & Debug

```bash
# All services at once
docker compose logs -f

# Single service
docker compose logs -f api
docker compose logs -f worker
docker compose logs -f redis
docker compose logs -f frontend

# Last N lines
docker compose logs --tail=50 worker

# Exec into a running container (bash)
docker compose exec api bash
docker compose exec worker bash

# Inspect Redis directly
docker compose exec redis redis-cli
> KEYS *          # list all keys
> LRANGE celery 0 -1   # inspect the task queue

# Health status of all containers
docker compose ps

# Resource usage
docker stats
```

---

## 6. Run a Quick Smoke Test

```bash
# 1) Trigger a task
TASK=$(curl -s -X POST http://localhost:8000/notify/ \
  -H "Content-Type: application/json" \
  -d '{"message":"hello","recipient":"test@example.com"}' | jq -r .task_id)

echo "Task ID: $TASK"

# 2) Poll until done
watch -n2 "curl -s http://localhost:8000/task_status/$TASK | jq ."
```

---

## 7. Stop & Clean Up

```bash
# Stop containers (keep volumes)
docker compose stop

# Stop and remove containers + default network
docker compose down

# Remove everything including named volumes (clears Redis data)
docker compose down -v

# Remove all built images too
docker compose down --rmi local
```

---

## 8. Environment Variables Reference

All variables live in `.env` (copy from `.env.example`):

| Variable                       | Default                    | Description                            |
|--------------------------------|----------------------------|----------------------------------------|
| `REDIS_URL`                    | `redis://redis:6379/0`     | Celery broker + backend URL            |
| `REDIS_HOST_PORT`              | `6379`                     | Redis port exposed to host             |
| `PORT`                         | `8000`                     | API server port                        |
| `API_HOST_PORT`                | `8000`                     | API port exposed to host               |
| `ALLOWED_ORIGINS`              | `*`                        | CORS origins (comma-separated)         |
| `CELERY_TASK_SERIALIZER`       | `json`                     | Celery task serialisation format       |
| `CELERY_RESULT_SERIALIZER`     | `json`                     | Celery result serialisation format     |
| `CELERY_TASK_SOFT_TIME_LIMIT`  | `300`                      | Soft task timeout in seconds           |
| `CELERY_LOG_LEVEL`             | `info`                     | Celery log verbosity                   |
| `CELERY_CONCURRENCY`           | `4`                        | Worker concurrency                     |
| `FRONTEND_HOST_PORT`           | `3000`                     | Frontend port exposed to host          |

---

## 9. Without Docker (Bare Metal)

> Only if you cannot use Docker.

```bash
# 1. Start Redis (macOS: brew install redis && redis-server)
redis-server

# 2. Set up Python env
cd backend
python -m venv venv
source venv/bin/activate          # Windows: venv\Scripts\activate
pip install -r ../requirements.txt

# 3. Set required env vars
export REDIS_URL=redis://localhost:6379/0

# Terminal A – Celery worker
celery -A worker worker --loglevel=info

# Terminal B – FastAPI
uvicorn main:app --reload --port 8000

# 4. Open frontend in browser
open ../frontend/index.html        # macOS
# Or serve it: python -m http.server 3000 --directory ../frontend
```

---

## 10. Troubleshooting

| Symptom                          | Likely cause                          | Fix                                         |
|----------------------------------|---------------------------------------|---------------------------------------------|
| API returns 500 on `/notify/`    | Worker not connected to Redis         | Check `docker compose logs worker`          |
| Task stays `pending` forever     | Worker container crashed              | `docker compose restart worker`             |
| `redis: connection refused`      | Redis not healthy yet                 | Wait 10s; `docker compose ps` shows state   |
| Port already in use              | Another process on 8000 or 3000       | Change `API_HOST_PORT`/`FRONTEND_HOST_PORT` in `.env` |
| Image build fails on pip install | Network/proxy issue                   | `docker compose build --no-cache`           |
