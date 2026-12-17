# Foundation 06a63 — Red game dispatch and patrol scheduling

The existing game flight limits, missions, native DCS controllers and paid
loadout handshake remain in place. The dispatcher now resolves stale queued
assignments before sorting them; equally ranked paid requests with a matching
grant precede unpaid requests. Missing reservation timestamps are established
once so stale jobs can expire. Already active, registering or held airframes
cannot create another native flight.

After a paid native launch, the independent recon scheduler receives the next
available dispatch opportunity unless a queued baseline patrol takes priority.
Routine site surveys and operation reviews for the same site are deduplicated;
off-site review coordinates remain separate. Returning, landed and retiring
flights still occupy native flight capacity but no longer count as active
patrol coverage. The native patrol task and airframe selection are unchanged.

A counter-operation whose carrier is reserved or active cannot also initiate
a ground movement for the same operation. Existing delivery caps and the
economy are unchanged. This is a scheduling and lifecycle update, not a
replacement for native DCS flight AI.

Fresh campaign, no migration. Offline test coverage includes equal-priority
requests, stale reassignment, survey scheduling, returning patrol coverage and
unique survey jobs. Live DCS verification remains required.
