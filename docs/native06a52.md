# Foundation 06a52 — Red aircraft ground departures

New release, new campaign. Prior checkpoints are not migrated.

- Red native aircraft start at a suitable, clear hot parking stand or a clear
  runway. The dispatcher no longer creates a replacement above the airfield.
  A field with no available ground start waits.
- A native registration is serialized per airfield. Native aircraft stock is
  temporarily credited only for a campaign-owned Red airframe, then cleaned
  up after the registration result. The campaign inventory remains authoritative.
- Parking registration that is conclusively absent may retry from the runway
  with the same paid request. An absent runway registration pauses the airframe
  for five minutes; ambiguous results remain held for safety. The paid request
  is not refunded after an unsuccessful attempt.
- Existing supported paid combat presets receive full native gun ammunition
  where the game aircraft has a gun. The opening and later campaign stages
  more often prefer the existing upgraded MiG-21 game preset if affordable.
  Existing native store and pylon combinations are unchanged; the profile
  catalogue is not claimed to cover all possible game loadouts.
- Aircraft and helicopter AI retain Excellent skill. Civilian settings are unchanged.

## Live verification

The earlier ground-registration failures were observed in DCS, but the
warehouse explanation is a hypothesis, not a confirmed native diagnosis.
Host the newly prepared mission, check the Red BEFORE/AFTER addGroup, native
flight verified and airborne/takeoff entries, and observe taxis and departures
from several airfields. Confirm that the paid missile/bomb counts match the
native readback and that the runway remains clear of other aircraft.
If native registration fails, the logs should distinguish authorization,
parking absence, runway absence, and uncertain verification. The simulator
is not available in the development environment.
