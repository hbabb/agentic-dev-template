# Agentic Development Environment
# Standardized development and agent management commands.

set shell := ["bash", "-euo", "pipefail", "-c"]

compose := "docker compose -f .devcontainer/compose.yaml"

# Display available commands.
default:
    @just --list

# Validate container configuration.
validate:
    bash -n .devcontainer/provision.sh
    {{compose}} --profile agents config --quiet

# Configure repository Git hooks.
hooks:
    git config --local core.hooksPath .githooks

# Start the development environment.
dev:
    devcontainer up --workspace-folder .

# Open a development container shell.
shell:
    devcontainer exec --workspace-folder . bash

# Display container status.
status:
    {{compose}} --profile agents ps -a

# Stop all development and agent containers.
stop:
    {{compose}} --profile agents stop

# Verify agent versions.
versions:
    {{compose}} exec -T codex codex --version
    {{compose}} exec -T claude-test claude --version
    {{compose}} exec -T claude-review claude --version
    {{compose}} exec -T coderabbit coderabbit --version

# Verify agent authentication.
auth-status:
    {{compose}} exec -T codex codex login status
    {{compose}} exec -T claude-test mise exec -- env HOME=/claude-state claude auth status
    {{compose}} exec -T coderabbit coderabbit auth status

# Display CodeRabbit review availability.
review-usage:
    {{compose}} exec -T coderabbit coderabbit usage

# Select the active CodeRabbit organization.
review-org:
    {{compose}} exec coderabbit coderabbit auth org
