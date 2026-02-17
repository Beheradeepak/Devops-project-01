# Notification Service — DevOps Assessment

A FastAPI + Celery + Redis notification service, fully containerised and ready for cloud deployment on AWS ECS Fargate.

## Repository Structure

```
.
├── backend/
│   ├── main.py          # FastAPI app  (POST /notify/, GET /task_status/)
│   └── worker.py        # Celery worker (send_notification task)
├── frontend/
│   └── index.html       # Single-page app — triggers & polls tasks
├── nginx/
│   └── default.conf     # Nginx config for the frontend container
├── infra/
│   └── terraform/       # AWS infrastructure as code
│       ├── main.tf      # VPC, ECS, ElastiCache, ALB, ECR, CloudWatch
│       ├── variables.tf
│       └── outputs.tf
├── .github/
│   └── workflows/
│       └── ci-cd.yml    # GitHub Actions — test → build → tf apply → deploy
├── Dockerfile           # Multi-stage image (API + Worker share this)
├── Dockerfile.frontend  # Nginx image for the frontend
├── docker-compose.yml   # Full local stack
├── requirements.txt
├── .env.example         # Environment variable template
├── instructions.md      # Developer guide — run locally with Docker
├── journey.md           # Design decisions & trade-offs
└── docs/
    └── architecture.svg # Cloud architecture diagram
```

## Quick Start (Local)

```bash
cp .env.example .env
docker compose up --build
```

- **Frontend:** http://localhost:3000
- **API docs:** http://localhost:8000/docs

See **[instructions.md](./instructions.md)** for the full developer guide.

## Cloud Architecture

![Architecture](./docs/architecture.svg)

See **[journey.md](./journey.md)** for a detailed account of every design decision.

## Deploy to AWS

```bash
cd infra/terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars

terraform init
terraform plan
terraform apply
```

Then push to `main` – GitHub Actions builds images, applies Terraform, and deploys to ECS automatically.
