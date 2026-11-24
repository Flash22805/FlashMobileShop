# Stage 3 supplier backend contract (design; not implemented)

Reviewed design updated after save-foundation commit `785188bf4b6464e6b624dc120008c62283fc15ba`.
This document specifies the NEXT bounded implementation. It is not evidence of supplier gameplay.
The published foundation has schema v2 with stock 0..1 and empty supplies. Full supplier state MUST
use schema v3 so older v2 builds fail closed, rather than misclassifying new supplier records as corruption.
Keep the shipped v1/v2 validators and migration behavior frozen. The existing `saves_v2` directory
is the authoritative save-family namespace for both v2 and later v3; only the snapshot version changes.

## Scope and compatibility
- Keep all repair phases, order fields, `_validate_job()`, history ordering, prices (1500/4200) and existing UI wiring.
- Keep `RepairDomain.buy_battery() -> String` and `RepairController.buy_battery() -> bool`: immediate local purchase,
  only when on-hand stock is zero; exactly one battery, one unchanged `cost` entry; otherwise `stock_owned`.
- Add supplier/parcel APIs; never route the reviewed buy button through delivery or remove native-input assertions.
- One SKU `astra_one_battery`, supplier `astra_parts`, quantities 1..3, capacity 20; no discounts/refunds/new SKUs.
- At most one non-stored supplier order; retain completed supplier records for ledger validation and retry deduplication.

## One authoritative v3 snapshot
Existing fields stay: `version=3,cash,inventory,order,ledger,settings,history,next_order_id`.
Keep the foundation fields `next_supply_id: int=1`, `supplies: Array[Dictionary]=[]`, `reservation: Dictionary={}` and enable their complete strictly validated supplier content.
`inventory` remains exactly `{astra_one_battery: int(0..20)}`: on-hand including reserved, excluding parcels/installed parts.
`reservation` is `{}` or `{order_id: String, item: BATTERY_ID, quantity: 1}`; no added fields inside repair jobs.
Each supply record has exactly:
`id="supply-N", request_id: String, supplier="astra_parts", item=BATTERY_ID, quantity:int(1..3),`
`unit_cost=1500, total_cost=quantity*1500, remaining_ms:int(0..30000), phase:String,`
`flaps_opened:int(0..15), stored_mask:int(0..(1<<quantity)-1)`.
IDs consecutive in placement order, next_supply_id=supplies.size()+1, counter bounded 1..1000000 like repair IDs.
`request_id` is a unique caller-held retry key (ASCII letters/digits/_/-, length 1..64); immutable purchase fields
are id/request_id/supplier/item/quantity/unit_cost/total_cost. Returned dictionaries are deep copies, never writable state views.

## Domain/API contracts
- `place_supply_order(request_id: String, quantity: Variant) -> Dictionary`: `{ok,error,supply_id}`;
  same key+quantity returns original success without mutation, even after completion; conflicting quantity rejects.
  Validate types before casts; reject busy parcel, insufficient funds, accounting/counter limits and capacity overflow.
  Success debits total_cost once, appends supply plus `supply_cost`, starts 30000ms countdown; no stock credit.
- `advance_delivery(elapsed_ms: Variant) -> String`: internal runtime API, finite integral 100ms quanta,
  0..30000 per call; saturating decrement; zero transitions `in_transit -> arrived` exactly once. No wall-clock catch-up.
- `can_apply_parcel(supply_id: String, action: String, payload: Dictionary={}) -> String`: side-effect-free preview.
- `apply_parcel_action(supply_id: String, action: String, payload: Dictionary={}) -> String`: revalidate then commit;
  empty string means success, otherwise no mutation; no repair mistake/damage changes for parcel rejection.
- Actions: `tear_tape` targets `TapeSeal`; `open_flap` targets one of FlapFront/Back/Left/Right (bits 0/1/2/3);
  `inspect_receipt` targets `Receipt`; `store_pack` targets `BatteryPack`, destination `stock`, index:int(0..quantity-1).
  Payload uses exact `part` strings above; store additionally requires `family=astra_one`. Unknown IDs/actions/parts reject.
  Caller invokes after completed physical gesture, never on tap/hover/gesture start; backend validates semantic targets/order.
