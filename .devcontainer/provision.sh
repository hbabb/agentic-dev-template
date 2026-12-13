#!/usr/bin/env bash

set -euo pipefail

cd /workspace

# Trust the approved project toolchain configuration.
mise trust

# Install package managers and development tools.
mise install node uv just npm:sfw

# Install Python through uv and synchronize with mise.
uv python install 3.15
mise sync python --uv

# Install the required AI agent tooling.
case "${AGENT_ROLE:-development}" in
development)
	sfw npm install -g @openai/codex
	sfw npm install -g @anthropic-ai/claude-code
	;;
codex)
	sfw npm install -g @openai/codex
	;;
claude-test | claude-review)
	sfw npm install -g @anthropic-ai/claude-code
	;;
coderabbit)
	installer="$(mktemp)"
	curl -fsSL https://cli.coderabbit.ai/install.sh \
		-o "$installer"
	sh "$installer" </dev/null
	rm -f "$installer"
	;;
*)
	echo "ERROR: Unknown agent role: ${AGENT_ROLE}"
	exit 1
	;;
esac

# Refresh mise executable shims.
mise reshim

echo "Provisioning complete: ${AGENT_ROLE:-development}"
