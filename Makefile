# Run the SAME scanners locally that CI runs. Reproduce CI on your laptop.
# Usage: make security   (or individual targets)

.PHONY: security secrets sast deps iac image install

install:
	pip install bandit pip-audit pre-commit
	pre-commit install

secrets:
	gitleaks detect --source . --verbose

sast:
	bandit -r app

deps:
	pip-audit -r app/requirements.txt

iac:
	checkov -d . --quiet

image:
	docker build -t demo:local .
	trivy image --severity HIGH,CRITICAL demo:local

security: secrets sast deps iac image
	@echo "Local security sweep complete."
