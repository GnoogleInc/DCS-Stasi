# Foundation 06a64 — varied Red site difficulty

Small opening hostile sites use a stable hash of their site ID to select a
game difficulty label. The current Syria catalogue has 6 Light, 12 Moderate,
11 Heavy and 7 Fortified smaller hostile sites. This is a deterministic
approximation of the 20/40/30/10 percent distribution, not a new random roll
on rehost or a change to ground infantry and vehicle counts.

The light preset has one game air-defence package; moderate uses two, heavy
three, and fortified four. All use the current older-generation opening
models, with the existing timed modernization to newer game models. Existing
dedicated SAM and airbase presets are unchanged. Losses and purchases use the
site-specific opening slot count; the native and host rosters share generated
model IDs and cohort thresholds. Commander shows the preset difficulty in the
development map when fog is disabled.

A native game group containing a surviving radar-equipped model is eligible
for loading irrespective of distance, and ordinary groups still load and
retire by proximity. The fixed ground garrison group count cap is removed.
This keeps grouped components together, so a large number of native ground
units may now stay active. The existing native mutation pacing and battery
protection are retained. Modernisation may briefly unload a distant group.
Radar groups with no remaining sensors can resume ordinary streaming.
This uses native DCS detection, not invented observations, and does not
script incoming weapon destruction.

Aircraft sortie caps and AWACS are not changed in this release. Native
radar sharing, weapon interception, placement and host performance require
live DCS testing. Fresh campaign only.
