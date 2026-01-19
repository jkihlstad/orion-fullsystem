#!/usr/bin/env bash
set -euo pipefail

ENV_FILE="${1:-tools/golden_flow/.env}"
if [[ ! -f "$ENV_FILE" ]]; then
  echo "Missing env file: $ENV_FILE"
  echo "Copy tools/golden_flow/env.example -> tools/golden_flow/.env and fill it in."
  exit 1
fi

set -a
source "$ENV_FILE"
set +a

python3 tools/golden_flow/golden_flow.py
