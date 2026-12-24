# Foundation 06a85 · Red flight routing

Run `Start Stasi.cmd` and host the indicated Syria mission. This build starts a fresh campaign. Previous saves remain in their version folders.

## What changed

Red plans both legs from the assigned parking stand or runway before spawning. A patrol reassigned to QRF or a new survey starts its route at its live position. Delivery helicopters keep their timed landing at the destination. Escort fighters follow the lead through DCS.

The planner checks recent game reports, keeping the existing exceptions for assigned radar suppression and investigation. Reports expire after five minutes. Clear legs use a straight path. Blocked legs use an A* search around the observed circles. If a ridge raises the required altitude, the planner compares two additional paths against the distance and climb cost. Priority QRF gives more weight to time spent travelling. A blocked mission waits for a feasible route.

Cruise points use sampled terrain, role presets and aircraft limits. Longer legs include climb and arrival points. The native takeoff, work and landing tasks remain attached to their intended points. Changes to intelligence trigger a review of the remaining route. A diversion keeps the original job when possible.

Recovery normally favours home. If the approach is blocked or fuel is low, Red compares routed distances to up to six nearby open Red airfields. When every candidate is blocked, a fuel emergency or loss of home allows a last-resort approach through reported zones. Otherwise the current assignment stays in place.

In Commander with fog off, the Enemy page shows the full planned distance, waypoint count and direct or detour status. Escort figures describe the lead route. These are planning figures, not distance remaining or actual fuel consumption.

## Live checks

1. Compare a long flight over flat ground with a flight crossing high terrain. Check the route in Commander and the aircraft's actual climb and descent.
2. Observe a new report on the route and another off the route. Check that the first triggers a diversion or return and the second leaves the task alone.
3. Watch a helicopter deliver once, then return. Check an airborne patrol retask and recovery following an airbase closure.

Offline checks use synthetic terrain and simulated DCS calls. Sampling can miss narrow terrain features. DCS controls turn execution, runway choice, formation spacing and final approach. Player-drawn routes and civilian traffic are unchanged.
