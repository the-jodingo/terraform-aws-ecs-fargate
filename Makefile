# Usage: make help
# The checks need terraform, tflint, checkov, cfn-lint, node and python3, but no AWS credentials.

SHELL       = /bin/bash
AWS_REGION ?= us-east-1
TAG        ?= $(shell git rev-parse --short HEAD)
PLATFORM   ?= linux/arm64
BOOTSTRAP   = terraform -chdir=terraform/bootstrap
IMAGE       = $(shell $(BOOTSTRAP) output -raw repository_url):$(TAG)
SECRET      = $(shell $(BOOTSTRAP) output -raw openai_secret_arn)
CDK_CONTEXT = -c imageTag=$(TAG) -c openAiSecretArn=$(SECRET) -c allowedCidrs=$(CIDR)

.PHONY: help bootstrap secret image test check check-app check-terraform check-cloudformation check-cdk scan \
	tf-init tf-plan tf-apply tf-destroy cfn-deploy cfn-destroy cdk-deploy cdk-destroy need-cidr

help: ## List targets
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-22s %s\n", $$1, $$2}'

bootstrap: ## One time: create the state bucket, image repository and empty secret
	$(BOOTSTRAP) init && $(BOOTSTRAP) apply -var aws_region=$(AWS_REGION)

secret: ## Store the OpenAI key; paste it at the prompt, it is not echoed
	@read -rsp "OpenAI API key: " key && echo && printf '%s' "$$key" | \
	  aws secretsmanager put-secret-value --region $(AWS_REGION) --secret-id "$(SECRET)" \
	    --secret-string file:///dev/stdin --query VersionId --output text

image: ## Build the image and push it, tagged with the current commit
	aws ecr get-login-password --region $(AWS_REGION) | docker login --username AWS --password-stdin $(firstword $(subst /, ,$(IMAGE)))
	docker buildx build --platform $(PLATFORM) --provenance=false -t $(IMAGE) --push app
	@echo "image_uri = \"$(IMAGE)\""

# --- Checks

check: check-app check-terraform check-cloudformation check-cdk scan ## Every check, no AWS credentials needed

check-app: ## API tests
	cd app && OPENAI_API_KEY=test python3 -m pytest -q

check-terraform: ## fmt, validate, mocked plan tests and tflint
	terraform fmt -check -recursive terraform
	terraform -chdir=terraform init -backend=false -input=false >/dev/null
	terraform -chdir=terraform validate
	terraform -chdir=terraform test
	$(BOOTSTRAP) init -backend=false -input=false >/dev/null
	$(BOOTSTRAP) validate
	cd terraform && tflint --init && tflint --recursive

check-cloudformation: ## cfn-lint
	cfn-lint -t cloudformation/template.yaml

check-cdk: ## Type check and assertion tests
	cd cdk && npm ci --no-audit --no-fund && npm run check

scan: ## Checkov on Terraform and CloudFormation (reviewed skips in .checkov.yaml)
	checkov -d terraform --framework terraform --config-file .checkov.yaml --compact --quiet
	checkov -d cloudformation --framework cloudformation --config-file .checkov.yaml --compact --quiet

# --- Deploy: pick one. Each builds its own VPC, so they can also run side by side.

tf-init: ## Connect Terraform to the state bucket
	$(BOOTSTRAP) output -raw backend_hcl > terraform/backend.hcl
	terraform -chdir=terraform init -backend-config=backend.hcl

tf-plan: ## Terraform: save a plan
	terraform -chdir=terraform plan -out=tfplan

tf-apply: ## Terraform: apply the saved plan
	terraform -chdir=terraform apply tfplan

tf-destroy: ## Terraform: delete the stack
	terraform -chdir=terraform destroy

need-cidr:
	@test -n "$(CIDR)" || { echo "Set who may call the API: make <target> CIDR=203.0.113.7/32"; exit 1; }

cfn-deploy: need-cidr ## CloudFormation: create or update the stack
	aws cloudformation deploy --region $(AWS_REGION) --stack-name rag-api-cfn \
	  --template-file cloudformation/template.yaml --capabilities CAPABILITY_IAM \
	  --parameter-overrides ImageUri=$(IMAGE) OpenAiSecretArn=$(SECRET) AllowedCidr=$(CIDR)

cfn-destroy: ## CloudFormation: delete the stack
	aws cloudformation delete-stack --region $(AWS_REGION) --stack-name rag-api-cfn
	aws cloudformation wait stack-delete-complete --region $(AWS_REGION) --stack-name rag-api-cfn

cdk-deploy: need-cidr ## CDK: create or update the stack (run `npx cdk bootstrap` once per account first)
	cd cdk && npm ci --no-audit --no-fund && CDK_DEFAULT_REGION=$(AWS_REGION) npx cdk deploy $(CDK_CONTEXT)

cdk-destroy: ## CDK: delete the stack
	cd cdk && CDK_DEFAULT_REGION=$(AWS_REGION) npx cdk destroy -c imageTag=x -c openAiSecretArn=$(SECRET) -c allowedCidrs=127.0.0.1/32
