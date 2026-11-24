#!/usr/bin/env bash
set -euo pipefail
: "${GODOT_BIN:?Install Godot first or set GODOT_BIN to Godot 4.5.2 standard}"
CI_LOG_DIR="${CI_LOG_DIR:-${RUNNER_TEMP:-/tmp}/flashmobileshop-validation}"
mkdir -p "$CI_LOG_DIR"
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/import.log" --timeout 600 -- \
  "$GODOT_BIN" --headless --path . --editor --import
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/resources.log" --timeout 120 -- \
  python3 tools/ci/check_resources.py .
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/geometry-tools.log" --timeout 60 -- \
  python3 -c "from tools.art.validate_glb import validate; validate('repair_tools', 12000)"
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/tests.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_tests.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/backend.log" --timeout 120 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_backend.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/save-migration.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_save_migration.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/queue-save.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_queue_save.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/queue-snapshot.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_queue_snapshot.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/queue-adversarial.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_queue_snapshot_adversarial.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/queue-runtime.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_queue_runtime.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/queue-selection.log" --timeout 300 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_queue_selection.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/supplies.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_supplies.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/pointer.log" --timeout 240 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_pointer.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/repair-ux.log" --timeout 120 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_repair_ux.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/mobile-ui.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_mobile_ui.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/customer-routes.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_customer_routes.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/order-handoff.log" --timeout 180 -- \
  "$GODOT_BIN" --headless --path . --script res://tests/run_order_handoff.gd
python3 tools/ci/run_logged.py --log "$CI_LOG_DIR/launch.log" --timeout 120 -- \
  "$GODOT_BIN" --headless --path . --quit-after 120 -- --test-mode --test-slot=ci-launch
