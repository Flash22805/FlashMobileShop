class_name RepairSave
extends RefCounted

const SAVE_DIR: String = "user://saves_v2"
const LEGACY_SAVE_DIR: String = "user://saves"

static func save_slot(slot: String, snapshot: Dictionary, explicit_reset: bool = false) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 var canonical: Dictionary = _canonical_snapshot(snapshot)
 if canonical.is_empty():
  var validation: String = RepairDomain.validate_snapshot(snapshot)
  return {"ok": false, "error": validation if not validation.is_empty() else "invalid_snapshot"}
 if not explicit_reset and (_has_any_v2_artifact(slot) or _has_any_legacy_artifact(slot)):
  var existing: Dictionary = load_slot(slot)
  if not bool(existing.get("ok", false)) and not bool(existing.get("not_found", false)):
   return existing
 return _write_current(slot, canonical, explicit_reset)

static func save_queue_slot(slot: String, snapshot: Dictionary, explicit_reset: bool = false) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 var canonical: Dictionary = QueueSnapshot.normalize_snapshot(snapshot)
 var validation: String = QueueSnapshot.validate_snapshot(canonical)
 if not validation.is_empty() or int(canonical.get("version", 0)) != QueueSnapshot.VERSION:
  return {"ok": false, "error": validation if not validation.is_empty() else "unsupported_version"}
 if not explicit_reset and (_has_any_v2_artifact(slot) or _has_any_legacy_artifact(slot)):
  var existing: Dictionary = load_queue_slot(slot)
  if not bool(existing.get("ok", false)) and not bool(existing.get("not_found", false)):
   return existing
 return _write_current(slot, canonical, explicit_reset, true)

static func load_slot(slot: String) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 if _has_any_v2_artifact(slot):
  return _load_active_slot(slot)
 return _load_legacy_slot(slot)

static func load_queue_slot(slot: String) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 if _has_any_v2_artifact(slot):
  return _load_active_slot(slot, true)
 return _load_legacy_slot(slot, true)

static func _load_active_slot(slot: String, queue_mode: bool = false) -> Dictionary:
 var path: String = _path(slot)
 var primary: Dictionary = _read_supported_snapshot(path, queue_mode)
 if bool(primary.get("ok", false)):
  return _complete_supported_load(slot, primary, false, "primary", queue_mode)
 if str(primary.get("error", "")) == "unsupported_version":
  return {"ok": false, "error": "unsupported_version", "source": "primary"}
 var had_primary: bool = FileAccess.file_exists(path)
 if had_primary:
  var preserved: Dictionary = _preserve_corrupt(path)
  if not bool(preserved.get("ok", false)):
   return {"ok": false, "error": "corrupt_evidence_failed", "detail": preserved.get("error", "")}
 var corrupt_exists: bool = _has_corrupt_artifact(SAVE_DIR, slot)
 var stable_exists: bool = had_primary or FileAccess.file_exists(path + ".rollback") or FileAccess.file_exists(path + ".bak")
 var candidates: Array[String] = [".rollback", ".bak"]
 if not stable_exists and not corrupt_exists: candidates.append_array([".tmp", ".restore.tmp"])
 var any_exists: bool = _has_any_v2_artifact(slot)
 for suffix in candidates:
  var candidate: String = path + suffix
  if not FileAccess.file_exists(candidate): continue
  any_exists = true
  var recovered: Dictionary = _read_supported_snapshot(candidate, queue_mode)
  if bool(recovered.get("ok", false)):
   var installed: Dictionary = _install_primary(path, str(recovered["text"]), queue_mode)
   if not bool(installed.get("ok", false)): return installed
   var source: String = "rollback" if suffix == ".rollback" else ("backup" if suffix == ".bak" else "temporary")
   return _complete_supported_load(slot, recovered, true, source, queue_mode)
  if str(recovered.get("error", "")) == "unsupported_version":
   return {"ok": false, "error": "unsupported_version", "source": "rollback" if suffix == ".rollback" else "backup"}
  var evidence: Dictionary = _preserve_corrupt(candidate)
  if not bool(evidence.get("ok", false)): return evidence
 if not any_exists: return {"ok": false, "not_found": true, "error": "save_not_found"}
 return {"ok": false, "error": "no_valid_save", "detail": primary.get("error", "")}

