# Terraform creates the empty secret only. `make secret` stores the key with the AWS
# CLI, so the key never appears in code, variables or state.
resource "aws_secretsmanager_secret" "openai" {
  name_prefix             = "${var.project_name}-openai-"
  description             = "OpenAI API key for the RAG API"
  recovery_window_in_days = 7
}
