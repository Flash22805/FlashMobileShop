# Offline multi-phone queue snapshot contract

Status: offline schema preparation only. Runtime snapshots remain schema v3. This document does not claim multi-phone gameplay, customer pickup, or v4 save loading/writing is implemented.

## API and boundaries

The pure contract module is `scripts/queue_snapshot.gd`, class `QueueSnapshot`. It exposes:

- `normalize_snapshot(raw) -> Dictionary`: deep-copies an input dictionary and converts only declared finite integral schema numbers. It never mutates the input or normalizes job metadata.
- `validate_snapshot(raw) -> String`: empty string means valid; otherwise returns a stable validation error. It rejects future versions before schema checks.
- `migrate_v3_to_v4(raw) -> Dictionary`: returns a validated v4 snapshot or `{}`. It validates the unmodified source through the existing v3 validator before converting a copy.
- `expected_reservations(records, inventory) -> Array[Dictionary]`: derives reservations in FIFO intake order.

V3 job rules are reused through `RepairDomain._validate_job`; supplier shapes use `InventoryDomain._validate_supplies`. V4 owns a separate ledger replay. No old validator, `SAVE_VERSION`, `RepairSave` dispatch, runtime domain/controller, UI, or save writer is changed by this preparation.

## Exact v4 snapshot shape

Top-level keys are exactly: `version`, `cash`, `inventory`, `ledger`, `settings`, `supplies`, `next_supply_id`, `next_order_id`, `next_intake_id`, `records`, `selected_order_id`, `incoming_order_id`, and `reservations`. Version is 4. Inventory retains the existing one-SKU dictionary; supplier records retain their existing v3 shapes.

`records` is the sole stored order/history collection, sorted by allocated order ID. Every record has exactly `{repair, intake_id, customer_id, handoff_state}`. `repair` is the entire existing job dictionary, including any valid legacy extra metadata; new queue metadata stays outside it. The runtime `domain.order` adapter can later reference the selected wrapper's `repair` dictionary without a duplicate authoritative job.

`selected_order_id` references one active accepted record and is empty iff no active accepted record exists. `incoming_order_id` references the sole offered record or is empty. Offers allocate `battery-N` at creation, using the existing `next_order_id` name and semantics; a pending offer must be the latest allocated record. Accepting it assigns the next intake ID without allocating another order ID. The offer never replaces the selected repair.

All allocated records are present exactly once with IDs `battery-1` through `battery-(next_order_id-1)`; `next_order_id == records.size() + 1`. Accepted records, including terminal records, have consecutive intake IDs `1..M`; never-accepted records use `intake_id=0`, and `next_intake_id == M + 1`. Owner IDs are deterministic from the allocated ID, `customer-battery-N`, never from a display name.

Handoff mapping is deterministic: offered → offered; declined or cancelled from offered → not_accepted; accepted active work → in_repair; unpaid issue/QC success → ready_for_pickup; paid complete → picked_up; accepted cancellation → returned_unpaid. At most three currently nonterminal accepted jobs may exist, including unpaid issue jobs. This is a final-snapshot bound only: without acceptance/cancellation events, validation does not claim historical queue-capacity proof.

## Migration, reservations, and accounting

Migration first calls the frozen v3 snapshot validator. It preserves cash, inventory, ledger, settings, supplies, counters, every job ID, and the complete legacy repair dictionary. V3 history/current order records become canonical wrappers; accepted intake IDs follow allocated-order sequence. V3 `next_order_id` is preserved. The migrated output must pass the v4 validator before it is returned.

Reservations are an array of the existing `{order_id, item, quantity}` entries, sorted by intake ID. One on-hand battery reserves the oldest eligible active pre-install job at a time, up to available stock. Installed, terminal, and never-accepted jobs are ineligible. Selecting a different job cannot change reservations.

V4 replay retains existing repair cost, consume, revenue, supplier-cost, and receipt semantics. It checks every cash and stock/outstanding-pack capacity prefix, exact final cash/stock, supply masks, one consume per installed repair, and one revenue after that same repair's consume. It permits job 2's valid consume/revenue before job 1's; the frozen v3 validator continues to reject that order. Queue capacity is checked on the final current nonterminal accepted set, not inferred from ledger history.

The v4 normalizer converts only known numeric fields when they are finite, integral, and in the declared normalization range. Booleans, strings, fractions, NaN/Inf, unknown metadata, and out-of-range values are not cast into valid values. Future integral versions fail before top-level shape validation.

## Test and CI gate

`tests/run_queue_snapshot.gd` exercises v3 phases and terminal mappings, all valid removal/tightening masks, rework, partial supplier progress, legacy metadata collisions, JSON-style numbers, migration purity, counters/references, capacity, FIFO reservations, out-of-order v4 replay, malformed ledger prefixes, future-version refusal, and v3 rejection preservation. The complementary independent `tests/run_queue_snapshot_adversarial.gd` covers reconciled duplicate/missing financial events, partial repeated receipts, integral-float metadata preservation, malformed nested types and frozen v3 rejection of valid v4 completion order. Both run in `tools/ci/validate.sh` immediately after the frozen save-migration suite. Runtime v4 activation requires a later separately reviewed compatibility and customer-handoff change.

## Next coherent runtime adapter

- Keep canonical records authoritative. Adapt `RepairDomain.order`, `RepairController`, `HUD.set_session` and `OrderJournal` to selected repair, separate incoming offer and derived accepted/history projections; expose real family/customer/intake/phase and FIFO parts-waiting status. Default profile reads/writes stay v3 while v4 fixtures exercise this adapter.
- Bind `prepare_action` and commit to the selected order ID. Before selecting another record, abort `RepairWorkspace.abort_in_flight`, flush deferred supplier time, then rebuild its masks/parts without resetting progress through workspace enter/exit. Keep the physical selected tool global to the one bench and clear only transient gesture state.
- `main._accept_offer` must preserve the accepted phone while its dropoff owner leaves. Ordinary arrivals retain the focused/unpaused 60-second floor and physical routes, independent of the selected repair. Replace name-based generic-customer issue handling with stable owner/order IDs; unpaid issue stays capacity-counted until explicit exact-owner pickup/payment.
- Test both-direction switching after partial removal/tightening, interrupted drag, selection/reload, one scarce reserved battery, full-shop acceptance with unchanged pending offer, wrong/repeated owner pickup and pause/focus arrival bounds. Enable v4 storage only with the complete adapter and owner lifecycle in one reviewed cutover; preserve frozen legacy validation and the existing native-input/repair regressions.
