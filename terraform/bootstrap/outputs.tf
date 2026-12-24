output "state_bucket" {
  description = "Name of the state bucket"
  value       = aws_s3_bucket.state.bucket
}

output "backend_hcl" {
  description = "Paste this into ../backend.hcl"
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.bucket}"
    key          = "rag-api/dev/terraform.tfstate"
    region       = "${var.aws_region}"
    encrypt      = true
    use_lockfile = true
  EOT
}

output "repository_url" {
  description = "ECR repository to push the image to"
  value       = aws_ecr_repository.app.repository_url
}

output "openai_secret_arn" {
  description = "Secret that holds the OpenAI API key"
  value       = aws_secretsmanager_secret.openai.arn
}
