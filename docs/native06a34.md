# Intelligence and native detection (06a34)

Commander → Intelligence separates the recent Red controller picture from verified campaign site reports and AI proposals. The live feed is sampled (up to 32 loaded observers per ten model seconds; 60-second contact memory; newest 100 displayed), not a census. Virtual/unloaded garrisons do not have native sensors. The game may expose differing data from different platforms, particularly player aircraft.

## DCS API findings

- [Eagle Dynamics detection documentation](https://www.digitalcombatsimulator.com/en/support/faq/1268/) documents `Controller.isTargetDetected`: detection, visibility, last detection model time, type and range knowledge, last position and velocity. It accepts optional sensor filters; with no filter it uses all modes.
- [Hoggit getDetectedTargets](https://wiki.hoggitworld.com/view/DCS_func_getDetectedTargets) describes the unit-controller list and its visibility, type and range flags. It is not a group-controller API. [isTargetDetected](https://wiki.hoggitworld.com/view/DCS_func_isTargetDetected) refines individual list entries.
- The supported mode enum contains visual, optics, radar, IRST, RWR and datalink. Aggregate observations do not identify which mode detected a contact; don't infer it from the platform.
- A detection with no visual contact can still have known range and position. Conversely, a bearing-only contact is not evidence of a precise point. Read the controller's last known position rather than the target object's true position; don't identify types if the controller does not know them. Unlocated or unidentified contacts may appear in the diagnostic list, but cannot produce a classified site report.
- `knowTarget` injects knowledge, so it is not used for observing. Global Red unit enumeration selects observers, not targets. Do not populate intel from a Blue object census.

Surface (ground/ship) native detections now use the same site accumulator as patrol/UAV observations. Source 000000000000 is a reserved saved-report identifier for the surface network, not an airframe. Positive reports inside a site's existing 6 km association radius are checkpointed; reports expire for planning after 30 minutes, independently of the 60-second live-contact memory. Counts are sampled observations, not proof that no other targets are present. The existing planning rules remain unchanged.

## Live verification

1. Start the launcher and host the generated 06a34 mission, then unpause and wait for admission. Open Intelligence and verify responding Red observers, even if no contacts.
2. Fly a Blue aircraft within detection of a loaded Red sensor in DCS. Compare the live row and its identification/range status against the in-game situation. A radar-only detection should be accepted without visual visibility if the native controller reports range and position.
3. Deploy a Blue air defence group within a campaign site and observe a Red patrol or surface sensor detecting it. Verify an identified, located detection is recorded as ground/air defence in the saved site report after checkpoint.
4. Move away / stop exposing the contact. Confirm the live row expires and the site report ages separately, without creating a false clear-site report. Rehost and confirm saved site reports persist but live observations do not.

Offline syntax and mock checks do not validate native DCS behavior. In particular, ground unit controller support, sensor coverage, and detection timestamp behavior require live confirmation.
