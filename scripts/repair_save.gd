class_name RepairSave
extends RefCounted

const SAVE_DIR: String = "user://saves"

static func save_slot(slot: String, snapshot: Dictionary) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 var validation: String = RepairDomain.validate_snapshot(snapshot)
 if not validation.is_empty(): return {"ok": false, "error": validation}
 var directory: String = ProjectSettings.globalize_path(SAVE_DIR)
 var make_error: int = DirAccess.make_dir_recursive_absolute(directory)
 if make_error != OK: return {"ok": false, "error": "directory_write_failed"}
 var path: String = _path(slot)
 # Recover any committed rollback before staging a new write.
 if FileAccess.file_exists(path + ".rollback") or (not FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak")):
  var recovery: Dictionary = load_slot(slot)
  if not recovery.get("ok", false): return recovery
 var temp: String = path + ".tmp"
 var backup: String = path + ".bak"
 var backup_temp: String = backup + ".tmp"
 var contents: String = JSON.stringify(snapshot, "\t", false)
 var write_result: Dictionary = _write_file(temp, contents)
 if not bool(write_result.get("ok", false)): return write_result
 var verify: Dictionary = _read_snapshot(temp)
 if not bool(verify.get("ok", false)):
  DirAccess.remove_absolute(temp)
  return {"ok": false, "error": "temporary_verify_failed"}
 if FileAccess.file_exists(path):
  var current: Dictionary = _read_snapshot(path)
  if bool(current.get("ok", false)):
   var backup_write: Dictionary = _write_file(backup_temp, str(current["text"]))
   if not bool(backup_write.get("ok", false)):
    DirAccess.remove_absolute(temp)
    return {"ok": false, "error": "backup_write_failed"}
   var backup_check: Dictionary = _read_snapshot(backup_temp)
   if not bool(backup_check.get("ok", false)):
    DirAccess.remove_absolute(temp)
    DirAccess.remove_absolute(backup_temp)
    return {"ok": false, "error": "backup_verify_failed"}
   if FileAccess.file_exists(backup):
    if not _read_snapshot(backup).get("ok", false):
     var evidence: Dictionary = _preserve_corrupt(backup)
     if not evidence.get("ok", false): return evidence
    if DirAccess.remove_absolute(backup) != OK: return {"ok": false, "error": "backup_remove_failed"}
   if DirAccess.rename_absolute(backup_temp, backup) != OK:
    DirAccess.remove_absolute(temp)
    return {"ok": false, "error": "backup_rename_failed"}
  else:
   var preserved: Dictionary = _preserve_corrupt(path)
   if not bool(preserved.get("ok", false)):
    DirAccess.remove_absolute(temp)
    return preserved
 var rollback: String = path + ".rollback"
 if FileAccess.file_exists(rollback):
  if not _read_snapshot(rollback).get("ok", false):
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

static func load_slot(slot: String) -> Dictionary:
 var slot_error: String = _slot_error(slot)
 if not slot_error.is_empty(): return {"ok": false, "error": slot_error}
 var path: String = _path(slot)
 var primary: Dictionary = _read_snapshot(path)
 if bool(primary.get("ok", false)):
  return {"ok": true, "data": primary["data"], "recovered": false, "source": "primary"}
 var had_primary: bool = FileAccess.file_exists(path)
 if had_primary:
  var preserved: Dictionary = _preserve_corrupt(path)
  if not bool(preserved.get("ok", false)):
   return {"ok": false, "error": "corrupt_evidence_failed", "detail": preserved.get("error", "")}
 # A rollback is the immediately preceding committed state, newer than backup.
 var stable_exists: bool = had_primary or FileAccess.file_exists(path + ".rollback") or FileAccess.file_exists(path + ".bak")
 var candidates: Array[String] = [".rollback", ".bak"]
 # First-save temp is admissible only without any stable/evidently corrupt save.
 if not stable_exists: candidates.append_array([".tmp", ".restore.tmp"])
 var any_exists: bool = stable_exists
 for suffix in candidates:
  var candidate: String = path + suffix
  if not FileAccess.file_exists(candidate): continue
  any_exists = true
  var recovered: Dictionary = _read_snapshot(candidate)
  if recovered.get("ok", false):
   var installed: Dictionary = _install_primary(path, recovered["text"])
   if not installed.get("ok", false): return installed
   return {"ok": true, "data": recovered["data"], "recovered": true, "source": "rollback" if suffix == ".rollback" else ("backup" if suffix == ".bak" else "temporary")}
  var evidence: Dictionary = _preserve_corrupt(candidate)
  if not evidence.get("ok", false): return evidence
 if not any_exists: return {"ok": false, "not_found": true, "error": "save_not_found"}
 return {"ok": false, "error": "no_valid_save", "detail": primary.get("error", "")}

static func _install_primary(path: String, contents: String) -> Dictionary:
 var temp: String = path + ".restore.tmp"
 # Reuse a verified recovery temp; never truncate the only surviving first-save temp.
 var existing: Dictionary = _read_snapshot(temp)
 if not existing.get("ok", false) or existing.get("text", "") != contents:
  var written: Dictionary = _write_file(temp, contents)
  if not bool(written.get("ok", false)): return written
 var check: Dictionary = _read_snapshot(temp)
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

static func _read_snapshot(path: String) -> Dictionary:
 if not FileAccess.file_exists(path): return {"ok": false, "error": "missing"}
 var file: FileAccess = FileAccess.open(path, FileAccess.READ)
 if file == null: return {"ok": false, "error": "read_open_failed"}
 var bytes: PackedByteArray = file.get_buffer(file.get_length())
 file.close()
 if not _valid_utf8(bytes): return {"ok": false, "error": "invalid_utf8"}
 var contents: String = bytes.get_string_from_utf8()
 var parser: JSON = JSON.new()
 if parser.parse(contents) != OK: return {"ok": false, "error": "invalid_json"}
 var parsed: Variant = parser.data
 if typeof(parsed) != TYPE_DICTIONARY: return {"ok": false, "error": "invalid_json", "text": contents}
 var data: Dictionary = RepairDomain.normalize_snapshot(parsed)
 var validation: String = RepairDomain.validate_snapshot(data)
 if not validation.is_empty(): return {"ok": false, "error": validation, "text": contents}
 return {"ok": true, "data": data, "text": contents}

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

static func _slot_error(slot: String) -> String:
 if slot.is_empty() or slot.length() > 32: return "invalid_slot"
 for i in range(slot.length()):
  var c: String = slot.substr(i, 1).to_lower()
  if not ((c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c in ["_", "-"]): return "invalid_slot"
 return ""

static func _path(slot: String) -> String:
 return ProjectSettings.globalize_path(SAVE_DIR.path_join(slot + ".json"))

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
