set shell := ["bash", "-euo", "pipefail", "-c"]
set positional-arguments

project := "dev-" + replace_regex(sha256(justfile_directory()), "^(.{12}).*", "$1")
compose := "docker compose -p " + project + " -f .devcontainer/compose.yaml"
run := compose + " run --rm --no-deps"
export GIT_NO_REPLACE_OBJECTS := "1"
export DEV_UID := `id -u`
export DEV_GID := `id -g`

default:
    @just --list

# Build once and reuse existing external logins.
init: hooks build
    @for volume in agentic-codex agentic-claude agentic-coderabbit; do docker volume create "$volume"; done
    @just versions

hooks:
    @test -d .git || { echo "Initialize from a standalone clone. Create worktrees inside Codex."; exit 1; }
    git config --local core.hooksPath .githooks

validate:
    {{ compose }} --profile agents config --quiet

build: validate
    {{ compose }} build development

dev:
    COMPOSE_PROJECT_NAME={{ project }} devcontainer up --workspace-folder .

shell: dev
    {{ compose }} exec development bash

stop:
    {{ compose }} down

versions:
    {{ run }} -T development bash -ec 'mise --version; just --version; uv --version; sfw --version; codex --version; claude --version; coderabbit --version'

login-codex:
    {{ run }} codex codex login --device-auth

login-claude:
    {{ run }} claude-test claude auth login

login-coderabbit:
    docker run --rm -it --init --network host --cap-drop ALL --security-opt no-new-privileges \
        --mount type=volume,source=agentic-coderabbit,target=/home/developer/.coderabbit \
        {{ project }}-dev:local coderabbit auth login --no-browser

auth-status:
    #!/usr/bin/env bash
    failed=0
    check_login() {
        if {{ run }} -T "$@" >/dev/null 2>&1; then
            echo "$2 authenticated"
        else
            echo "Check just login-$2"
            failed=1
        fi
    }
    check_login codex codex login status
    check_login claude-test claude auth status
    check_login coderabbit coderabbit auth status
    exit "$failed"

_check-memory:
    @refs="$(git for-each-ref --format='%(refname)' refs/replace)" && { [[ -z "$refs" ]] || { echo "Use a clone without Git replacement refs"; exit 1; }; }
    @hidden="$(git ls-files --others -- ':(glob)**/CLAUDE*.md' ':(glob)**/.mcp.json' ':(glob)**/.claude/**' ':(exclude).worktrees/**')" && { [[ -z "$hidden" ]] || { echo "Unexpected reviewer instructions: $hidden"; exit 1; }; }

# Write only independent acceptance tests.
accept task: _check-memory
    @{{ run }} -T claude-test claude --strict-mcp-config --setting-sources project --agent test-engineer --permission-mode dontAsk -p "Write tests under tests/acceptance only. $1" </dev/null

# Docker supplies the sandbox. Keep the checkout free of secrets.
implement task: _check-memory
    #!/usr/bin/env bash
    set -euo pipefail
    test -d .git || { echo "Launch Codex from the standalone clone"; exit 1; }
    branch="$(git symbolic-ref --short HEAD)"
    [[ "$branch" != main ]] || { echo "Switch to a feature branch first"; exit 1; }
    .githooks/pre-commit
    [[ "$(git config --local core.hooksPath)" == .githooks ]] || { echo "Run just hooks first"; exit 1; }
    main="$(git rev-parse --verify -q refs/heads/main || true)"
    before="$(git rev-parse HEAD)"
    protected=(tests/acceptance justfile .githooks .gitattributes .devcontainer .codex .claude mise.toml AGENTS.md CLAUDE.md .coderabbit.yaml docs/quality-gates.md ':(glob)**/CLAUDE*.md' ':(glob)**/.claude/**' ':(glob)**/.mcp.json')
    changes="$(git status --porcelain --untracked-files=all -- "${protected[@]}")"
    [[ -z "$changes" ]] || { echo "Commit protected changes first: $changes"; exit 1; }
    name="$(git config user.name)"
    email="$(git config user.email)"
    {{ run }} -T -e GIT_AUTHOR_NAME="$name" -e GIT_AUTHOR_EMAIL="$email" \
        -e GIT_COMMITTER_NAME="$name" -e GIT_COMMITTER_EMAIL="$email" \
        codex codex -a never -s danger-full-access exec -- "$1" </dev/null
    [[ "$(git symbolic-ref --short HEAD)" == "$branch" ]]
    [[ "$(git rev-parse --verify -q refs/heads/main || true)" == "$main" ]]
    git merge-base --is-ancestor "$before" HEAD
    git log --format=%s "$before..HEAD" | while IFS= read -r subject; do .githooks/commit-msg /dev/stdin <<<"$subject"; done
    git -c core.fsmonitor=false diff --exit-code "$before" HEAD -- "${protected[@]}"
    git -c core.fsmonitor=false diff --cached --exit-code HEAD -- "${protected[@]}"
    just _check-memory

review base="main": _check-memory
    @base="$(git merge-base -- "$1" HEAD)" && git diff --no-ext-diff "$base" -- | {{ run }} -T claude-review claude --strict-mcp-config --setting-sources project --agent code-reviewer --permission-mode dontAsk -p 'Review this diff against AGENTS.md and the checked-out files. End with a line containing only APPROVED, CHANGES_REQUIRED or BLOCKED.' | awk '{print} NF {last=$0} END {exit last != "APPROVED"}'

review-usage:
    {{ run }} -T coderabbit coderabbit usage

rabbit base="main": _check-memory
    @git rev-parse --verify --end-of-options "$1^{commit}" >/dev/null
    @{{ run }} -T coderabbit coderabbit review --agent --gate major --base="$1" --context justfile AGENTS.md docs/quality-gates.md </dev/null

format:
    just --unstable --fmt

format-check:
    git diff --check "$(git hash-object -t tree /dev/null)"
    just --unstable --fmt --check

lint:
    bash -n .githooks/pre-commit
    bash -n .githooks/commit-msg
    bash -n .githooks/prepare-commit-msg
    jq -e . .devcontainer/devcontainer.json .claude/settings.json >/dev/null

test-acceptance:
    test -f tests/acceptance/template.sh
    for suite in tests/acceptance/*.sh; do bash "$suite"; done

verify: format-check lint test-acceptance
