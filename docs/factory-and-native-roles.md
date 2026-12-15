# Factory discount and native Red flight roles

Player-owned factories grant a flat 10% discount, nonstacking, on new cash
purchases (aircraft, weapons and supplies). Unit prices round down, minimum
one credit; debug remains zero. Construction points and Red historic shared
list price accounting are unchanged. Receipts record the discount and retain
their price after territory changes. Server rejects stale discount quotes.

Legacy ai_commander.lua used bounded STRIKE tasks to known game target zones.
The rebuild reuses its verified aircraft ledger and delayed native launch
verification. Additional PyDCS simulator references provide MiG-29A/S, Su-27,
J-11A CAP, L-39ZA/Su-25/Su-25T strike, Tu-95MS and Tu-160 bomber profiles.
Ammunition procurement only buys implemented stores, including rack
multiplicity. Native AttackGroup tasks use positive, recent in-game sensor
observations; no synthetic weapon releases or damage. Bomber payload IDs
are simulator-reference candidates, not live verified. A failed payload is
held using the existing quarantine system.

Existing two combat-slot and two recon-slot caps remain. At most one
ground-strike/bomber assignment at once. Unimplemented models, including
Tu-22M3 and attack helicopters, are excluded from automatic procurement;
desired tier totals can remain underfilled. No native test has run.
References: pydcs/dcs dcs/planes.py and weapons_data.py, Hoggit DCS task API.