static func _complete_supported_load(slot: String, loaded: Dictionary, recovered: bool, source: String, queue_mode: bool = false) -> Dictionary:
 var data: Dictionary = loaded["data"]
 if queue_mode:
  var v3_data: Dictionary = data
  if int(data.get("version", 0)) == RepairDomain.V2_SAVE_VERSION:
   v3_data = RepairDomain.migrate_v2_to_v3(data)
  elif int(data.get("version", 0)) == QueueSnapshot.VERSION:
   return {"ok": true, "data": data, "recovered": recovered, "source": source}
  if v3_data.is_empty(): return {"ok": false, "error": "invalid_legacy_save", "source": source}
  var migrated_queue: Dictionary = QueueSnapshot.migrate_v3_to_v4(v3_data)
  if migrated_queue.is_empty(): return {"ok": false, "error": "invalid_legacy_save", "source": source}
  var queue_commit: Dictionary = _write_current(slot, migrated_queue, false, true)
  if not bool(queue_commit.get("ok", false)): return queue_commit
  return {"ok": true, "data": migrated_queue, "recovered": recovered, "source": source, "migrated": true}
 if int(data.get("version", 0)) == RepairDomain.V2_SAVE_VERSION:
  var migrated: Dictionary = RepairDomain.migrate_v2_to_v3(data)
  if migrated.is_empty(): return {"ok": false, "error": "invalid_legacy_save", "source": source}
  var committed: Dictionary = _write_current(slot, migrated)
  if not bool(committed.get("ok", false)): return committed
  return {"ok": true, "data": migrated, "recovered": recovered, "source": source, "migrated": true}
 return {"ok": true, "data": data, "recovered": recovered, "source": source}

static func _load_legacy_slot(slot: String, queue_mode: bool = false) -> Dictionary:
 var primary_path: String = _legacy_path(slot)
 var stable_exists: bool = FileAccess.file_exists(primary_path) or FileAccess.file_exists(primary_path + ".rollback") or FileAccess.file_exists(primary_path + ".bak")
 var corrupt_exists: bool = _has_corrupt_artifact(LEGACY_SAVE_DIR, slot)
 var candidates: Array[String] = ["", ".rollback", ".bak"]
 if not stable_exists and not corrupt_exists: candidates.append_array([".tmp", ".restore.tmp"])
 var any_exists: bool = _has_any_legacy_artifact(slot)
 for suffix in candidates:
  var candidate: String = primary_path + suffix
  if not FileAccess.file_exists(candidate): continue
  any_exists = true
  var legacy: Dictionary = _read_v1_snapshot(candidate)
  if bool(legacy.get("ok", false)):
   var migrated_v2: Dictionary = RepairDomain.migrate_v1_to_v2(legacy["data"])
   if migrated_v2.is_empty(): return {"ok": false, "error": "invalid_legacy_save"}
   var migrated: Dictionary = RepairDomain.migrate_v2_to_v3(migrated_v2)
   if migrated.is_empty(): return {"ok": false, "error": "invalid_legacy_save"}
   if queue_mode:
    migrated = QueueSnapshot.migrate_v3_to_v4(migrated)
    if migrated.is_empty(): return {"ok": false, "error": "invalid_legacy_save"}
   var committed: Dictionary = _write_current(slot, migrated, false, queue_mode)
   if not bool(committed.get("ok", false)): return committed
   var source: String = "legacy_primary" if suffix.is_empty() else ("legacy_rollback" if suffix == ".rollback" else ("legacy_backup" if suffix == ".bak" else "legacy_temporary"))
   return {"ok": true, "data": migrated, "recovered": not suffix.is_empty(), "source": source, "migrated": true}
  if str(legacy.get("error", "")) == "unsupported_version":
   return {"ok": false, "error": "unsupported_version", "source": "legacy_primary" if suffix.is_empty() else "legacy_recovery"}
 if not any_exists: return {"ok": false, "not_found": true, "error": "save_not_found"}
 return {"ok": false, "error": "no_valid_save"}

