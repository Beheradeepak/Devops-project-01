# 🗺️ DevOps Assessment – Journey

> A transparent walkthrough of every decision made while containerising, deploying, and automating the Notification Service.

---

## 1. Understanding the Application

**Starting point:** A FastAPI app (`main.py`) that:
- Accepts `POST /notify/` → enqueues a Celery background task
- Exposes `GET /task_status/{id}` → returns live task state/result

**Key insight:** Two runtimes share one codebase:
- `uvicorn main:app` → HTTP API
- `celery -A worker worker` → background processor

Both need Redis as a shared broker and result store. This asymmetry (same image, different `CMD`) shaped every downstream decision.

---

## 2. Identifying Hardcoded Values

The first pass through `main.py` and `worker.py` surfaced several hardcoded concerns:

| Value             | Found in      | Replaced with env var              |
|-------------------|---------------|------------------------------------|
| Redis URL         | `worker.py`   | `REDIS_URL`                        |
| CORS origins      | `main.py`     | `ALLOWED_ORIGINS`                  |
| Serialiser format | `worker.py`   | `CELERY_TASK_SERIALIZER` etc.      |
| Task time limit   | `worker.py`   | `CELERY_TASK_SOFT_TIME_LIMIT`      |
| Port number       | start command | `PORT`                             |

