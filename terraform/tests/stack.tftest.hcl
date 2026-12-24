# Plans the whole stack against a mocked AWS provider: no credentials, no cost.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }

  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }

  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
}

variables {
  allowed_cidrs     = ["203.0.113.7/32"]
  image_uri         = "123456789012.dkr.ecr.us-east-1.amazonaws.com/rag-api:test"
  openai_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:rag-api-openai-AbCdEf"
}

run "http_only_by_default" {
  command = plan

  assert {
    condition     = module.alb.https_enabled == false
    error_message = "Without a certificate there must be no HTTPS listener."
  }
}

run "certificate_turns_on_https" {
  command = plan

  variables {
    certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/11111111-2222-3333-4444-555555555555"
  }

  assert {
    condition     = module.alb.https_enabled == true
    error_message = "A certificate must add the HTTPS listener."
  }
}

run "rejects_no_callers" {
  command = plan

  variables {
    allowed_cidrs = []
  }

  expect_failures = [var.allowed_cidrs]
}

run "rejects_malformed_cidr" {
  command = plan

  variables {
    allowed_cidrs = ["203.0.113.7"]
  }

  expect_failures = [var.allowed_cidrs]
}
