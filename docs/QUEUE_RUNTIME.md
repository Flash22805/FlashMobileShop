# Queue runtime adapter

The queue runtime is an opt-in adapter for isolated fixtures. The normal game still starts `RepairDomain`, reads and writes schema v3 through `RepairSave`, and does not load or write v4 profiles.

## Canonical state

`QueueRuntime.records` is the only stored order/history collection. Each element is the exact v4 wrapper from `QUEUE_CONTRACT.md`; `repair` contains the existing repair job, and queue ownership, intake, and handoff fields stay beside it. `QueueRuntime.order` is rebound to the selected wrapper's `repair` dictionary. It is an alias, so the existing repair actions update the canonical record directly. The adapter does not keep a second mutable repair, cash, inventory, ledger, or supplier copy.

The inherited `RepairDomain.history` array is intentionally unused and stays empty. UI code must read `presentation_snapshot()` or the canonical `records`; it must not use `history` to decide whether queue work exists. The presentation's `history` is a derived list of accepted terminal repair copies for existing display code.

Only one incoming offer can exist. It receives its allocated `battery-N` ID when created and stays separate from the selected repair. Acceptance allocates one intake ID and leaves the current selection unchanged unless no accepted active repair exists. Three accepted nonterminal repairs may be present, including an unpaid QC pass in `issue`. A full queue refuses acceptance without consuming or changing the offer.

Battery reservations are derived in intake FIFO order from current stock. Selection does not change them. An install action still passes through the inherited domain validation and additionally requires the selected order to own its reservation. Canceling the selected repair releases its reservation and selects the oldest remaining active repair. Queue-mode `issue` returns `queue_pickup_pending`; this adapter does not let the bench issue a phone or add repair revenue without a future exact-owner pickup flow.

`snapshot()` always returns the canonical v4 shape. `restore()` validates before assignment and changes no live fields on invalid input. It also accepts a v3 snapshot only through `QueueSnapshot.migrate_v3_to_v4`, which first runs the frozen v3 validator. `presentation_snapshot()` is a display-only v3-shaped projection with queue fields added; it is never accepted by a save writer.

## Controller and workspace

`RepairController.enable_queue_fixture(snapshot, writer, reader)` is the only controller entry to queue mode. Call it after `start(unique_slot, true)` has established an `isolated_` slot. It validates/migrates into a temporary runtime, then calls the injected writer with the canonical v4 snapshot; a failed setup leaves the existing v3 domain in place. The fixture writer must store the snapshot in a unique isolated JSON test file and return `{ "ok": true }` only after the write succeeds. The optional reader takes no arguments and returns `{ "ok": true, "data": snapshot }`. Queue saves and loads route only through these callbacks. They never fall back to `RepairSave`.

Before a valid change of selected ID, the controller emits `order_selection_will_change`. The active workspace aborts its drag/tween and flushes deferred supplier time before rebinding. Action preparation stores both the domain snapshot and selected ID; commit rejects stale actions. Invalid, offered, and terminal IDs fail selection before the signal, leaving a pending valid action untouched. A valid in-memory selection returns success even if its checkpoint write fails; `last_save_ok` and the save-failure feedback report the persistence failure, and a later successful checkpoint can persist the selected ID.

The workspace keeps its existing physical tool choice, camera, and bench active during selection. For queue mode it only displays the green replacement battery when the selected repair owns the FIFO reservation. Installed batteries remain visible after their reservation is consumed. The existing v3 visibility rule is unchanged.

## Scope boundary

This adapter does not add customer arrivals, customer dropoff/pickup routing, exact-owner payment, default v4 profile persistence, or a production migration/cutover. Unpaid QC jobs remain active and capacity-counted. The normal default profile and single-order game remain schema v3 until those owner lifecycle pieces are reviewed together.
