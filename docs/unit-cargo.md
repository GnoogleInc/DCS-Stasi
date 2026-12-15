# CTLD unit cargo
Uses the existing Stasi radio transport and ground construction systems.
Compared src/mission/legacy/ctld.lua troop/vehicle assets and capacities:
reuse Soldier M4 GRG and M1043 HMMWV Armament model names, not the separate
legacy CTLD ledger. Existing M113 model is used for larger fixed-wing cargo.
One cargo package or supply load per aircraft. New unit cargo is purchased
with HQ supply points on the ground at Rayak, with native internal cargo
mass. Provisional game capacities: Mi-24P/UH-1H/Mi-8MT 800 kg (four/eight
infantry); CH-47Fbl1 5000 kg (also Humvee); C-130J-30 15000 kg (also M113).
Weights: section 400, squad 800, Humvee 2500, M113 12000 kg. Prices:
40, 80, 150, 120 supply points respectively. No heavy tanks, sling loads,
or pickup of already deployed forces. F10 Load infantry / vehicle,
land and stop on suitable terrain, then Unload infantry / vehicle.
Serialized ground placement uses existing collision checks, persists verified
units as normal ground groups, and moves the paid debit to construction.
A missing carrier or restart loses loaded cargo, matching existing supply
cargo rules. Failed preflight placement retains the package; uncertain
native mutations pause construction rather than create duplicates.
Mock/ledger tests added; no native flight or placement validation performed.
