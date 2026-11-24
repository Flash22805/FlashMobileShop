# Opt-in queue save storage

`RepairSave` exposes `save_queue_slot(slot, snapshot, explicit_reset = false)` and `load_queue_slot(slot)` for isolated queue fixtures and the later runtime cutover. These methods use the existing `user://saves_v2` profile family and its atomic temporary, backup, and rollback files. They do not create a separate queue directory or profile authority.

## Format rules

- `save_queue_slot` accepts a validated canonical v4 snapshot only. It normalizes declared integral schema numbers with `QueueSnapshot.normalize_snapshot`, then validates the complete result before writing.
- `load_queue_slot` reads v4 directly. It also accepts validated v3 and v2 files from `saves_v2`, and validates v1 files only in the legacy `user://saves` family. Legacy profiles pass through the frozen v1 → v2 → v3 migrations and then `QueueSnapshot.migrate_v3_to_v4`.
- A migrated profile is durably written as v4 in `saves_v2` before a successful load is returned. Migration failure leaves the original source bytes available for retry.
- Valid future versions above v4 fail before schema-shape validation and block fallback to older backups or legacy profiles. Normal writes also refuse to replace that evidence. An explicit reset follows the established save policy and preserves unsupported or corrupt bytes as `.corrupt.*` evidence before replacing the active profile.
- Recovery keeps the existing precedence: primary, rollback, then backup. Temporary and restore-temporary files are considered only when there is no stable or corrupt evidence. Every recovery candidate and verification read uses the same queue-aware version policy as the requested API.

## Compatibility boundary

The existing `save_slot` and `load_slot` APIs retain their default schema-v3 behavior and reject v4 as unsupported. This keeps older builds from silently downgrading a queue profile. Queue storage is not enabled by the normal controller or game startup; a later cutover must choose these APIs explicitly after the customer handoff lifecycle is complete.
