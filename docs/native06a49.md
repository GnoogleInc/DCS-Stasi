# Foundation 06a49 – player weapon economy

- The prepared Syria mission sets native ammunition and fuel to unlimited;
  aircraft stock remains finite and controlled by the campaign.
- Commander no longer sells ammunition freight. The pricing catalogue
  remains visible, and general supply transport is unchanged.
- Blue players see faction treasury, current loadout value and cumulative
  billed weapons for their aircraft in the native DCS text area. The host
  publishes confirmed balances and the existing factory discount.
- The mission observes individual aircraft ammo counts every two seconds.
  Initial loadout and any increase in a weapon count are billed; firing,
  jettisoning or unloading does not incur a charge or a refund. Known
  catalogue prices are used first; unlisted game missile, rocket and
  bomb categories use provisional campaign prices. Guns are free.
- The host consumes a session-bound monotonic total on checkpoint, saves
  the debit with the economy, and carries unpaid costs as debt. Pending
  Market commitments are protected. While in debt new paid purchases
  are unavailable. Native unlimited stock itself does not prevent rearm
  when broke.
- Dynamically spawned FARPs lack mission-editor warehouse flags; if their
  ammunition support is operational, the existing 60-second service
  sweep replenishes supported weapon resources.
- This is snapshot-based accounting. A weapon expended and replaced
  between observations, native ammo unavailable/unknown, or slot ID
  changes may require further native testing. No live DCS multiplayer
  verification is claimed.

## Live test

1. Launch Commander and host the newly prepared mission; wait for READY.
2. Join a Blue aircraft with an empty loadout. Verify its readout and funds.
3. Load known store items; verify the calculated charge and treasury after
   the checkpoint. Load a second player and compare shared faction funds.
4. Fire or jettison a weapon and verify no additional charge; rearm and
   verify only the newly loaded rounds are billed.
5. Use Debug to lower cash, load weapons, verify debt and subsequent income
   repayment; verify paid aircraft/supplies cannot be ordered while in debt.
6. Restart and verify balances/debt persist. Verify aircraft slot stock and
   utility rearming are unchanged, including supported dynamic FARPs.