**Principle applied:** The [12-Factor App](https://12factor.net/config) rule – config in the environment, not in code.

---

## 3. Containerisation Strategy

### One Dockerfile, two roles

Rather than two Dockerfiles that diverge and drift, a **single multi-stage Dockerfile** builds one image. The CMD is overridden in `docker-compose.yml` and ECS task definitions:

```
API task:    CMD uvicorn main:app --host 0.0.0.0 --port $PORT
Worker task: CMD celery -A worker worker --loglevel=info
```

**Benefits:**
- One image to build, scan, and version-tag
- Guaranteed the API and worker run identical code
- Half the CI build time

### Multi-stage build

Stage 1 (`builder`) compiles wheels using `build-essential`. Stage 2 (`runtime`) is a clean slim image with no compiler present – reducing the attack surface by ~200 MB and eliminating gcc, make, etc.

### Non-root user

The container runs as `appuser` (UID 1001). This is a Kubernetes / ECS security best practice; root containers are rejected by many admission controllers.

### Frontend: Nginx

The single `index.html` needs only a static file server. Nginx Alpine adds ~5 MB vs running Node or Python. A custom `default.conf` enables gzip, security headers, and an SPA fallback.

---

## 4. Local Development (Docker Compose)

### Service dependency graph

```
frontend → api → redis
worker   → redis
```

`depends_on` with `condition: service_healthy` ensures Redis is fully ready before API or Worker start – eliminating a common race condition.

### Why not a separate worker Dockerfile?

Using the same image with a different `command` is simpler, but it means the worker image includes Uvicorn (unused). This tradeoff was accepted for local dev; in production the ECS task definition already does this separation cleanly.

### Named volume for Redis

`redis-data:/data` persists task results between `docker compose stop/start`. Without this, every restart clears all queued/completed tasks, making debugging harder.

---

## 5. Cloud Provider: AWS

**Decision rationale:**
- ECS Fargate → no servers to patch; scales to zero
- ElastiCache (Redis) → fully managed; automatic minor upgrades; no ops burden
- ECR → image registry in the same region/account as ECS (no cross-region pull latency, no registry auth headaches in tasks)
- ALB → managed TLS termination, path-based routing, health checks
- CloudWatch → logs, metrics, and alarms all in one place; no extra agent needed on Fargate

### Rejected alternatives

| Option           | Reason rejected                                                      |
|------------------|----------------------------------------------------------------------|
| Self-hosted Redis on EC2 | More work; patching, snapshots, failover all manual              |
| Kubernetes (EKS) | Overkill for 3 services; ECS Fargate has zero cluster overhead       |
| Lambda           | Celery workers need a persistent process; Lambda's model doesn't fit |
| App Runner       | Lacks private VPC networking needed for ElastiCache                  |

---

## 6. Infrastructure as Code (Terraform)

### What's managed

Every AWS resource is declared in Terraform:
- VPC, subnets, IGW, NAT gateway, route tables
- Security groups (ALB ↔ ECS ↔ Redis – least privilege)
- ECR repositories + lifecycle policies (keep last 10 images)
- ElastiCache subnet group + Redis cluster
- ECS cluster, task definitions, services
- IAM roles (execution role + task role – separate concerns)
- ALB, listeners, target groups, listener rules
- CloudWatch log groups + metric alarms

### What's NOT managed (intentionally)

- Task definition revisions after the first deploy – CI/CD updates these via `aws ecs register-task-definition`. If Terraform managed these it would conflict with every CI deploy. The `lifecycle { ignore_changes = [task_definition] }` block is the standard pattern.
- S3/DynamoDB for Terraform state backend – these must exist before `terraform init` can run. A bootstrap script or manual creation is required once per environment.

### Module structure (kept flat for clarity)

For a single environment assessment, everything lives in one `main.tf`. In a real multi-environment setup, this would be split into modules: `vpc`, `ecs`, `elasticache`, `alb`.

---

## 7. CI/CD Pipeline (GitHub Actions)

### Four-job design

```
test ──────┬──→ build-and-push ──→ deploy
           └──→ terraform
```

- **test** – lint (Ruff) + pytest on every push/PR. Fast feedback loop.
- **build-and-push** – only on `push` (not PRs, no registry pollution). Uses Docker layer caching via GitHub cache to cut build times.
- **terraform** – plan on PRs (posted as a comment); apply on `main`.
- **deploy** – updates ECS task definitions and waits for `services-stable`.

### Image tagging strategy

| Event                  | Tag           |
|------------------------|---------------|
| Push to `main`         | 7-char git SHA (e.g. `a3f9c12`) |
| Push a semver tag      | `v1.2.3`      |
| Always                 | `latest` (also updated) |

SHAs are immutable and auditable. `latest` is a convenience alias for local dev.

### Why `ecs wait services-stable`?

Without it, the CI job would report "success" as soon as the API call returns, even if the new task is crash-looping. Waiting up to ~10 minutes for ECS to confirm health check passes makes the deployment actually meaningful.

---

## 8. Monitoring & Observability

| Layer              | Tool                    | What it covers                        |
|--------------------|-------------------------|---------------------------------------|
| Container logs     | CloudWatch Logs         | stdout/stderr from all containers     |
| Container metrics  | Container Insights      | CPU, memory per service/task          |
| Custom alarms      | CloudWatch Metric Alarms | API/Worker CPU > 80%                 |
| ALB access logs    | S3 (optional, commented) | HTTP request/response audit          |
| App-level health   | `/health` endpoint      | Liveness probes for ALB + ECS        |

**What's missing for production:**
- Distributed tracing (AWS X-Ray or OpenTelemetry)
- Dead Letter Queue for failed Celery tasks
- Alerting sink (SNS → email/PagerDuty)

---

## 9. Security Highlights

- **Non-root containers** – UID 1001 throughout
- **Private subnets** – ECS tasks and Redis never have public IPs
- **Least-privilege security groups** – Redis only reachable from ECS SG
- **ECR scan-on-push** – vulnerabilities flagged immediately
- **No hardcoded secrets** – all config via env vars or AWS Secrets Manager (future)
- **IAM separation** – execution role (pull images, write logs) ≠ task role (app permissions)

---

## 10. Lessons Learned & What I'd Do Differently in Production

1. **OIDC instead of IAM keys in CI** – `aws-actions/configure-aws-credentials` supports OIDC federation, eliminating long-lived secrets from GitHub.
2. **Secrets Manager for sensitive vars** – `REDIS_URL` in production should come from AWS Secrets Manager, not plain env vars in the task definition.
3. **Auto-scaling** – ECS Application Auto Scaling on CPU/queue depth would handle traffic spikes without over-provisioning.
4. **Blue/Green deployment** – CodeDeploy + ECS blue/green gives instant rollback; the current rolling update can cause a brief mixed-version window.
5. **HTTPS/TLS** – An ACM certificate on the ALB listener would terminate TLS; the `HTTP → HTTPS` redirect listener rule is a 2-line addition.
6. **Celery Flower** – A monitoring dashboard for the task queue would give operational visibility beyond CloudWatch log grepping.
