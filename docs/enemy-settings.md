# Enemy aircraft settings

The Enemy tab exposes the aircraft procurement policy, reserve targets per role,
model preferences, additional Blue-site thresholds, purchase interval and cash
reserve. Settings are host-only, saved atomically as enemy-aircraft.json in the
active campaign folder, and loaded on rehost. Edit while the campaign is active.
The policy file is separate from checkpoint exports; exporting a campaign does
not export the policy. Existing airframe purchases are not repriced or discarded
when the policy changes.

Default bomber reserves: one Tu-95MS at 30 additional Blue sites, two bombers
selected from Tu-95MS, Tu-160 and Tu-22M3 at 50 additional sites. The shared
price catalogue adds these AI-only aircraft at provisional game prices of
200000, 250000 and 150000 respectively. They have no player parking/delivery
classification. This is inventory only; native DCS airbase suitability, aircraft
spawning, bomber tasks, weapon compatibility and missile execution remain
unimplemented and must be verified in-game.

Fixed the checkpoint structure validator to accept the optional Red ledger
on version 5 saves. No MIZ change is needed.

## Ownership versus commitment

Default fighter purchase pools now include advanced fighters from the opening
tier. New aircraft still cost the normal catalogue price and fill existing role
targets; older fighters remain available. Separate editable commitment values
for advanced fighters, advanced weapons and bombers are 0–100 percent by tier.
These are stored and shown as policy previews only, until native dispatch and
weapon accounting are implemented. Default bomber purchase thresholds are
unchanged. Existing custom policy files preserve all model preferences and
gain default commitment values on read; Reset to defaults opts into the new
fighter pools. No existing airframe is changed or removed.
