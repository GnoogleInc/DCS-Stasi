# Foundation 05d · Guaranteed paid cargo

Close DCS, pull main, run Start Stasi.cmd and host the generated 05d Next host mission. Wait for campaign readiness before ordering.

Every paid freight order accepted by the mission gets a delivery record independent of the transport. Under normal conditions the goods arrive on the first safe poll after landing at Rayak. The aircraft may still be taxiing. Parking, cleanup or later loss cannot apply or reverse a completed receipt. Debug flights remain empty and aircraft purchases retain their own collection rules.

If no stand is available or dispatch fails, the order can complete directly. A crash, a terminal tracking failure or 60 continuous seconds missing also triggers delivery. A stuck order has a 900-second simulation time limit per mission run, including time spent waiting in the queue. If a transport still occupies the arrival slot, a subsequent paid order can be fulfilled directly. Only the original order is charged.

Acceptance requests a checkpoint. An interrupted order in a verified save is restored with its manifest and a fresh timeout. Settlement requests another checkpoint containing the completed order and remaining counts. If a native write fails or cannot safely proceed by the deadline, the campaign saves the intended absolute stock and pauses warehouse operations. Confirm the save and rehost to apply those counts. CTLD items continue to use the campaign ledger. A process exit before a verified checkpoint can still roll back unsaved changes. Orders rejected before acceptance and historical lost or review records are unchanged.

## Comparison and checks

The legacy src/mission/campaign/suppliers.lua distinguished loss before and after unloading. Foundation 05b held missing arrivals for review. The 05c log parser allowed a narrow exception for native parking refusal. The 05d builder keeps the 05b aircraft tracker and hook, removes the warning dependency and separates fulfillment from aircraft status. The launcher recognises the previous 05c hook. Verified saved receipts also repopulate Commander after its live log window rolls over.

Build with python rebuild/build05d.py. Run python tests/parking05.py for the guaranteed delivery cases including the partial-write and rehost check. In live DCS, verify one paid receipt at landing, compare counts after aircraft cleanup, then rehost after a verified save. A debug flight should leave warehouse counts unchanged. Offline simulations cannot verify native DCS timing.
