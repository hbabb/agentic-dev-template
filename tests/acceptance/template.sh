#!/usr/bin/env bash

# Acceptance tests for the Git hooks that enforce the "Version Control" rules
# in AGENTS.md: branch naming and Conventional Commits 1.0.0.
#
# Every case runs a real `git commit` in its own disposable repository, so only
# observable behavior (commit created or refused) is asserted.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Isolate from the caller's repository and Git configuration.
# shellcheck disable=SC2046 # The variable names must be word-split.
unset $(git rev-parse --local-env-vars)
export HOME="$work" XDG_CONFIG_HOME="$work" LC_ALL=C
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.invalid

total=0
failed=0

# check accept|reject BRANCH MESSAGE
check() {
    local expected="$1" branch="$2" message="$3" repo output actual=reject

    total=$((total + 1))
    repo="$work/repo-$total"

    # Setup errors abort the run: they are not test results.
    git init --quiet --template= --initial-branch="$branch" "$repo"
    cp -Rp "$root/.githooks" "$repo/.githooks"
    git -C "$repo" config core.hooksPath .githooks

    if output="$(git -C "$repo" commit --allow-empty -m "$message" 2>&1)"; then
        actual=accept
    fi

    # A refused commit must leave no commit behind, and vice versa.
    if git -C "$repo" rev-parse --quiet --verify HEAD >/dev/null; then
        [[ "$actual" == accept ]] || actual="reject-but-committed"
    else
        [[ "$actual" == reject ]] || actual="accept-but-no-commit"
    fi

    if [[ "$actual" != "$expected" ]]; then
        failed=$((failed + 1))
        printf 'FAIL: expected %s, got %s: branch=%q message=%q\n%s\n' \
            "$expected" "$actual" "$branch" "$message" "$output" >&2
    fi
}

types=(feat fix docs style refactor perf test build ci chore revert)

# Every allowed type works as a branch prefix and as a commit type.
for type in "${types[@]}"; do
    check accept "$type/valid-name" "$type: add thing"
    check accept "$type/valid-name" "$type(scope): add thing"
done

# Branch descriptions: kebab-case boundaries.
for branch in feat/a feat/api2 fix/2-retries chore/one-two-three; do
    check accept "$branch" 'chore: add thing'
done

for branch in \
    topic \
    feat \
    feature/add-thing \
    Feat/add-thing \
    feat-add-thing \
    feat/Add-thing \
    feat/add_thing \
    feat/add.thing \
    feat/-add-thing \
    feat/add-thing- \
    feat/add--thing \
    feat/add/thing \
    user/feat/add-thing; do
    check reject "$branch" 'chore: add thing'
done

# Breaking changes and bodies.
check accept feat/valid-name 'feat!: drop old interface'
check accept feat/valid-name 'feat(api)!: drop old interface'
check accept feat/valid-name $'feat: add thing\n\nExplain why.'
check accept feat/valid-name \
    $'feat: change interface\n\nBREAKING CHANGE: old clients must upgrade.'

# Malformed subjects.
for message in \
    'add thing' \
    'feat add thing' \
    'feat:add thing' \
    'feat : add thing' \
    'feat:' \
    'feat: ' \
    ': add thing' \
    '(api): add thing' \
    'feat(): add thing' \
    'feat(api: add thing' \
    'feat (api): add thing' \
    'feat!(api): add thing' \
    ' feat: add thing' \
    $'add thing\n\nfeat: valid line in the body only'; do
    check reject feat/valid-name "$message"
done

printf '%d cases, %d failed\n' "$total" "$failed"
((failed == 0))
