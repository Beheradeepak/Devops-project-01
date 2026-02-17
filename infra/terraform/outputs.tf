################################################################################
# outputs.tf – Useful resource identifiers exposed after apply
################################################################################

output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer"
  value       = aws_lb.main.dns_name
}

output "api_url" {
  description = "Base URL to reach the API (via ALB)"
  value       = "http://${aws_lb.main.dns_name}"
}

output "frontend_url" {
  description = "URL of the frontend application"
  value       = "http://${aws_lb.main.dns_name}"
}

output "ecr_api_repository_url" {
  description = "ECR repository URL for the API image"
  value       = aws_ecr_repository.api.repository_url
}

output "ecr_frontend_repository_url" {
  description = "ECR repository URL for the frontend image"
  value       = aws_ecr_repository.frontend.repository_url
}

output "ecs_cluster_name" {
  description = "ECS Cluster name (used in CI/CD deploy step)"
  value       = aws_ecs_cluster.main.name
}

output "api_service_name" {
  description = "ECS Service name for the API (used in CI/CD deploy step)"
  value       = aws_ecs_service.api.name
}

output "worker_service_name" {
  description = "ECS Service name for the worker (used in CI/CD deploy step)"
  value       = aws_ecs_service.worker.name
}

output "frontend_service_name" {
  description = "ECS Service name for the frontend (used in CI/CD deploy step)"
  value       = aws_ecs_service.frontend.name
}

output "redis_endpoint" {
  description = "ElastiCache Redis endpoint (internal)"
  value       = aws_elasticache_cluster.redis.cache_nodes[0].address
  sensitive   = true
}

output "cloudwatch_log_groups" {
  description = "CloudWatch Log Group names"
  value = {
    api      = aws_cloudwatch_log_group.api.name
    worker   = aws_cloudwatch_log_group.worker.name
    frontend = aws_cloudwatch_log_group.frontend.name
  }
}
