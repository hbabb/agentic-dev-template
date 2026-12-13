#!/usr/bin/env bash

set -euo pipefail

cd /workspace

# Trust the project toolchain configuration.
mise trust

# Install package managers and development tools.
# Python is managed separately through uv.
mise install node uv just npm:sfw

# Install Python through uv and synchronize with mise.
uv python install 3.15
mise sync python --uv

# Install Codex through Socket Firewall.
sfw npm install -g @openai/codex

# Refresh mise executable shims.
mise reshim

echo "Development environment provisioning complete."