- Parcel FSM: `in_transit -> arrived -> tape_removed -> flaps_open -> receipt_checked -> stored`.
  tear_tape only at arrived; open_flap only at tape_removed, each bit once. The two outer lids (Front/Back bits0/1) may open in either order; BOTH must be open before either inner side lid (Left/Right bits2/3), so the model cannot pass through a closed upper board. The fourth flap advances to flaps_open;
  inspect_receipt only at flaps_open; store_pack only at receipt_checked, unique index once, credits ONE battery;
  last pack advances to stored. Partial storing remains receipt_checked; all these committed actions autosave.
  No intermediate animation pose or separate tape/receipt bool: phase+two masks fully encode durable progress.
- `available_stock() -> int` returns on-hand minus reserved quantity; `reserved_for(order_id: String) -> bool` is pure.
  `_reconcile_reservation()` assigns one if current job is accepted/nonterminal/uninstalled and on-hand>=1,
  otherwise clears; invoke after accept, local buy, store_pack, cancel, install and migration. No explicit release button.
  Install requires its own reservation, decrements on-hand ONCE and clears reservation in the existing action;
  no decrement on reserve/release, no extra consume in rework, no refund after already-installed cancellation.
  Make/decline offer and issue leave no reservation. Cancel-before-install releases the same on-hand unit.

## Ledger and validation (replay, never trust totals)
- Preserve legacy entries/keys unchanged: `cost`, `consume`, `revenue`, existing amounts/items/order_id/balance rules.
- New `supply_cost`: base keys + `supply_id,quantity`; item BATTERY_ID, order_id="", amount=-1500*quantity.
- New `stock_receipt`: base keys + `supply_id,pack_index`; item BATTERY_ID, order_id="", amount=0; adds one stock.
- Every supply has exactly one matching cost; supplier costs follow consecutive supply IDs. Each receipt follows its cost,
  matches one stored_mask bit exactly, and occurs at most once; no receipt for an unchecked/unopened parcel.
  A later supply cost is legal only after ALL earlier supply packs were received (single outstanding parcel rule).
- Replay cash from 150000 and stock from zero, validate every balance and every intermediate cash 0..100000000.
  `cost` still requires replay stock==0 and adds one; `consume` changes its old stock==1 guard to stock>=1 then -1.
  Preserve known-job, unique consume/revenue, monotonically ordered job serials and installed/paid equivalences.
  Stock+all paid-but-unreceived packs must remain <=20 at every ledger prefix; both purchase paths enforce it.
  Final replay stock/cash must exactly equal snapshot; reservation must equal the deterministic final job/stock rule.
- Phase invariants: in_transit has remaining_ms>0 and both masks zero; all other phases have remaining_ms=0;
  arrived/tape_removed have zero stored_mask, arrived has zero flaps; tape_removed has 0..14 flap bits;
  flaps_open has flaps=15, stored=0; receipt_checked has flaps=15 and incomplete stored mask;
  stored has flaps=15 and full stored mask. All masks bounded; no invented/repeated/cross-supply receipt.
- Normalize only declared numeric fields using existing finite integral-number rule (JSON floats allowed).
  Reject bool/string/fraction/NaN/Inf/null, malformed collections, unknown ledger kinds and wrong fixed values.
  Keep v1 and foundation v2 normalization/validation frozen at stock 0..1; do not globally widen its bounds or remove old bad cases.
  Existing test with forged stock=2 stays rejected (no backing receipts); new valid stock>1 requires full replay evidence.
  Job dictionaries/history are copied intact; new responsibilities live outside them, with no changed FSM transitions.

## Save migration and rollback safety
- Keep existing `validate_v1_snapshot`, `normalize_v1_snapshot`, `validate_v2_snapshot` and
  `migrate_v1_to_v2` semantics unchanged. Isolate the foundation-v2 normalizer before widening stock.
- `validate_snapshot` explicitly dispatches versions 1/2/3; detect ANY integral future version before
  schema-shape checks. A changed-shape future primary/authoritative recovery candidate must never downgrade.
- Add `validate_v3_snapshot` with full stock/supply/ledger rules. Add `migrate_v2_to_v3`: validate frozen
  v2 first, preserve all existing fields/ledger/jobs/settings, set version3, then validate v3. A v1 profile
  follows the existing v1->v2 migration and the new v2->v3 conversion. Invalid legacy data is never repaired
  by default-filling or widened bounds. Runtime snapshot/restore becomes canonical v3.
- Preserve one active snapshot family in `user://saves_v2/<slot>.json` with the existing verified temp,
  backup, rollback and restore flow. Keep the `user://saves` v1 family read-only and intact.
