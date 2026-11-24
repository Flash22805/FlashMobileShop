extends SceneTree

const D = preload("res://scripts/repair_domain.gd")
const S = preload("res://scripts/repair_save.gd")
const C = preload("res://scripts/repair_controller.gd")

var checks: int = 0
var failures: int = 0
var slots: Array[String] = []

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	var fixtures: Array[Dictionary] = _legacy_fixtures()
	for fixture in fixtures:
		_check_migration(fixture["label"], fixture["data"])
	_check_all_progress_masks()
	_check_invalid_v1()
	_check_namespace_and_crash_windows()
	_check_corrupt_recovery()
	_check_future_version_write_block()
	_check_manual_missing_load()
	_check_reservation_lifecycle()
	_check_legacy_ledger_metadata()
	_check_frozen_v2_reader()
	_check_start_migration_write_failure()
	_cleanup_all()
	print("SAVE MIGRATION CHECKS: %d passed, %d failed, %d total" % [checks - failures, failures, checks])
	quit(1 if failures else 0)

func _legacy_fixtures() -> Array[Dictionary]:
	var fixtures: Array[Dictionary] = []
	var d: RepairDomain = D.new()
	_add_fixture(fixtures, "empty", d)
	d.make_offer("Offered")
	_add_fixture(fixtures, "offered", d)
	d.accept_offer()
	_add_fixture(fixtures, "diagnose", d)
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	_add_fixture(fixtures, "remove_cover", d)
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	_add_fixture(fixtures, "remove_screws_empty", d)
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	_add_fixture(fixtures, "disconnect_flex", d)
	d.apply_action("disconnect_flex", _flex("tray"))
	_add_fixture(fixtures, "remove_battery", d)
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	d.buy_battery()
	_add_fixture(fixtures, "install_battery_reserved", d)
	d.apply_action("install_battery", _battery())
	_add_fixture(fixtures, "connect_flex", d)
	d.apply_action("connect_flex", _flex("connector"))
	_add_fixture(fixtures, "tighten_screws_empty", d)
	for index in range(8): d.apply_action("tighten_screw", _screw(index, "phone"))
	_add_fixture(fixtures, "replace_cover", d)
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	_add_fixture(fixtures, "quality", d)
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	_add_fixture(fixtures, "issue", d)
	d.apply_action("issue")
	_add_fixture(fixtures, "complete", d)
	d.set_setting("language", "en")
	d.set_setting("reduced_motion", true)
	d.make_offer("After history")
	_add_fixture(fixtures, "history_and_settings", d)
	var mixed_history: RepairDomain = D.new()
	_complete_order(mixed_history, "Completed history")
	mixed_history.make_offer("Declined history")
	mixed_history.decline_offer()
	mixed_history.make_offer("Cancelled history")
	mixed_history.accept_offer()
	mixed_history.cancel_order()
	mixed_history.make_offer("Current offer")
	mixed_history.set_setting("language", "en")
	mixed_history.set_setting("reduced_motion", true)
	_add_fixture(fixtures, "mixed_terminal_history", mixed_history)
	var declined: RepairDomain = D.new()
	declined.make_offer("Declined")
	declined.decline_offer()
	_add_fixture(fixtures, "declined", declined)
	var cancelled: RepairDomain = D.new()
	cancelled.make_offer("Cancelled")
	cancelled.accept_offer()
	cancelled.buy_battery()
	cancelled.cancel_order()
	_add_fixture(fixtures, "cancelled_with_unused_stock", cancelled)
	var rework: RepairDomain = D.new()
	_open_until_install(rework)
	rework.record_rejection("wrong_tool", "connect_flex")
	rework.apply_action("connect_flex", _flex("connector"))
	for index in range(8): rework.apply_action("tighten_screw", _screw(index, "phone"))
	rework.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	rework.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	_add_fixture(fixtures, "rework", rework)
	var unused: RepairDomain = D.new()
	unused.buy_battery()
	_add_fixture(fixtures, "standalone_unused_stock", unused)
	return fixtures

func _add_fixture(fixtures: Array[Dictionary], label: String, domain: RepairDomain) -> void:
	fixtures.append({"label": label, "data": _as_v1(domain.snapshot())})

