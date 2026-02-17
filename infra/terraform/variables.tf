################################################################################
# variables.tf – Input variables for the Notification Service infrastructure
################################################################################

variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short name used as a prefix for all resource names"
  type        = string
  default     = "notify"
}

variable "environment" {
  description = "Deployment environment (dev / staging / prod)"
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod"
  }
}

# ── Networking ────────────────────────────────────────────────────────────────

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

# ── Redis / ElastiCache ───────────────────────────────────────────────────────

variable "redis_node_type" {
  description = "ElastiCache node type"
  type        = string
  default     = "cache.t3.micro"
}

# ── ECS sizing ────────────────────────────────────────────────────────────────

variable "api_cpu" {
  description = "CPU units for the API task (1 vCPU = 1024)"
  type        = number
  default     = 512
}

variable "api_memory" {
  description = "Memory (MB) for the API task"
  type        = number
  default     = 1024
}

variable "api_desired_count" {
  description = "Number of API task replicas"
  type        = number
  default     = 2
}

variable "worker_cpu" {
  description = "CPU units for the worker task"
  type        = number
  default     = 512
}

variable "worker_memory" {
  description = "Memory (MB) for the worker task"
  type        = number
  default     = 1024
}

variable "worker_desired_count" {
  description = "Number of worker task replicas"
  type        = number
  default     = 2
}

# ── Application ───────────────────────────────────────────────────────────────

variable "image_tag" {
  description = "Docker image tag to deploy (set by CI/CD, e.g. git SHA)"
  type        = string
  default     = "latest"
}

variable "allowed_origins" {
  description = "Comma-separated list of allowed CORS origins for the API"
  type        = string
  default     = "*"
}
