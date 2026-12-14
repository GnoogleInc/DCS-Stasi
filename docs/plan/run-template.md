# Run record · replace with run ID

Copy this form for a significant experiment. Use one row in [run history](../../records/runs.csv) per actual session. Do not commit raw logs. An unobserved value stays unknown.

- Date and start time UTC, observer, evidence level
- Build, Git revision, exact MIZ name and SHA-256
- Control build, hypothesis, sole intended change
- DCS version, map, local host profile, relevant hooks, participant count
- Fresh or restored campaign, schema, starting revision, starting conditions
- Test IDs, actual sequence, time scale, pauses and window focus
- Last observed model time, elapsed wall time, normal end marker, idle marker
- Process outcome, exception or exit code if known, last complete operation
- Evidence file hashes, private retention location identifier, missing evidence

| Test ID | Expected | Observed | Result | Evidence reference |
|---|---|---|---|---|
| Fill in | | | NOT RUN | |

| Checkpoint | Active seconds | Revision | Available / total | Cash / reserved / defeat | Order or manifest state |
|---|---|---|---|---|---|
| Before | | | | | |
| After | | | | | |
| Restored if relevant | | | | | |

## Decision

State what the evidence establishes, what remains uncertain, whether to keep or roll back this candidate and the next single comparison. Include any unexpected finding even if the main case passed.
