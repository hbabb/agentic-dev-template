#!/usr/bin/env bash
# Exercise the host-side Just guards without Docker or provider accounts.
set -euo pipefail
unset CODEX_IMPLEMENTING
# Detach disposable repositories from Git variables inherited from hooks.
unset $(git rev-parse --local-env-vars)
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export PATH="$work:$PATH" XDG_RUNTIME_DIR="$work" XDG_STATE_HOME="$work" HOME="$work"
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
cat > "$work/docker" <<'STUB'
#!/usr/bin/env bash
set -eu
touch "$HOME/launched"
case "$scenario" in
    unstaged) echo changed >> AGENTS.md ;;
    adr) echo changed >> docs/adr/0001-local-development.md; git add docs/adr ;;
    workflow)
        echo changed >> .github/workflows/verify.yml
        git commit --quiet -am 'ci: simulate workflow edit' ;;
    success|interrupted)
        git commit --quiet --allow-empty -m 'test(workflow): simulate implementation'
        if [[ $scenario == interrupted ]]; then exit 42; fi ;;
esac
STUB
chmod +x "$work/docker"

reject() {
    if just "$@" >"$work/log" 2>&1; then
        echo "Unexpected success for $scenario running just $*" >&2
        exit 1
    fi
}

export scenario
for scenario in success unstaged adr workflow interrupted; do
    git init --quiet --initial-branch=test/workflow-fixture "$work/$scenario"
    cd "$work/$scenario"
    cp -R "$root"/{justfile,.githooks,.github,docs,AGENTS.md} .
    git config user.name Test
    git config user.email test@example.invalid
    git config core.hooksPath .githooks
    git add .
    git commit --quiet -m 'test: prepare guard fixture'
    rm -f "$work/launched"
    if [[ $scenario == success ]]; then
        just implement fixture
    else
        reject implement fixture
        test -s .git/info/codex-baseline
    fi
    test -f "$work/launched" || { cat "$work/log" >&2; exit 1; }
done

# The interrupted run advanced HEAD. A new run must not silently accept it.
rm "$work/launched"
reject implement fixture
reject verify
grep -q "just recover" "$work/log"
reject review HEAD
reject rabbit HEAD
test ! -e "$work/launched"
just recover
scenario=success
just implement fixture