static func _canonical_snapshot(snapshot: Dictionary) -> Dictionary:
 var validation: String = RepairDomain.validate_snapshot(snapshot)
 if not validation.is_empty(): return {}
 var normalized: Dictionary = RepairDomain.normalize_snapshot(snapshot)
 if int(normalized["version"]) == RepairDomain.V1_SAVE_VERSION:
  normalized = RepairDomain.migrate_v1_to_v2(normalized)
  if normalized.is_empty(): return {}
 if int(normalized["version"]) == RepairDomain.V2_SAVE_VERSION:
  normalized = RepairDomain.migrate_v2_to_v3(normalized)
 return normalized if not normalized.is_empty() and RepairDomain.validate_snapshot(normalized).is_empty() else {}

static func _write_current(slot: String, snapshot: Dictionary, explicit_reset: bool = false, queue_mode: bool = false) -> Dictionary:
 var validation: String = QueueSnapshot.validate_snapshot(snapshot) if queue_mode else RepairDomain.validate_snapshot(snapshot)
 if not validation.is_empty(): return {"ok": false, "error": validation}
 var directory: String = ProjectSettings.globalize_path(SAVE_DIR)
 var make_error: int = DirAccess.make_dir_recursive_absolute(directory)
 if make_error != OK: return {"ok": false, "error": "directory_write_failed"}
 var path: String = _path(slot)
 var temp: String = path + ".tmp"
 var backup: String = path + ".bak"
 var backup_temp: String = backup + ".tmp"
 var contents: String = JSON.stringify(snapshot, "\t", false)
 var write_result: Dictionary = _write_file(temp, contents)
 if not bool(write_result.get("ok", false)): return write_result
 var verify: Dictionary = _read_snapshot(temp, queue_mode)
 if not bool(verify.get("ok", false)):
  DirAccess.remove_absolute(temp)
  return {"ok": false, "error": "temporary_verify_failed"}
 if FileAccess.file_exists(path):
  var current: Dictionary = _read_supported_snapshot(path, queue_mode)
  if bool(current.get("ok", false)):
   var backup_write: Dictionary = _write_file(backup_temp, str(current["text"]))
   if not bool(backup_write.get("ok", false)):
    DirAccess.remove_absolute(temp)
    return {"ok": false, "error": "backup_write_failed"}
   var backup_check: Dictionary = _read_supported_snapshot(backup_temp, queue_mode)
   if not bool(backup_check.get("ok", false)):
    DirAccess.remove_absolute(temp)
    DirAccess.remove_absolute(backup_temp)
    return {"ok": false, "error": "backup_verify_failed"}
   if FileAccess.file_exists(backup):
    var prior_backup: Dictionary = _read_supported_snapshot(backup, queue_mode)
    if str(prior_backup.get("error", "")) == "unsupported_version" and not explicit_reset:
     DirAccess.remove_absolute(temp)
     DirAccess.remove_absolute(backup_temp)
     return {"ok": false, "error": "unsupported_version"}
    if not prior_backup.get("ok", false):
     var evidence: Dictionary = _preserve_corrupt(backup)
     if not evidence.get("ok", false): return evidence
    if DirAccess.remove_absolute(backup) != OK: return {"ok": false, "error": "backup_remove_failed"}
   if DirAccess.rename_absolute(backup_temp, backup) != OK:
    DirAccess.remove_absolute(temp)
    return {"ok": false, "error": "backup_rename_failed"}
  else:
   if str(current.get("error", "")) == "unsupported_version" and not explicit_reset:
    DirAccess.remove_absolute(temp)
    return {"ok": false, "error": "unsupported_version"}
   var preserved: Dictionary = _preserve_corrupt(path)
   if not bool(preserved.get("ok", false)):
    DirAccess.remove_absolute(temp)
    return preserved
 var rollback: String = path + ".rollback"
 if FileAccess.file_exists(rollback):
  var prior_rollback: Dictionary = _read_supported_snapshot(rollback, queue_mode)
  if str(prior_rollback.get("error", "")) == "unsupported_version" and not explicit_reset:
   DirAccess.remove_absolute(temp)
   return {"ok": false, "error": "unsupported_version"}
  if not prior_rollback.get("ok", false):
   var evidence: Dictionary = _preserve_corrupt(rollback)
   if not evidence.get("ok", false): return evidence
  if DirAccess.remove_absolute(rollback) != OK: return {"ok": false, "error": "rollback_remove_failed"}
 if FileAccess.file_exists(path):
  if DirAccess.rename_absolute(path, rollback) != OK:
   DirAccess.remove_absolute(temp)
   return {"ok": false, "error": "prepare_replace_failed"}
 if DirAccess.rename_absolute(temp, path) != OK:
  if FileAccess.file_exists(rollback): DirAccess.rename_absolute(rollback, path)
  return {"ok": false, "error": "final_rename_failed"}
 if FileAccess.file_exists(rollback): DirAccess.remove_absolute(rollback)
 return {"ok": true, "error": ""}

