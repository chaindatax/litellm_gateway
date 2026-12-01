#!/bin/sh
# Step 4: register the models of models.conf (one '<copilot-id> [drop_params]' per line). Needs only the credential.
# Idempotent. Works wherever the gateway is installed (this repository, ~/litellm-gateway, or LITELLM_DIR).
# Settings: litellm-setup.conf at the repository root, or environment variables (see litellm-setup.conf.example).
set -eu
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_DIR/scripts/lib/common.sh"
where
wait_gateway
do_models