func _as_v1(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = snapshot.duplicate(true)
	result["version"] = 1
	result.erase("next_supply_id")
	result.erase("supplies")
	result.erase("reservation")
	return result

func _as_v2(snapshot: Dictionary) -> Dictionary:
	var result: Dictionary = snapshot.duplicate(true)
	result["version"] = 2
	return result

func _check_migration(label: String, v1: Dictionary) -> void:
	check(D.validate_v1_snapshot(v1).is_empty(), "valid v1 fixture: " + label)
	var migrated: Dictionary = D.migrate_v1_to_v2(v1)
	check(not migrated.is_empty() and D.validate_v2_snapshot(migrated).is_empty(), "migrates valid v1: " + label)
	if migrated.is_empty(): return
	for key in ["cash", "inventory", "order", "ledger", "settings", "history", "next_order_id"]:
		check(migrated[key] == v1[key], "preserves v1 field %s: %s" % [key, label])
	check(migrated["version"] == 2 and migrated["supplies"] == [] and migrated["next_supply_id"] == 1, "v2 foundation fields: " + label)
	var expected: Dictionary = {}
	if not v1["order"].is_empty() and v1["order"]["phase"] not in ["offered", "complete", "cancelled", "declined"] and not v1["order"]["battery_installed"] and int(v1["inventory"][D.BATTERY_ID]) == 1:
		expected = {"order_id": v1["order"]["id"], "item": D.BATTERY_ID, "quantity": 1}
	check(migrated["reservation"] == expected, "derives reservation: " + label)
	var migrated_v3: Dictionary = D.migrate_v2_to_v3(migrated)
	check(not migrated_v3.is_empty() and D.validate_snapshot(migrated_v3).is_empty(), "strict v2 to v3 migration: " + label)
	for key in ["cash", "inventory", "order", "ledger", "settings", "history", "next_order_id", "next_supply_id", "supplies", "reservation"]:
		check(migrated_v3[key] == migrated[key], "v2 to v3 preserves %s: %s" % [key, label])
	check(migrated_v3["version"] == 3, "canonical migration version is v3: " + label)
	var restored: RepairDomain = D.new()
	check(restored.restore(v1) and restored.snapshot() == migrated_v3, "v1 restore produces canonical v3: " + label)
	var serialized: Variant = JSON.parse_string(JSON.stringify(migrated_v3))
	var roundtrip: RepairDomain = D.new()
	check(roundtrip.restore(serialized) and roundtrip.snapshot() == migrated_v3, "v3 JSON roundtrip: " + label)

func _check_all_progress_masks() -> void:
	var removal: RepairDomain = D.new()
	removal.make_offer("Mask removal")
	removal.accept_offer()
	removal.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	removal.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for mask in range(255):
		var v1: Dictionary = _as_v1(removal.snapshot())
		v1["order"]["removed_screws"] = mask
		check(D.validate_v1_snapshot(v1).is_empty(), "v1 removal mask %d" % mask)
		check(not D.migrate_v1_to_v2(v1).is_empty(), "migrates removal mask %d" % mask)
	var tightening: RepairDomain = D.new()
	_open_until_tighten(tightening)
	for mask in range(255):
		var v1: Dictionary = _as_v1(tightening.snapshot())
		v1["order"]["tightened_screws"] = mask
		check(D.validate_v1_snapshot(v1).is_empty(), "v1 tightening mask %d" % mask)
		check(not D.migrate_v1_to_v2(v1).is_empty(), "migrates tightening mask %d" % mask)

func _check_invalid_v1() -> void:
	var d: RepairDomain = D.new()
	d.make_offer("Invalid fixture")
	d.accept_offer()
	var valid: Dictionary = _as_v1(d.snapshot())
	var invalid: Dictionary = valid.duplicate(true)
	invalid["inventory"][D.BATTERY_ID] = 2
	check(D.validate_v1_snapshot(invalid) == "invalid_inventory" and D.migrate_v1_to_v2(invalid).is_empty(), "v1 stock bound rejected before migration")
	invalid = valid.duplicate(true)
	invalid["version"] = 99
	check(D.validate_v1_snapshot(invalid) == "unsupported_version" and D.migrate_v1_to_v2(invalid).is_empty(), "future legacy version is not upgraded")
	check(D.validate_v1_snapshot({"version":3}) == "incomplete_save", "legacy v1 validator keeps its original required-field precedence")
	var minimal_future_shapes: Array[Dictionary] = [{"version":4}, {"version":99.0}]
	for future_shape in minimal_future_shapes:
		check(D.validate_snapshot(future_shape) == "unsupported_version", "public save dispatch identifies a minimal future version before schema checks")
		check(D.validate_v2_snapshot(future_shape) == "unsupported_version", "frozen v2 validator identifies any later version before schema checks")
	check(D.validate_v2_snapshot({"version":3}) == "unsupported_version", "frozen v2 validator rejects the full supplier version")
	invalid = valid.duplicate(true)
	invalid["order"]["phase"] = "complete"
	check(not D.validate_v1_snapshot(invalid).is_empty() and D.migrate_v1_to_v2(invalid).is_empty(), "impossible v1 phase is rejected")
	var unchanged: RepairDomain = D.new()
	var before: Dictionary = unchanged.snapshot()
	check(not unchanged.restore(invalid) and unchanged.snapshot() == before, "invalid v1 restore leaves runtime state unchanged")
	invalid = valid.duplicate(true)
	invalid["ledger"].append({"kind":"supply_cost", "item":D.BATTERY_ID, "amount":-1500, "balance":148500, "order_id":""})
	check(not D.validate_v1_snapshot(invalid).is_empty(), "v1 supplier ledger extension is rejected")
	var slot: String = _slot("invalidv1")
	var bytes: PackedByteArray = JSON.stringify(invalid).to_utf8_buffer()
	_write_bytes(S._legacy_path(slot), bytes)
	var loaded: Dictionary = S.load_slot(slot)
	check(not loaded.get("ok", false) and loaded.get("error", "") == "no_valid_save", "invalid legacy file blocks migration")
	check(FileAccess.get_file_as_bytes(S._legacy_path(slot)) == bytes and not FileAccess.file_exists(S._path(slot)), "invalid v1 bytes stay untouched and no v2 is created")

func _check_namespace_and_crash_windows() -> void:
	var slot: String = _slot("namespace")
	var legacy_domain: RepairDomain = D.new()
	legacy_domain.make_offer("Legacy active")
	legacy_domain.accept_offer()
	legacy_domain.buy_battery()
	legacy_domain.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	var v1: Dictionary = _as_v1(legacy_domain.snapshot())
	var legacy_bytes: PackedByteArray = JSON.stringify(v1).to_utf8_buffer()
	_write_bytes(S._legacy_path(slot), legacy_bytes)
	var migrated: Dictionary = S.load_slot(slot)
	check(migrated.get("ok", false) and migrated.get("source", "") == "legacy_primary", "first load migrates the v1 primary")
	check(migrated["data"]["order"]["phase"] == "remove_cover" and migrated["data"]["reservation"].get("order_id") == "battery-1", "partial repair and reservation survive migration")
	check(FileAccess.get_file_as_bytes(S._legacy_path(slot)) == legacy_bytes, "legacy primary remains byte-identical")
	check(S._path(slot).contains("saves_v2") and S._path(slot) != S._legacy_path(slot), "v2 and v1 namespaces are isolated")
	var stale: Dictionary = v1.duplicate(true)
	stale["settings"]["language"] = "en"
	var stale_bytes: PackedByteArray = JSON.stringify(stale).to_utf8_buffer()
	_write_bytes(S._legacy_path(slot), stale_bytes)
	var authoritative: Dictionary = S.load_slot(slot)
	check(authoritative.get("ok", false) and authoritative["data"]["settings"]["language"] == "ru", "v2 remains authoritative over changed stale v1 source")
	check(FileAccess.get_file_as_bytes(S._legacy_path(slot)) == stale_bytes, "later load does not modify legacy v1 source")

	var crash_slot: String = _slot("migtemp")
	var legacy_empty: Dictionary = _as_v1(D.new().snapshot())
	var future_snapshot: Dictionary = _as_v2(D.new().snapshot())
	future_snapshot["settings"]["language"] = "en"
	_write_bytes(S._legacy_path(crash_slot), JSON.stringify(legacy_empty).to_utf8_buffer())
	_write_text(S._path(crash_slot) + ".tmp", JSON.stringify(future_snapshot))
	var recovered_temp: Dictionary = S.load_slot(crash_slot)
	check(recovered_temp.get("ok", false) and recovered_temp.get("source", "") == "temporary" and recovered_temp["data"]["settings"]["language"] == "en", "valid v2 first-save temp completes a migration crash window")
	check(FileAccess.get_file_as_bytes(S._legacy_path(crash_slot)) == JSON.stringify(legacy_empty).to_utf8_buffer(), "crash recovery leaves v1 rollback source intact")

	var legacy_recovery_slot: String = _slot("legacyrec")
	var older: RepairDomain = D.new()
	older.set_setting("language", "ru")
	var newer: RepairDomain = D.new()
	newer.set_setting("language", "en")
	_write_text(S._legacy_path(legacy_recovery_slot), "not-json")
	_write_text(S._legacy_path(legacy_recovery_slot) + ".rollback", JSON.stringify(_as_v1(newer.snapshot())))
	_write_text(S._legacy_path(legacy_recovery_slot) + ".bak", JSON.stringify(_as_v1(older.snapshot())))
	var legacy_recovered: Dictionary = S.load_slot(legacy_recovery_slot)
	check(legacy_recovered.get("ok", false) and legacy_recovered.get("source", "") == "legacy_rollback" and legacy_recovered["data"]["settings"]["language"] == "en", "migration selects valid legacy rollback before backup")
	check(FileAccess.get_file_as_bytes(S._legacy_path(legacy_recovery_slot)) == "not-json".to_utf8_buffer(), "legacy corrupt primary is preserved in place")
	var legacy_temp_slot: String = _slot("legacytmp")
	_write_text(S._legacy_path(legacy_temp_slot) + ".tmp", JSON.stringify(legacy_empty))
	var legacy_temp_bytes: PackedByteArray = FileAccess.get_file_as_bytes(S._legacy_path(legacy_temp_slot) + ".tmp")
	var legacy_temp: Dictionary = S.load_slot(legacy_temp_slot)
	check(legacy_temp.get("ok", false) and legacy_temp.get("source", "") == "legacy_temporary", "first v1 temp is eligible without stable or corrupt legacy evidence")
	check(FileAccess.get_file_as_bytes(S._legacy_path(legacy_temp_slot) + ".tmp") == legacy_temp_bytes, "legacy first-save temp remains untouched")
	var blocked_temp_slot: String = _slot("legacyblock")
	_write_text(S._legacy_path(blocked_temp_slot), "corrupt legacy primary")
	_write_text(S._legacy_path(blocked_temp_slot) + ".tmp", JSON.stringify(legacy_empty))
	var blocked_temp: Dictionary = S.load_slot(blocked_temp_slot)
	check(not blocked_temp.get("ok", false) and not blocked_temp.get("not_found", false), "corrupt stable v1 evidence prevents temp fallback")

	var corrupt_v2_slot: String = _slot("v2blocks")
	var legacy_valid_bytes: PackedByteArray = JSON.stringify(legacy_empty).to_utf8_buffer()
	_write_bytes(S._legacy_path(corrupt_v2_slot), legacy_valid_bytes)
	var corrupt_v2_bytes: PackedByteArray = PackedByteArray([255, 0, 123, 128])
	_write_bytes(S._path(corrupt_v2_slot), corrupt_v2_bytes)
	var blocked: Dictionary = S.load_slot(corrupt_v2_slot)
	check(not blocked.get("ok", false) and not blocked.get("not_found", false), "corrupt v2 evidence prevents stale v1 fallback")
	check(FileAccess.get_file_as_bytes(S._legacy_path(corrupt_v2_slot)) == legacy_valid_bytes, "v1 remains intact when v2 evidence is corrupt")

func _check_corrupt_recovery() -> void:
	var slot: String = _slot("v2recover")
	var base: Dictionary = D.new().snapshot()
	var older: Dictionary = base.duplicate(true)
	older["settings"]["language"] = "ru"
	var rollback: Dictionary = base.duplicate(true)
	rollback["settings"]["language"] = "en"
	var primary_bytes: PackedByteArray = PackedByteArray([255, 254, 0, 123, 128, 13, 10])
	_write_bytes(S._path(slot), primary_bytes)
	_write_text(S._path(slot) + ".rollback", JSON.stringify(rollback))
	_write_text(S._path(slot) + ".bak", JSON.stringify(older))
	_write_text(S._path(slot) + ".tmp", JSON.stringify(base))
	var recovered: Dictionary = S.load_slot(slot)
	check(recovered.get("ok", false) and recovered.get("source", "") == "rollback" and recovered["data"]["settings"]["language"] == "en", "corrupt primary recovers the committed rollback before backup/temp")
	check(_evidence_has_bytes(S._path(slot), primary_bytes), "corrupt primary bytes are retained exactly")

	var bad_rollback_slot: String = _slot("badroll")
	_write_text(S._path(bad_rollback_slot), "{bad json")
	_write_text(S._path(bad_rollback_slot) + ".rollback", "broken rollback")
	_write_text(S._path(bad_rollback_slot) + ".bak", JSON.stringify(older))
	var backup: Dictionary = S.load_slot(bad_rollback_slot)
	check(backup.get("ok", false) and backup.get("source", "") == "backup" and backup["data"]["settings"]["language"] == "ru", "corrupt primary and rollback recover the valid backup")
	check(_evidence_has_bytes(S._path(bad_rollback_slot) + ".rollback", "broken rollback".to_utf8_buffer()), "corrupt rollback bytes are retained")

	var malformed_current_slot: String = _slot("malformed")
	var malformed_current: String = "{\"version\":3}"
	_write_text(S._path(malformed_current_slot), malformed_current)
	_write_text(S._path(malformed_current_slot) + ".bak", JSON.stringify(older))
	var malformed_recovery: Dictionary = S.load_slot(malformed_current_slot)
	check(malformed_recovery.get("ok", false) and malformed_recovery.get("source", "") == "backup", "malformed current-version primary still recovers a compatible backup")
	check(_evidence_has_bytes(S._path(malformed_current_slot), malformed_current.to_utf8_buffer()), "malformed current-version primary bytes remain exact evidence")

	var invalid_temp_slot: String = _slot("badtemp")
	var v1: Dictionary = _as_v1(D.new().snapshot())
	_write_text(S._legacy_path(invalid_temp_slot), JSON.stringify(v1))
	_write_text(S._path(invalid_temp_slot) + ".tmp", "uncommitted garbage")
	var invalid_temp: Dictionary = S.load_slot(invalid_temp_slot)
	check(not invalid_temp.get("ok", false) and not invalid_temp.get("not_found", false), "invalid v2 temp evidence fails closed instead of migrating v1")
	check(FileAccess.file_exists(S._legacy_path(invalid_temp_slot)), "failed migration leaves legacy source intact")

func _check_future_version_write_block() -> void:
	var slot: String = _slot("future")
	var future: Dictionary = D.new().snapshot()
	future["version"] = 99
	var future_bytes: PackedByteArray = JSON.stringify(future).to_utf8_buffer()
	var valid_backup: Dictionary = D.new().snapshot()
	valid_backup["settings"]["language"] = "en"
	_write_text(S._path(slot) + ".bak", JSON.stringify(valid_backup))
	_write_bytes(S._path(slot), future_bytes)
	_write_text(S._legacy_path(slot), JSON.stringify(_as_v1(D.new().snapshot())))
	var loaded: Dictionary = S.load_slot(slot)
	check(not loaded.get("ok", false) and loaded.get("error", "") == "unsupported_version", "future primary fails closed without v2 or v1 fallback")
	var save_attempt: Dictionary = S.save_slot(slot, D.new().snapshot())
	check(not save_attempt.get("ok", false) and save_attempt.get("error", "") == "unsupported_version", "normal save cannot replace a future primary")
	check(FileAccess.get_file_as_bytes(S._path(slot)) == future_bytes, "future primary remains byte-identical after blocked save")
	var controller: RepairController = C.new()
	controller.start(slot)
	check(controller.write_blocked, "controller blocks writes after unsupported load")
	controller.create_offer("Blocked offer")
	check(FileAccess.get_file_as_bytes(S._path(slot)) == future_bytes, "controller mutations cannot overwrite blocked future data")
	check(not controller.save_manual() and FileAccess.get_file_as_bytes(S._path(slot)) == future_bytes, "manual save remains blocked")
	controller.new_game()
	check(not controller.write_blocked and controller.last_save_ok, "explicit new game clears the write block")
	var reset: Dictionary = S._read_snapshot(S._path(slot))
	check(reset.get("ok", false) and reset["data"]["version"] == 3, "explicit reset writes a canonical v3 snapshot")
	check(_evidence_has_bytes(S._path(slot), future_bytes), "explicit reset preserves unsupported bytes as evidence")
	controller.free()

	var future_rollback_slot: String = _slot("futroll")
	_write_text(S._path(future_rollback_slot), "bad primary")
	_write_text(S._path(future_rollback_slot) + ".rollback", JSON.stringify(future))
	_write_text(S._path(future_rollback_slot) + ".bak", JSON.stringify(valid_backup))
	var future_rollback: Dictionary = S.load_slot(future_rollback_slot)
	check(not future_rollback.get("ok", false) and future_rollback.get("error", "") == "unsupported_version", "future authoritative rollback blocks older backup recovery")
	var future_backup_slot: String = _slot("futbak")
	_write_text(S._path(future_backup_slot) + ".bak", JSON.stringify(future))
	_write_text(S._legacy_path(future_backup_slot), JSON.stringify(_as_v1(D.new().snapshot())))
	var future_backup: Dictionary = S.load_slot(future_backup_slot)
	check(not future_backup.get("ok", false) and future_backup.get("error", "") == "unsupported_version", "future authoritative backup blocks stale v1 migration")

	var future_texts: Array[String] = ["{\"version\":4}", "{\"version\":99.0}"]
	for future_text in future_texts:
		var minimal_future_bytes: PackedByteArray = future_text.to_utf8_buffer()
		var backup_text: String = JSON.stringify(valid_backup)
		var backup_bytes: PackedByteArray = backup_text.to_utf8_buffer()

		var minimal_primary_slot: String = _slot("minpri")
		_write_text(S._path(minimal_primary_slot) + ".bak", backup_text)
		_write_bytes(S._path(minimal_primary_slot), minimal_future_bytes)
		var minimal_primary: Dictionary = S.load_slot(minimal_primary_slot)
		check(not minimal_primary.get("ok", false) and minimal_primary.get("error", "") == "unsupported_version", "minimal future v3 primary blocks older backup: " + future_text)
		var primary_write: Dictionary = S.save_slot(minimal_primary_slot, D.new().snapshot())
		check(not primary_write.get("ok", false) and primary_write.get("error", "") == "unsupported_version", "minimal future v3 primary blocks normal writes: " + future_text)
		check(FileAccess.get_file_as_bytes(S._path(minimal_primary_slot)) == minimal_future_bytes and FileAccess.get_file_as_bytes(S._path(minimal_primary_slot) + ".bak") == backup_bytes, "minimal future v2 primary and backup stay byte-identical: " + future_text)

		var minimal_rollback_slot: String = _slot("minroll")
		var bad_primary_text: String = "bad primary"
		_write_text(S._path(minimal_rollback_slot), bad_primary_text)
		_write_bytes(S._path(minimal_rollback_slot) + ".rollback", minimal_future_bytes)
		_write_text(S._path(minimal_rollback_slot) + ".bak", backup_text)
		var minimal_rollback: Dictionary = S.load_slot(minimal_rollback_slot)
		check(not minimal_rollback.get("ok", false) and minimal_rollback.get("error", "") == "unsupported_version", "minimal future v3 rollback blocks older backup: " + future_text)
		var rollback_write: Dictionary = S.save_slot(minimal_rollback_slot, D.new().snapshot())
		check(not rollback_write.get("ok", false) and rollback_write.get("error", "") == "unsupported_version", "minimal future v3 rollback blocks normal writes: " + future_text)
		check(FileAccess.get_file_as_bytes(S._path(minimal_rollback_slot)) == bad_primary_text.to_utf8_buffer() and FileAccess.get_file_as_bytes(S._path(minimal_rollback_slot) + ".rollback") == minimal_future_bytes and FileAccess.get_file_as_bytes(S._path(minimal_rollback_slot) + ".bak") == backup_bytes, "future rollback and compatible backup stay byte-identical: " + future_text)

		var minimal_legacy_slot: String = _slot("minv1")
		var older_v1_text: String = JSON.stringify(_as_v1(valid_backup))
		var older_v1_bytes: PackedByteArray = older_v1_text.to_utf8_buffer()
		_write_bytes(S._legacy_path(minimal_legacy_slot), minimal_future_bytes)
		_write_text(S._legacy_path(minimal_legacy_slot) + ".rollback", older_v1_text)
		_write_text(S._legacy_path(minimal_legacy_slot) + ".bak", older_v1_text)
		var minimal_legacy: Dictionary = S.load_slot(minimal_legacy_slot)
		check(not minimal_legacy.get("ok", false) and minimal_legacy.get("error", "") == "unsupported_version", "minimal future v1 primary blocks older recovery: " + future_text)
		var legacy_write: Dictionary = S.save_slot(minimal_legacy_slot, D.new().snapshot())
		check(not legacy_write.get("ok", false) and legacy_write.get("error", "") == "unsupported_version", "minimal future v1 primary blocks normal writes: " + future_text)
		check(FileAccess.get_file_as_bytes(S._legacy_path(minimal_legacy_slot)) == minimal_future_bytes and FileAccess.get_file_as_bytes(S._legacy_path(minimal_legacy_slot) + ".rollback") == older_v1_bytes and FileAccess.get_file_as_bytes(S._legacy_path(minimal_legacy_slot) + ".bak") == older_v1_bytes and not FileAccess.file_exists(S._path(minimal_legacy_slot)), "future v1 primary and backups stay byte-identical without migration: " + future_text)

	var future_legacy_rollback_slot: String = _slot("v1roll")
	var bad_legacy_primary: String = "bad legacy primary"
	_write_text(S._legacy_path(future_legacy_rollback_slot), bad_legacy_primary)
	_write_text(S._legacy_path(future_legacy_rollback_slot) + ".rollback", "{\"version\":3}")
	_write_text(S._legacy_path(future_legacy_rollback_slot) + ".bak", JSON.stringify(_as_v1(valid_backup)))
	var future_legacy_rollback: Dictionary = S.load_slot(future_legacy_rollback_slot)
	check(not future_legacy_rollback.get("ok", false) and future_legacy_rollback.get("error", "") == "unsupported_version", "minimal future v1 rollback blocks older backup")
	check(FileAccess.get_file_as_bytes(S._legacy_path(future_legacy_rollback_slot)) == bad_legacy_primary.to_utf8_buffer() and FileAccess.get_file_as_bytes(S._legacy_path(future_legacy_rollback_slot) + ".rollback") == "{\"version\":3}".to_utf8_buffer(), "future v1 rollback and corrupt primary remain intact")

func _check_manual_missing_load() -> void:
	var slot: String = _slot("manual")
	var controller: RepairController = C.new()
	controller.start(slot)
	var initial: Dictionary = controller.domain.snapshot()
	check(not controller.load_manual(), "manual load of a missing profile returns false")
	check(controller.domain.snapshot() == initial and not controller.write_blocked, "missing manual load preserves current domain without blocking writes")
	check(controller.create_offer("New profile") and controller.accept_offer(), "new offer and acceptance autosave after missing manual load")
	check(controller.save_manual(), "manual save succeeds after missing-profile recovery")
	var saved: Dictionary = S._read_snapshot(S._path(slot))
	check(saved.get("ok", false) and saved["data"]["order"].get("phase", "") == "diagnose", "post-load autosave contains the accepted profile")
	controller.queue_free()
	_cleanup_slot(S.SAVE_DIR, slot)
	_cleanup_slot(S.LEGACY_SAVE_DIR, slot)

	var invariant_slot: String = _slot("loadinv")
	var invariant_controller: RepairController = C.new()
	invariant_controller.start(invariant_slot)
	invariant_controller.create_offer("Pending profile")
	invariant_controller.accept_offer()
	check(invariant_controller.prepare_action("diagnose", {"tool":"meter", "target":"phone"}), "pending action fixture is prepared")
	var before_domain: Dictionary = invariant_controller.domain.snapshot()
	var before_pending: Dictionary = invariant_controller.pending_action.duplicate(true)
	_cleanup_slot(S.SAVE_DIR, invariant_slot)
	_cleanup_slot(S.LEGACY_SAVE_DIR, invariant_slot)
	check(not invariant_controller.load_manual(), "missing load with a pending action fails")
	check(invariant_controller.domain.snapshot() == before_domain and invariant_controller.pending_action == before_pending and not invariant_controller.write_blocked, "failed load preserves domain and pending action")
	check(invariant_controller.commit_pending() and invariant_controller.last_save_ok, "pending action can autosave after failed missing load")
	_cleanup_slot(S.SAVE_DIR, invariant_slot)
	_cleanup_slot(S.LEGACY_SAVE_DIR, invariant_slot)
	invariant_controller.write_blocked = true
	var blocked_domain: Dictionary = invariant_controller.domain.snapshot()
	check(not invariant_controller.load_manual() and invariant_controller.write_blocked, "not-found load preserves a preexisting write block")
	check(invariant_controller.domain.snapshot() == blocked_domain, "not-found load preserves the current domain when already blocked")
	invariant_controller.queue_free()
	_cleanup_slot(S.SAVE_DIR, invariant_slot)
	_cleanup_slot(S.LEGACY_SAVE_DIR, invariant_slot)

func _check_reservation_lifecycle() -> void:
	var d: RepairDomain = D.new()
	d.make_offer("Reserved job")
	d.accept_offer()
	check(d.reservation.is_empty() and d.available_stock() == 0, "accepted job has no reservation without stock")
	check(d.buy_battery().is_empty(), "local purchase succeeds for active job")
	check(d.reserved_for("battery-1") and d.available_stock() == 0, "purchase reserves stock for current job")
	var before_cancel: int = d.inventory[D.BATTERY_ID]
	check(d.cancel_order(), "cancel before install succeeds")
	check(d.reservation.is_empty() and d.inventory[D.BATTERY_ID] == before_cancel and d.available_stock() == 1, "cancel releases reservation without consuming stock")
	d.make_offer("Next job")
	d.accept_offer()
	check(d.reserved_for("battery-2") and d.available_stock() == 0, "next accepted job reserves released stock")
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	check(d.can_apply("install_battery", _battery()).is_empty(), "install accepts the reservation owned by this order")
	var install_snapshot: Dictionary = d.snapshot()
	var restored: RepairDomain = D.new()
	check(restored.restore(JSON.parse_string(JSON.stringify(install_snapshot))) and restored.reserved_for("battery-2"), "install-phase reservation survives v3 roundtrip")
	check(d.apply_action("install_battery", _battery()), "reserved installation commits")
	check(d.inventory[D.BATTERY_ID] == 0 and d.reservation.is_empty() and _count_kind(d.ledger, "consume") == 1, "install consumes stock and clears reservation exactly once")
	check(not d.apply_action("install_battery", _battery()) and _count_kind(d.ledger, "consume") == 1, "duplicate install cannot consume twice")
	check(d.cancel_order() and d.inventory[D.BATTERY_ID] == 0 and d.reservation.is_empty() and _count_kind(d.ledger, "consume") == 1, "cancel after install never refunds or reconsumes")
	check(D.validate_snapshot(d.snapshot()).is_empty(), "reservation lifecycle remains valid in v3 accounting")

func _check_legacy_ledger_metadata() -> void:
	var d: RepairDomain = D.new()
	_complete_order(d, "Legacy metadata")
	var v1: Dictionary = _as_v1(d.snapshot())
	for index in range(v1["ledger"].size()):
		v1["ledger"][index]["legacy_metadata"] = {"ordinal": index}
	v1["ledger"][0]["quantity"] = 1.5
	check(D.validate_v1_snapshot(v1).is_empty(), "Frozen v1 validator accepts unrelated legacy ledger metadata")
	var v2: Dictionary = D.migrate_v1_to_v2(v1)
	check(not v2.is_empty() and D.validate_v2_snapshot(v2).is_empty(), "Frozen v2 validator accepts old ledger metadata")
	var v3: Dictionary = D.migrate_v2_to_v3(v2)
	check(not v3.is_empty() and D.validate_snapshot(v3).is_empty(), "v3 migration preserves valid legacy ledger entries")
	check(v3["ledger"] == v1["ledger"], "Migration preserves legacy metadata and does not normalize unrelated numeric extras")

func _check_frozen_v2_reader() -> void:
	var slot: String = _slot("oldv2")
	var path: String = S._path(slot)
	var v2: Dictionary = _as_v2(D.new().snapshot())
	_write_text(path, JSON.stringify(v2))
	var old_read: Dictionary = S._read_v2_snapshot(path)
	check(old_read.get("ok", false) and old_read["data"]["version"] == 2, "Frozen v2 reader still reads a supported v2 file")
	var v3: Dictionary = D.new().snapshot()
	var bytes: PackedByteArray = JSON.stringify(v3).to_utf8_buffer()
	_write_bytes(path, bytes)
	var rejected: Dictionary = S._read_v2_snapshot(path)
	check(not rejected.get("ok", false) and rejected.get("error", "") == "unsupported_version", "Frozen v2 reader refuses the full supplier schema")
	check(FileAccess.get_file_as_bytes(path) == bytes, "Old v2 reader does not rewrite a v3 profile")

func _check_start_migration_write_failure() -> void:
	var slot: String = _slot("migrateio")
	var profile: RepairDomain = D.new()
	profile.make_offer("Existing v2 progress")
	profile.accept_offer()
	profile.buy_battery()
	profile.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	var legacy_v2: Dictionary = _as_v2(profile.snapshot())
	var expected: Dictionary = D.migrate_v2_to_v3(legacy_v2)
	var primary: String = S._path(slot)
	var original_bytes: PackedByteArray = JSON.stringify(legacy_v2).to_utf8_buffer()
	_write_bytes(primary, original_bytes)
	var obstruction: String = primary + ".tmp"
	var obstruction_error: int = DirAccess.make_dir_recursive_absolute(obstruction)
	check(obstruction_error == OK and DirAccess.dir_exists_absolute(obstruction), "Migration write obstruction is installed")
	var controller: RepairController = C.new()
	root.add_child(controller)
	controller.start(slot)
	check(not controller.last_save_ok and controller.write_blocked, "Any failed existing-profile load blocks startup autosaves")
	controller.create_offer("Must not replace legacy data")
	check(not controller.save_manual() and controller.write_blocked, "Failed migration remains protected from manual overwrite")
	check(FileAccess.get_file_as_bytes(primary) == original_bytes, "Blocked autosaves preserve the original v2 bytes")
	var removed: int = DirAccess.remove_absolute(obstruction)
	check(removed == OK, "Migration obstruction can be removed for explicit retry")
	check(controller.load_manual() and not controller.write_blocked and controller.last_save_ok, "Successful explicit retry load clears startup write block")
	check(controller.domain.snapshot() == expected, "Retry restores the original v2 progress instead of defaults")
	controller.free()
	_cleanup_slot(S.SAVE_DIR, slot)
	_cleanup_slot(S.LEGACY_SAVE_DIR, slot)

func _open_until_install(d: RepairDomain) -> void:
	d.make_offer("Work")
	d.accept_offer()
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	d.buy_battery()

func _complete_order(d: RepairDomain, customer: String) -> void:
	d.make_offer(customer)
	d.accept_offer()
	d.apply_action("diagnose", {"tool":"meter", "target":"phone"})
	d.apply_action("remove_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"tray"})
	for index in range(8): d.apply_action("remove_screw", _screw(index, "tray"))
	d.apply_action("disconnect_flex", _flex("tray"))
	d.apply_action("remove_battery", {"tool":"spudger", "part":"battery", "target":"tray"})
	d.buy_battery()
	d.apply_action("install_battery", _battery())
	d.apply_action("connect_flex", _flex("connector"))
	for index in range(8): d.apply_action("tighten_screw", _screw(index, "phone"))
	d.apply_action("replace_cover", {"tool":"plastic_pick", "part":"back_cover", "target":"phone"})
	d.apply_action("quality_test", {"tool":"meter", "target":"phone"})
	d.apply_action("issue")

func _open_until_tighten(d: RepairDomain) -> void:
	_open_until_install(d)
	d.apply_action("install_battery", _battery())
	d.apply_action("connect_flex", _flex("connector"))

func _screw(index: int, target: String) -> Dictionary:
	return {"tool":"ph000", "index":index, "rotation":TAU, "target":target}

func _flex(target: String) -> Dictionary:
	return {"tool":"spudger", "part":"flex_cable", "target":target}

func _battery() -> Dictionary:
	return {"tool":"tweezers", "part":"replacement_battery", "family":D.FAMILY_ID, "target":"phone"}

func _count_kind(ledger: Array[Dictionary], kind: String) -> int:
	var count: int = 0
	for entry in ledger:
		if str(entry.get("kind", "")) == kind: count += 1
	return count

func _slot(label: String) -> String:
	var slot: String = "m_%s_%d" % [label.left(8), int(Time.get_ticks_usec() % 10000000)]
	while slots.has(slot): slot = "m_%s_%d" % [label.left(8), int(Time.get_ticks_usec() % 10000000)]
	slots.append(slot)
	return slot

func _write_text(path: String, text: String) -> void:
	_write_bytes(path, text.to_utf8_buffer())

func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		check(false, "fixture file opens: " + path)
		return
	file.store_buffer(bytes)
	file.flush()
	file.close()

func _evidence_has_bytes(path: String, bytes: PackedByteArray) -> bool:
	var directory: String = path.get_base_dir()
	var prefix: String = path.get_file() + ".corrupt."
	if not DirAccess.dir_exists_absolute(directory): return false
	for name in DirAccess.get_files_at(directory):
		if str(name).begins_with(prefix) and FileAccess.get_file_as_bytes(directory.path_join(str(name))) == bytes: return true
	return false

func _cleanup_all() -> void:
	for slot in slots:
		_cleanup_slot(S.SAVE_DIR, slot)
		_cleanup_slot(S.LEGACY_SAVE_DIR, slot)

func _cleanup_slot(directory: String, slot: String) -> void:
	var absolute: String = ProjectSettings.globalize_path(directory)
	if not DirAccess.dir_exists_absolute(absolute): return
	for name in DirAccess.get_files_at(absolute):
		if str(name).begins_with(slot + ".json"):
			DirAccess.remove_absolute(absolute.path_join(str(name)))
