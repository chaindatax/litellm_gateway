#!/bin/sh
# Step 2 - models: register the models of models.conf ('<copilot-id> [drop_params]' per line), then call
# each one with the virtual key. Add a line to models.conf and run it again to add a model.
# Idempotent: skips what already exists, safe to run again. Works wherever the gateway is installed
# (this repository, ~/litellm-gateway, LITELLM_DIR, or the running container).
# Settings: litellm-setup.conf at the repository root, or environment variables (see litellm-setup.conf.example).
set -eu
REPO_DIR=$(cd "$(dirname "$0")/.." && pwd -P)
. "$REPO_DIR/scripts/lib/common.sh"
where
wait_gateway
do_models
do_test
