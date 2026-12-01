#!/bin/sh
# Step 2: create a virtual key owned by LITELLM_USER and write it to KEY_FILE (mode 600, never printed).
# Idempotent. Works wherever the gateway is installed (this repository, ~/litellm-gateway, or LITELLM_DIR).
# Settings: litellm-setup.conf at the repository root, or environment variables (see litellm-setup.conf.example).
set -eu
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_DIR/scripts/lib/common.sh"
where
wait_gateway
do_key