- On loading a valid v2 source, atomically persist its v3 conversion while preserving a valid predecessor;
  test interrupted migration at each existing write/rename window. No separate finance/inventory store.
- ANY existing v2-family artifact/evidence prevents stale v1 fallback. Failure to load must preserve current
  memory and incompatible bytes, block normal writes for corruption/incompatibility, and permit explicit
  confirmed new-game reset. A genuinely absent manual-load slot must continue allowing autosave.
- Old v2 binaries encountering the v3 primary must return unsupported_version, preserve bytes and block writes;
  prove this with the frozen v2 loader/fixture in an isolated test copy. Old v1 binaries use their unchanged
  v1 directory and resume the pre-migration fork. No automatic fork merging or downgrade is supported.
- Retain strict UTF8/JSON/type handling, exact corrupt-byte retention and tested primary>rollback>backup
  precedence. First-save temporary data is admissible only without stable/corrupt evidence. Do not claim
  physical power-loss/fsync guarantees beyond the existing deterministic filesystem crash fixtures.

## Controller, ownership and timing
- `inventory_domain.gd`: supplier schema/actions/reservation helpers/replay validation, pure typed logic; domain owns state.
  `repair_domain.gd`: canonical v3 snapshot/restore wiring, frozen v1/v2 entry points, minimal hooks in buy/accept/cancel/install/reset.
- `repair_save.gd`: version routing, read-only legacy selection, atomic migration, future-version/write guards.
  `repair_controller.gd`: matching place/parcel APIs, save+feedback/state signals; preserve legacy methods/return semantics.
- Runtime delivery clock accumulates monotonic focused/unpaused gameplay time (repair view counts), quantized 100ms;
  persist remaining_ms at 5-second checkpoints, arrival, every committed action/manual save, pause/background/exit.
  No per-frame disk write or offline progress; crash may conservatively lose <5 seconds. Resume resets runtime accumulator.
  Existing prepare/commit compares the FULL snapshot: defer clock checkpoint/arrival mutation while pending_action exists,
  then flush on commit/cancel; new supplier/parcel mutations reject `action_busy`. Clock checkpoints/arrival use a separate supplier signal, not the existing repair `state_changed` rebuild path, so an in-progress pointer drag is not reset. Never invalidate a valid repair gesture
  just because delivery time advanced; persist accrued clock and successful action together in one snapshot.
- New APIs mirror existing memory-commit-on-write-error semantics, retain `save_failed`, never reapply a committed debit/
  receipt on retry; retry saving same state. Fail-closed incompatible/corrupt-load protection is distinct from transient I/O.
- Future UI owns authored ParcelBase/TapeSeal/FlapFront/Back/Left/Right/FoamTray/Receipt/BatteryPack animations/gestures;
  assets remain artist-owned. This milestone completes callable backend/timing APIs/tests, no stub buttons or UI integration.

## Required test matrix / handoff gate
- Frozen v1 fixtures: every repair phase/mask, rework, terminal/history, unused stock, settings and legacy ledgers migrate
  unchanged; all old malformed/type/ledger/order cases still reject BEFORE migration. v3 JSON roundtrip at every action; all valid foundation-v2 states migrate unchanged apart from version.
- qty 1/2/3; funds/capacity boundaries (including outstanding packs and legacy buy); invalid types/IDs/keys/counters;
  duplicate request identical/conflicting; no debit/stock on rejection; 3-pack normal cost=4500, receipt stock=3.
- Arrival/tear/four distinct flaps/receipt/each pack: wrong order/target/family/index, repeats, partial save/load,
  forged masks/missing/duplicate/reordered/wrong-amount ledger entries; receipt exactly once across restart and save failure.
- Reserve before/after accept or delivery/local buy, cancel before/after install, stock>1 across multiple jobs,
  rework no second consumption, unchanged first/two-job totals 152700/155400 and existing native UI purchase flow.
- Migration crash windows and mixed-version backup/rollback/temp/corrupt fixtures; exact corrupt-byte retention,
  future version blocks load/write; old v1 namespace isolation and old v2 refusal of v3; failed restore leaves memory unchanged.
- Clock pause/focus/background/reload, quantization/checkpoint write count, arrival once, pending gesture during arrival,
  transaction/save failure retries. Run pinned Godot import/resources, backend + migration + delivery suites and existing pointer,
  repair UX/mobile UI regressions; inspect logs. Physical parcel gestures/device behavior are later integration gates.
