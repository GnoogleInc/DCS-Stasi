# Evidence procedure

Use one row in runs.csv per mission. For historical rows last_known_sim_s is the best available mission-end time, trace time or last heartbeat. It is not necessarily the instant of the native fault. A blank exception in a log summary can coexist with a process exit code recorded separately. Timestamps in the historical summaries are UTC. Diagnostic letters are not chronological release numbers.

1. Record the exact build name and SHA-256, commit, DCS version, terrain, host settings, hook set, fresh or restored state, role and intended single change. Name a baseline.
2. Keep raw files outside the checkout. Before launching another session, retain the host log, trace, process exit, frames and available crash archive. Do not publish pilots, tokens, profile paths, chat, memory dumps or raw snapshots.
3. Run `python tools/evidence.py /path/to/dcs.log` or supply a DCS crash ZIP. The parser recognises the observed English log format and AS25 recovery stream. It splits repeated mission loads, checks both checksum components and outputs counts. Review the mission name for private details. Record the process exit separately. Missing output or a truncated log is inconclusive.
4. Require mission-end and return-to-idle evidence for the normal mission-end classification. A log closed line, successful order, zero exit from a launcher, or surviving a time threshold alone is insufficient.
5. Commit a reviewed summary and one run row. Preserve negative results. Record another row for a repeat. Use the template below for the decision record.

## Run template

- Run ID, date UTC, commit, package and mission hashes
- Baseline, hypothesis and sole change
- Environment, profile changes, role, actions and timing
- Startup, heartbeat, first and second minute updates, checkpoint and flight events
- Last model time, wall time, exit code, module and offset, evidence hashes
- End state, missing evidence, conclusion and next discriminating check

## Reconstructing past diagnostics

A is the original 031x Shared Runtime mission. Each B–H patch in variants is relative to A, not cumulative. Extract l10n/DEFAULT/crossfire_script.lua from A to a temporary folder and apply the selected patch there with patch -p1. Compare the script SHA-256 to variants/hashes.json. MIZ hashes identify the actual historical archives and may differ after recompression. All seven patches were replayed successfully against A.

| Variant | Changes relative to its immediate parent |
|---|---|
| B from A | Initial placement only. Existing model checks remain. |
| C from B | Recurring theatre callback. |
| D from B | Fewer trace file writes. |
| E from C | Automatic recovery journal disabled. |
| F from C | Extra checkpoint markers. |
| G from E | Theatre clock starts 7.5 seconds later. |
| H from E | Fewer trace file writes. |

D, F, G and H have no confirmed live outcome in the reviewed material.