static func _install_primary(path: String, contents: String, queue_mode: bool = false) -> Dictionary:
 var temp: String = path + ".restore.tmp"
 var existing: Dictionary = _read_supported_snapshot(temp, queue_mode)
 if not existing.get("ok", false) or existing.get("text", "") != contents:
  if FileAccess.file_exists(temp) and not existing.get("ok", false):
   var evidence: Dictionary = _preserve_corrupt(temp)
   if not evidence.get("ok", false): return evidence
  var written: Dictionary = _write_file(temp, contents)
  if not bool(written.get("ok", false)): return written
 var check: Dictionary = _read_supported_snapshot(temp, queue_mode)
 if not bool(check.get("ok", false)):
  DirAccess.remove_absolute(temp)
  return {"ok": false, "error": "restore_verify_failed"}
 if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
 if DirAccess.rename_absolute(temp, path) != OK:
  return {"ok": false, "error": "restore_rename_failed"}
 return {"ok": true}

static func _write_file(path: String, contents: String) -> Dictionary:
 var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
 if file == null: return {"ok": false, "error": "write_open_failed"}
 file.store_string(contents)
 file.flush()
 var error: int = file.get_error()
 file.close()
 if error != OK:
  return {"ok": false, "error": "write_flush_failed"}
 return {"ok": true}

static func _read_snapshot(path: String, queue_mode: bool = false) -> Dictionary:
 var raw: Dictionary = _read_raw(path)
 if not bool(raw.get("ok", false)): return raw
 var data: Dictionary = raw["data"]
 if queue_mode:
  var queue_validation: String = QueueSnapshot.validate_snapshot(data)
  if not queue_validation.is_empty(): return {"ok": false, "error": queue_validation, "text": raw["text"]}
  return {"ok": true, "data": QueueSnapshot.normalize_snapshot(data), "text": raw["text"]}
 if RepairDomain.is_future_version(data):
  return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var raw_version: Variant = data.get("version")
 if typeof(raw_version) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_version)) or floor(float(raw_version)) != float(RepairDomain.SAVE_VERSION):
  return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var validation: String = RepairDomain.validate_snapshot(data)
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": raw["text"]}
 return {"ok": true, "data": RepairDomain.normalize_snapshot(data), "text": raw["text"]}

