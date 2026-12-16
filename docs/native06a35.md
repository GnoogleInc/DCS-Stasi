# Foundation 06a35 — reactive game AI

This increment implements existing campaign requirements rather than adding a new mode.

- Red sensor observations from separate sources are combined for up to 60 model seconds, with a maximum of 512 current correlated contacts. Ground observations retain the original site radius; classified air observations can be associated with a nearby Red defensive game objective (30 km game radius). The position comes from the native sensor only. Aircraft outside a site's radius may therefore still produce a game response report.
- New local air reports can enter the existing QRF queue before the next periodic checkpoint; changed intelligence requests a checkpoint at most every 30 seconds. Old reports still age out.
- Original quiet limit is two combat aircraft; separate reported activity regions increase that to three or four. Additional slots are QRF only (or restoring missing baseline CAP), not blanket spawning. Paid loadouts, ownership, readiness, cooldowns and the original two-pending-request limit are retained. When pressure ends, extra flights return normally, rather than being removed.
- Keep baseline CAP coverage while responding to other areas. Recon prioritises recent danger reports and revisits objectives instead of ignoring the ranked queue once every site has been visited.
- Existing defensive upgrade selection weighs recent direct contact reports in addition to regional activity and objective importance. Ground strike and recapture purchases hold on newly identified air defence rather than assuming one observed defence is harmless.
- If fresh reaction reports exist and no operational fighter remains, purchase a replacement from the configured reserve if affordable. If no fighter is armed, procure one compatible paid loadout from the reserve; normal spending remains restricted. No free aircraft or ammunition, and explicit zero fighter targets remain respected.

These are game abstractions, not a complete intelligence or air-campaign model. The host continues to store positive site reports; absence of a detection is not a confirmed clear area. Persistent reports are not yet a per-contact history across rehosts. Native controller behaviour and the increased concurrent aircraft workload require live DCS testing.

## Live test
1. Run Start Stasi.cmd and host the generated Foundation 06a35 mission. Confirm quiet CAP and no more than two combat flights.
2. Generate game sensor reports in distinct regions. Compare Intelligence and Enemy tabs as the report queues update. Confirm CAP remains while additional QRF requests appear, up to a total of four combat aircraft, budget and readiness permitting.
3. Observe aircraft and ground contacts from separate native sources. Ensure one sample does not immediately erase another recent report; wait for the short live contact window to expire.
4. Check a site with positively identified air defence. The existing ordinary ground response should hold, while recon and defensive activity remain available.
5. Check low-resource campaign behavior: threat-related fighter reserve spending remains paid and should not happen simply because treasury reserve stock exists.

Offline checks: runtime patch assembly and Lua syntax, reactive scheduler and fusion mock, procurement and reserve checks, prior intelligence persistence and UI tests, mission package hash.
