#!/bin/sh
# Step 1 - authentication: GitHub Copilot credential (per_user_oauth on GHE_HOST), virtual key written to
# KEY_FILE (mode 600, never printed), then GitHub connection (device code: open the URL shown, enter the code).
# Idempotent: skips what already exists, safe to run again. Works wherever the gateway is installed
# (this repository, ~/litellm-gateway, LITELLM_DIR, or the running container).
# Settings: litellm-setup.conf at the repository root, or environment variables (see litellm-setup.conf.example).
set -eu
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_DIR/scripts/lib/common.sh"
where
wait_gateway
do_credential
do_key
do_connect