static func _read_v1_snapshot(path: String) -> Dictionary:
 var raw: Dictionary = _read_raw(path)
 if not bool(raw.get("ok", false)): return raw
 if RepairDomain._is_future_version_for(raw["data"], RepairDomain.V1_SAVE_VERSION): return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var validation: String = RepairDomain.validate_v1_snapshot(raw["data"])
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": raw["text"]}
 return {"ok": true, "data": RepairDomain.normalize_v1_snapshot(raw["data"]), "text": raw["text"]}

static func _read_v2_snapshot(path: String) -> Dictionary:
 var raw: Dictionary = _read_raw(path)
 if not bool(raw.get("ok", false)): return raw
 if RepairDomain._is_future_version_for(raw["data"], RepairDomain.V2_SAVE_VERSION): return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var validation: String = RepairDomain.validate_v2_snapshot(raw["data"])
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": raw["text"]}
 return {"ok": true, "data": RepairDomain.normalize_v2_snapshot(raw["data"]), "text": raw["text"]}

static func _read_supported_snapshot(path: String, queue_mode: bool = false) -> Dictionary:
 if queue_mode: return _read_queue_supported_snapshot(path)
 var raw: Dictionary = _read_raw(path)
 if not bool(raw.get("ok", false)): return raw
 var source: Dictionary = raw["data"]
 if RepairDomain.is_future_version(source): return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var normalized: Dictionary = RepairDomain.normalize_snapshot(source)
 if typeof(normalized.get("version")) != TYPE_INT:
  return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var version: int = int(normalized["version"])
 var validation: String = ""
 if version == RepairDomain.V2_SAVE_VERSION:
  validation = RepairDomain.validate_v2_snapshot(source)
 elif version == RepairDomain.SAVE_VERSION:
  validation = RepairDomain.validate_snapshot(source)
 elif version == RepairDomain.V1_SAVE_VERSION:
  validation = RepairDomain.validate_snapshot(source)
  if validation.is_empty(): validation = "unsupported_version"
 else:
  validation = "unsupported_version"
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": raw["text"]}
 return {"ok": true, "data": normalized, "text": raw["text"], "version": version}

static func _read_queue_supported_snapshot(path: String) -> Dictionary:
 var raw: Dictionary = _read_raw(path)
 if not bool(raw.get("ok", false)): return raw
 var source: Dictionary = raw["data"]
 if RepairDomain._is_future_version_for(source, QueueSnapshot.VERSION):
  return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var raw_version: Variant = source.get("version")
 if typeof(raw_version) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(raw_version)) or floor(float(raw_version)) != float(raw_version):
  return {"ok": false, "error": "unsupported_version", "text": raw["text"]}
 var version: int = int(raw_version)
 var validation: String = ""
 var normalized: Dictionary = {}
 match version:
  RepairDomain.V1_SAVE_VERSION:
   validation = RepairDomain.validate_snapshot(source)
   if validation.is_empty(): validation = "unsupported_version"
  RepairDomain.V2_SAVE_VERSION:
   validation = RepairDomain.validate_v2_snapshot(source)
   if validation.is_empty(): normalized = RepairDomain.normalize_v2_snapshot(source)
  RepairDomain.SAVE_VERSION:
   validation = RepairDomain.validate_snapshot(source)
   if validation.is_empty(): normalized = RepairDomain.normalize_snapshot(source)
  QueueSnapshot.VERSION:
   validation = QueueSnapshot.validate_snapshot(source)
   if validation.is_empty(): normalized = QueueSnapshot.normalize_snapshot(source)
  _:
   validation = "unsupported_version"
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": raw["text"]}
 return {"ok": true, "data": normalized, "text": raw["text"], "version": version}

static func _read_raw(path: String) -> Dictionary:
 if not FileAccess.file_exists(path): return {"ok": false, "error": "missing"}
 var file: FileAccess = FileAccess.open(path, FileAccess.READ)
 if file == null: return {"ok": false, "error": "read_open_failed"}
 var bytes: PackedByteArray = file.get_buffer(file.get_length())
 file.close()
 if not _valid_utf8(bytes): return {"ok": false, "error": "invalid_utf8"}
 var contents: String = bytes.get_string_from_utf8()
 var parser: JSON = JSON.new()
 if parser.parse(contents) != OK: return {"ok": false, "error": "invalid_json"}
 if typeof(parser.data) != TYPE_DICTIONARY: return {"ok": false, "error": "invalid_json", "text": contents}
 return {"ok": true, "data": parser.data, "text": contents}

