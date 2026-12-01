#!/usr/bin/env bash
# Compatibility entrypoint for the daily fleet update.
set -euo pipefail
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
exec bash "$ROOT/scripts/update-all.sh" --studio "$@"
