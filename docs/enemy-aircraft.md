# Enemy aircraft progression and operational reserves

Blue sites above the opening headquarters determine the current procurement tier:
0–4, 5–14, 15–29, 30–49, and 50+. Older model options stay unlocked while
the current tier supplies preferred models. Existing purchases are never upgraded
or removed simply because the tier changes.

The host purchases up to one aircraft per 300 campaign seconds, at a currently
Red airbase, using the shared aircraft list price. The cost is committed to the
same verified checkpoint as the airframe record. The Red treasury retains at
least 25% of opening cash for future ground and ammunition purchases.
Planned unspawned reserve counts are 4/8/12/16/20 aircraft by tier; these are
procurement targets, not limits on simultaneous DCS spawning. The role mix
includes a transport helicopter at every tier. Older airframes count towards
the reserve target and are not forcibly sold. Existing records at captured
airbases remain in the ledger as unavailable.

This is a host-side operational inventory only. No aircraft are physically
spawned, transferred, damaged, armed or assigned to missions by this change.
Native dispatch, airframe losses other than loss of their base, weapons
accounting, ground equipment prices, and two-way capture are subsequent work.
The current shared catalog has only four ground component SKUs, all Blue
equipment; a shared Red ground catalog still needs to be established.

Old saves migrate without changing their cash or existing garrison losses.
No MIZ change is required. Commander Debug displays progression, preferred
and unlocked models, individual airframes, spending and assigned bases.

Test: `python -B tests/enemy06.py`, plus existing checkpoint and economy
tests. Live mission behavior remains unverified.