static func _preserve_corrupt(path: String) -> Dictionary:
 var file: FileAccess = FileAccess.open(path, FileAccess.READ)
 if file == null: return {"ok": false, "error": "corrupt_read_failed"}
 var contents: PackedByteArray = file.get_buffer(file.get_length())
 file.close()
 var evidence: String = path + ".corrupt.%d.%d" % [Time.get_unix_time_from_system(), Time.get_ticks_usec()]
 var output: FileAccess = FileAccess.open(evidence, FileAccess.WRITE)
 if output == null: return {"ok": false, "error": "corrupt_copy_failed"}
 output.store_buffer(contents)
 output.flush()
 var error: int = output.get_error()
 output.close()
 if error != OK: return {"ok": false, "error": "corrupt_copy_failed"}
 return {"ok": true, "evidence": evidence}

static func _has_any_v2_artifact(slot: String) -> bool:
 return _has_prefixed_file(SAVE_DIR, slot + ".json")

static func _has_any_legacy_artifact(slot: String) -> bool:
 return _has_prefixed_file(LEGACY_SAVE_DIR, slot + ".json")

static func _has_corrupt_artifact(directory: String, slot: String) -> bool:
 var absolute_directory: String = directory
 if directory.begins_with("user://"): absolute_directory = ProjectSettings.globalize_path(directory)
 if not DirAccess.dir_exists_absolute(absolute_directory): return false
 var prefix: String = slot + ".json."
 for file_name in DirAccess.get_files_at(absolute_directory):
  var name: String = str(file_name)
  if name.begins_with(prefix) and name.contains(".corrupt."): return true
 return false

static func _has_prefixed_file(directory: String, prefix: String) -> bool:
 var absolute_directory: String = directory
 if directory.begins_with("user://"): absolute_directory = ProjectSettings.globalize_path(directory)
 if not DirAccess.dir_exists_absolute(absolute_directory): return false
 for file_name in DirAccess.get_files_at(absolute_directory):
  if str(file_name).begins_with(prefix): return true
 return false

static func _slot_error(slot: String) -> String:
 if slot.is_empty() or slot.length() > 32: return "invalid_slot"
 for i in range(slot.length()):
  var c: String = slot.substr(i, 1).to_lower()
  if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c in ["_", "-"]): return "invalid_slot"
 return ""

static func _path(slot: String) -> String:
 return ProjectSettings.globalize_path(SAVE_DIR.path_join(slot + ".json"))

static func _legacy_path(slot: String) -> String:
 return ProjectSettings.globalize_path(LEGACY_SAVE_DIR.path_join(slot + ".json"))

# Reject malformed UTF-8 without lossy decoding or noisy engine errors.
static func _valid_utf8(bytes: PackedByteArray) -> bool:
 var i: int = 0
 while i < bytes.size():
  var first: int = bytes[i]
  if first < 128:
   i += 1
   continue
  var count: int = 0
  var code: int = 0
  var minimum: int = 0
  if first >= 194 and first <= 223:
   count = 1
   code = first & 31
   minimum = 128
  elif first >= 224 and first <= 239:
   count = 2
   code = first & 15
   minimum = 2048
  elif first >= 240 and first <= 244:
   count = 3
   code = first & 7
   minimum = 65536
  else: return false
  if i + count >= bytes.size(): return false
  for j in range(1, count + 1):
   var value: int = bytes[i + j]
   if value < 128 or value > 191: return false
   code = (code << 6) | (value & 63)
  if code < minimum or code > 1114111 or (code >= 55296 and code <= 57343): return false
  i += count + 1
 return true
