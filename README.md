# RAG API on AWS ECS Fargate

[![CI](https://github.com/the-jodingo/terraform-aws-ecs-fargate/actions/workflows/ci.yml/badge.svg)](https://github.com/the-jodingo/terraform-aws-ecs-fargate/actions/workflows/ci.yml)

A question-answering API over financial reports, running on ECS Fargate. The
same infrastructure is written three ways, so you can compare them side by side:

1. **Terraform:** four modules, remote state in S3, plan tests against a mocked AWS provider
2. **CloudFormation:** one template
3. **CDK:** a TypeScript app with assertion tests

You ask a question over HTTP and get an answer with the report and page it came
from. The app is the query-expansion and reranking pipeline from
[Nov26_GenAi_Agentic](https://github.com/the-jodingo/Nov26_GenAi_Agentic), with
a small FastAPI layer on top.

The tasks run in private subnets with no public IPs. The OpenAI key lives in
Secrets Manager and never appears in code, variables, or Terraform state.

## Architecture

![Animated architecture diagram: RAG API on ECS Fargate](docs/images/architecture.svg)

What happens to a question inside the container:

![Animated diagram: how the API answers a question](docs/images/request-flow.svg)

Both diagrams are draw.io files in [`docs/diagrams/`](docs/diagrams). Open them
at [app.diagrams.net](https://app.diagrams.net) to edit.

## What it creates

| Part | Resources |
|---|---|
| Bootstrap (once) | S3 bucket for Terraform state; ECR repository with immutable tags and scan on push; empty Secrets Manager secret for the OpenAI key |
| Network | VPC; public and private subnets in 2 AZs; internet gateway; NAT gateway; free S3 gateway endpoint for image layers; VPC flow logs for rejected traffic |
| Security | Two security groups chained allowed callers → load balancer → tasks |
| Load balancer | Application Load Balancer (drops invalid headers, access logs to S3, 120-second idle timeout), `/health` checks, HTTP listener, optional HTTPS with HTTP→HTTPS redirect |
| Service | ECS cluster with Container Insights; Fargate tasks on ARM64 (1 vCPU, 4 GiB, read-only root filesystem, non-root user); circuit breaker with rollback |
| Scaling | 2 to 4 tasks, on CPU and on requests per task |
| IAM | An execution role that can read one secret, and a task role with no permissions |

## Terraform, CloudFormation and CDK compared

| | Terraform | CloudFormation | CDK |
|---|---|---|---|
| Where state lives | S3 bucket you create | AWS keeps it | AWS keeps it (CDK deploys through CloudFormation) |
| Preview a change | `terraform plan` | Change set | `cdk diff` |
| Failed deploy | Stops; fix and apply again | Rolls back | Rolls back |
| IAM for the tasks | Written by hand | Written by hand | Generated from what the task uses |
| Checks here | validate, tflint, mocked plan tests, Checkov | cfn-lint, Checkov | type check, assertion tests |
| Default security group | Locked to no rules | Left as AWS creates it | Left as AWS creates it |
| Access log bucket on delete | Deleted (lab setting) | Kept | Kept |

## Repository layout

```text
.
├── app/                    # FastAPI layer, RAG pipeline, Dockerfile, tests, sample reports
├── terraform/
│   ├── bootstrap/          # one-time: state bucket, ECR repository, secret (used by all three)
│   ├── modules/            # network, security, alb, service
│   └── tests/              # plan tests, no AWS account needed
├── cloudformation/
│   └── template.yaml
├── cdk/                    # app.ts, rag-stack.ts, rag-stack.test.ts
├── docs/diagrams/          # draw.io sources; docs/images/ has the exports
├── Makefile                # checks, image, deploy and destroy for all three
├── .github/workflows/ci.yml  # every check plus a real image build, on every push
└── .checkov.yaml           # reviewed Checkov skips, each with a reason
```

## Step-by-step guide

### 1. Install the tools

| Tool | Version | Install on macOS |
|---|---|---|
| Terraform | 1.10 or newer | `brew tap hashicorp/tap && brew install hashicorp/tap/terraform` |
| AWS CLI | v2 | `brew install awscli` |
| Docker | with buildx | `brew install --cask docker` |
| Node.js (CDK only) | 24 or newer | `brew install node` |

To run the checks yourself you also need tflint, Checkov and cfn-lint.

### 2. Sign in to AWS

```bash
aws configure            # or: aws sso login --profile <your-profile>
aws sts get-caller-identity
```

### 3. Get the code

```bash
git clone https://github.com/the-jodingo/terraform-aws-ecs-fargate.git
cd terraform-aws-ecs-fargate
```

### 4. Create the shared pieces (one time only)

```bash
make bootstrap
```

This creates the state bucket, the image repository, and an empty secret. All
three stacks use the same image and secret. Keep the local state file it leaves
in `terraform/bootstrap/`; it is git-ignored.

### 5. Store your OpenAI key

```bash
make secret
```

Paste the key at the prompt. It goes straight to Secrets Manager and is not
shown or saved in your shell history.

### 6. Build and push the image

```bash
make image
```

The first build takes a few minutes, because it installs PyTorch and downloads the
reranker model into the image. The last line prints the `image_uri` you need next.

The stacks expect an ARM64 image. On an Intel machine, buildx emulates ARM64,
which works but is slower.

### 7. Find your IP address

```bash
CIDR="$(curl -s https://checkip.amazonaws.com)/32"; echo "$CIDR"
```

Only this range can reach the API. Every question costs OpenAI credit, so none
of the three stacks has an open default.

### 8. Deploy with one of the three

**Terraform**

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
# set allowed_cidrs, image_uri and openai_secret_arn
make tf-init
make tf-plan
make tf-apply
URL=$(terraform -chdir=terraform output -raw app_url)
```

`terraform -chdir=terraform/bootstrap output openai_secret_arn` prints the secret ARN.

**CloudFormation**

```bash
make cfn-deploy CIDR="$CIDR"
URL=$(aws cloudformation describe-stacks --stack-name rag-api-cfn \
  --query "Stacks[0].Outputs[?OutputKey=='AppUrl'].OutputValue" --output text)
```

**CDK**

```bash
(cd cdk && npm ci && npx cdk bootstrap "aws://$(aws sts get-caller-identity --query Account --output text)/us-east-1")
make cdk-deploy CIDR="$CIDR"
```

CDK prints the URL as `ApiServiceURL...` when it finishes. Set `URL` to it.

`make cfn-deploy` and `make cdk-deploy` use the image for the current commit. If
you have committed since step 6, add `TAG=<the tag you pushed>`.

### 9. Ask a question

```bash
curl "$URL/health"
curl -s "$URL/ask" -H 'Content-Type: application/json' \
  -d '{"question": "How did revenue change from Q1 to Q3?"}'
```

The response has this shape:

```json
{"answer": "...", "sources": [{"file": "Arctis_Technologies_Q3_FY2024_Financial_Report.pdf", "page": 1}]}
```

A new task needs a minute or two before `/health` answers: it embeds the reports
and loads the reranker first.

### 10. Watch a failed deploy roll back (optional)

Set `image_uri` in `terraform.tfvars` to a tag that does not exist, then run
`make tf-plan` and `make tf-apply`. The new tasks cannot start, the circuit
breaker stops the deployment, and ECS returns to the last working version. The API
keeps answering the whole time.

### 11. Tear down

```bash
make tf-destroy     # or: make cfn-destroy / make cdk-destroy
```

CloudFormation and CDK keep the access log bucket. Empty and delete it in the S3
console. The bootstrap pieces also stay, so you can deploy again. The state
bucket has `prevent_destroy` set on purpose.

## API

| Endpoint | Body | Returns |
|---|---|---|
| `GET /health` | none | `200` once the index and the reranker are loaded |
| `POST /ask` | `{"question": "..."}`, 3 to 500 characters | `200` with the answer and sources, `422` for a bad question, `502` if OpenAI fails |
| `GET /docs` | none | Interactive API docs |

## Checks before you push

```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r app/requirements-dev.txt cfn-lint checkov
make check
```

| Target | What it runs |
|---|---|
| `make check-app` | API tests with OpenAI and the reranker faked |
| `make check-terraform` | `terraform fmt`, `validate`, `terraform test`, and tflint |
| `make check-cloudformation` | cfn-lint |
| `make check-cdk` | TypeScript type check and CDK assertion tests |
| `make scan` | Checkov on Terraform and CloudFormation |

None of them need AWS credentials. CI runs the same targets, then builds the
image and loads the reranker inside it with no network and a read-only filesystem.
Checkov needs Python 3.13 or older.

## Cost

Approximate us-east-1 list prices while one stack runs:

| Item | Price |
|---|---|
| 2 Fargate tasks (ARM64, 1 vCPU, 4 GiB) | about $0.047 per hour each |
| NAT gateway | about $0.045 per hour, plus data processed |
| Application Load Balancer | about $0.0225 per hour, plus capacity units |
| Public IPv4 addresses (NAT, load balancer) | about $0.005 per hour each |

That is roughly **$4 to $5 per day**, plus OpenAI usage. The bootstrap pieces cost
well under $1 per month. Check the AWS pricing pages for your region, and
destroy the stack when you finish.

## Design decisions

- **The bootstrap folder owns the image repository and the secret.** ECS cannot
  start a service without an image, so the repository has to exist first. It also
  lets the three stacks share one image and one key.
- **Terraform never sees the key.** It creates an empty secret, and `make secret`
  fills it with the AWS CLI.
- **Two IAM roles.** The execution role pulls the image and reads the secret. The
  task role, which the app runs as, has no permissions, because the app calls
  OpenAI and not AWS.
- **The index lives in memory.** Three short PDFs embed quickly, so each task
  builds its own index and the container needs no writable disk. A larger document
  set should move to a shared vector store.
- **The reranker is baked into the image.** Tasks start without downloading a
  model, and a Hugging Face outage cannot stop a deployment.
- **The health check does not call OpenAI.** An OpenAI outage returns `502` for
  questions but does not make ECS replace healthy tasks.
- **Scaling on requests as well as CPU.** A task spends most of each request
  waiting for OpenAI, so CPU alone would react too late.
- **One NAT gateway by default.** In Terraform, set `single_nat_gateway = false`
  for one per AZ, which removes the single point of failure at extra cost.

## License

MIT — see [LICENSE](LICENSE).
