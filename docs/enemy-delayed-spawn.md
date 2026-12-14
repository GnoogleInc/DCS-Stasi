# Red native launch verification

The supplied Commander snapshot showed 20 held aircraft across all three native
roles, 24 issued missiles and zero confirmed losses. It did not contain the
native error log. Previous launch code synchronously accessed controllers and
ammo immediately after addGroup, contrary to the DCS API guidance:
https://wiki.hoggitworld.com/view/DCS_func_addGroup

Fighter, UAV and transport creation now shares a delayed registration lifecycle.
Pending launches reserve role capacity, prevent duplicate spawns, and are not
published as active or terminal until verified. After 10 seconds, verify native
identity, controller and stores on subsequent safe ticks, with a 40-second
deadline. The route already carries ROE tasks. Gun shells do not count as
missiles or other stores; this avoids rejecting built-in gun ammunition.
After timeout, log precise failure, clean up only verified native identities,
hold the frame and pause that model's launch attempts for 10 minutes.
Existing terminal held entries are unchanged; no refund or duplicate frame.
No native DCS run was performed. Rehost and inspect Red BEFORE/AFTER addGroup,
Red native flight verified and Red airframe held lines if problems persist.
