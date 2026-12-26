# Template maintenance. Everything runs in Docker (the bootstrap image); nothing is installed on the host.
.DEFAULT_GOAL := help
.PHONY: help versions

IMAGE := rails-template-bootstrap

help: ## Show the commands
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  make %-10s %s\n", $$1, $$2}'

versions: ## Latest releases next to the versions the template uses (new majors are flagged)
	@docker build -q --pull --build-arg "REFRESH=$$(date +%Y-%m-%d)" -t $(IMAGE) bootstrap >/dev/null
	@docker run --rm -v "$(CURDIR):/template:ro" $(IMAGE) ruby /template/scripts/versions.rb
