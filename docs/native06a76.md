# Foundation 06a76 — one native ground group per deploy zone

Each numbered deploy zone at a friendly location has a stable native group name. Subsequent purchase batches, including mixed ordinary ground and air-defence components, expand that group. Other numbered zones at the same location remain independent. Unit records carry their immutable zone ID separately from the original transaction batch, and rehost restores all surviving members of each zone together.

DCS has no verified append-unit primitive, so a live expansion verifies and recreates the existing native group at its current positions plus the new units. If existing units are damaged, expended, occupied, moving or cannot be verified, expansion is refused without charging supplies or creating a separate group. A failed replacement rolls back the previous group when possible. Dedicated fire-support equipment requires its own single-unit zone; static FARPs are not ground-group members. Normal ground groups can still be moved using Commander.

Zone membership persists in the campaign; F10 polygon markers are still session-local and should be recreated with the same zone numbers and supply locations after rehost. Fresh campaign required for this release. Offline tests passed; live DCS verification remains outstanding.
