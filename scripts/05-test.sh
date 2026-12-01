#!/bin/sh
# Step 5: call every model of models.conf with the virtual key (chat/completions, else /v1/responses).
# Idempotent. Works wherever the gateway is installed (this repository, ~/litellm-gateway, or LITELLM_DIR).
# Settings: litellm-setup.conf at the repository root, or environment variables (see litellm-setup.conf.example).
set -eu
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_DIR/scripts/lib/common.sh"
where
wait_gateway
do_test
