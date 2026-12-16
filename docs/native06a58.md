# Foundation 06a58 — ballistic missile game catalogue

Remove the M270, BM-21 and M109 conventional support entries from the player
ground catalogue. Keep Scud-B (1200 supply points) and add the Iskander
(1800 supply points, chosen campaign balance price). Use the standard HE
Currenthill DCS core asset, CHAP_9K720_HE, rather than requiring a mod.
The existing native model availability, individual placement and Commander
finite game firing order interface are unchanged.

The owner will need a DCS version with the Currenthill assets. A missing native
model is rejected by the existing construction check without spending supplies.
Live DCS firing still requires verification. No previous-release save migration.

References: DCS Currenthill asset announcement and Quaggles DCS data catalogue
(_G/db/Units/Cars/Car/CHAP_9K720_HE.lua).
