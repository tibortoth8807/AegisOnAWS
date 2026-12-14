# Everyday commands. Needs: terraform >= 1.10 (or OpenTofu), terragrunt, tflint, checkov, node 22, docker, aws cli.
ENV ?= dev
LIVE = infra/live

.PHONY: fmt check validate lint security test plan apply destroy local-up local-apply local-invoke local-down

fmt:            ## format every .tf and .hcl file
	terraform fmt -recursive infra
	terragrunt hcl format --working-dir $(LIVE)

check: fmt-check validate lint security test   ## what CI runs on a pull request

fmt-check:
	terraform fmt -recursive -check -diff infra
	terragrunt hcl format --check --working-dir $(LIVE)

validate:       ## terraform validate every module (no AWS access needed)
	@for m in infra/modules/*/ infra/bootstrap/; do \
	  echo "== $$m"; terraform -chdir=$$m init -backend=false -input=false >/dev/null && terraform -chdir=$$m validate || exit 1; \
	done

lint:
	tflint --init --config "$(CURDIR)/.tflint.hcl"
	tflint --recursive --config "$(CURDIR)/.tflint.hcl"

security:       ## static security analysis of the modules
	checkov --config-file .checkov.yaml

test:           ## the Lambda's unit tests
	cd lambda/daily-jobs && npm test

plan:           ## make plan ENV=prod
	cd $(LIVE)/$(ENV) && terragrunt run --all plan

apply:
	cd $(LIVE)/$(ENV) && terragrunt run --all apply

destroy:        ## tear an environment down again (dev costs money while it runs)
	cd $(LIVE)/$(ENV) && terragrunt run --all destroy

local-up:
	docker compose -f localstack/docker-compose.yml up -d

local-apply:    ## the LocalStack environment
	cd $(LIVE)/local && terragrunt run --all apply --non-interactive

local-invoke:   ## run the daily jobs Lambda in LocalStack (Aegis must run on localhost:8080)
	aws --endpoint-url http://localhost:4566 --region eu-central-1 lambda invoke --function-name aegis-local-daily-jobs /dev/stdout

local-down:
	docker compose -f localstack/docker-compose.yml down -v
