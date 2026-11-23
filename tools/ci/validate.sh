#!/usr/bin/env bash
set -euo pipefail
: "${GODOT_BIN:?Install Godot first or set GODOT_BIN to Godot 4.5.2 standard}"
CI_LOG_DIR="${CI_LOG_DIR:-${RUNNER_TEMP:-/tmp}/flashmobileshop-validation}"
mkdir -p "$CI_LOG_DIR"
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/import.log" --timeout 600 -- \
  "$GODOT_BIN" --headless --path . --editor --import
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/resources.log" --timeout 120 -- \
  python3 tools/ci/check_resources.py .
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/tests.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_tests.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/launch.log" --timeout 120 -- \
  "$GODOT_BIN" --headless --path . --quit-after 120
