# Release, regression and evidence procedure

[Plan index](README.md) · [Live cards](live.md) · [Existing evidence procedure](../../records/README.md)

## Mandatory save rule

Every update increments the release and starts a new campaign. Do not maintain backward save migration, old release log compatibility or cross-release import. Preserve old files on disk; only current-release saves can be restored.

## Development loop

1. Read the latest decision register and the last matching run. Identify the single question the next build should answer. Name the control and what remains intentionally unchanged.
2. Create a focused change. Keep gameplay, timing, logging and packaging changes separate where possible. If several files must change together, name the reason and expected member differences.
3. Add the smallest fixture that would fail on the previous behaviour. Run the relevant suite and record environment, skips and actual output. Review the embedded mission, including anything left behind by the generator.
4. Publish a uniquely named MIZ in releases, record its SHA-256, preserve the comparison build and change the root README test instructions. A documentation-only update does not need another MIZ.
5. Push source, tests, package and notes together. Check that the file on main matches the tested bytes. Avoid committing a private save, pilot name, credential, crash dump or machine-specific profile.
6. Tell the host in chat which file to open after pulling, how to host, the exact actions, expected output, approximate time, known limitations and what to send back. No local build required.
7. Record the reply with its confidence level. For a verified run retain a reviewed summary and evidence fingerprints. If a build is inferred from chat, label it. Correct earlier interpretations through an explicit later note.

## Developer checks

From the repository root on a development machine with the documented dependencies:

```sh
python -B tools/session.py
python -B tests/foundation.py
python -B tests/session.py
python -B tests/evidence.py
python -B tools/plan_check.py
python -B tools/check_release.py
```

The session builder also regenerates 01a in dist. Check both outputs against releases/SHA256SUMS. For legacy packaging changes separately run the parity and regression command in the [root README](../../README.md). Never make a DCS host run these to pull a published mission. A skipped dependency must be stated. The plan checker validates documentation references only.

## Evidence hierarchy

| Label | Meaning | Does not establish |
|---|---|---|
| Planned | A specified check exists | That the feature exists |
| Offline verified | A particular fixture or package check passed | Native DCS or hosted behaviour |
| Host reported | A person described a result | Exact duration, role, build or clean exit unless explicitly supplied |
| Log verified | Mission identity and required markers were checked | Unobserved UI, player behaviour or successful long-term stability |
| Repeated live | Multiple matched runs meet the stated criteria | Universal stability on other profiles or future DCS versions |

For a normal logged end require the mission-end event and return to idle. Record missing evidence separately. A verified save, a heartbeat, a log closing, reaching ten minutes or a launcher exiting successfully is insufficient alone. A crash after the target action is still a failed session.

## Minimum regression selection

| Change | Always repeat | Additional proof |
|---|---|---|
| Documentation only | Plan checker and local link review | Decisions agree with the newest owner guidance |
| Mission packaging or startup | BUILD, BASE and first seat cycle | Compare unpacked members and version banner |
| Player events or display | SLOT, LIFE, RAMP and CRASH | One guest transfer and a focus comparison |
| Save format or time | SAVE and TIME | Older compatible backup plus interrupted operation |
| Service or inventory | CREW, STOCK and CARGO where supported | Confirmed native before and after counts |
| Host or viewer | WEB and ORDER | Two tabs, direct viewer denial and stale page |
| Supplier and treasury | ORDER, SHIP and ECON | One partial delivery and a restart at an uncertain boundary |
| World activity | MAP, GROUND, MOVE, WAR and PERF | Late join and matched density comparison |
| Campaign release | Applicable PLAY and LONG plus prior failed cases | Fresh campaign and continued save on the same candidate |

## Triage and release decisions

**Stop distribution of a candidate** for an unexplained process exit, corrupted or overwritten save, duplicated permanent asset, uncontrolled balance change or write access granted to a viewer. Keep the last usable control available. Preserve reproduction inputs before another experiment.

**Hold the affected feature** for a blocked seat, unusable supplier, missing service, unbounded queue or unrecoverable pending state. Continue unrelated offline work. **Track separately** wording, layout and cosmetic issues that do not affect actual counts, visibility permissions or controls.

A proposed stability gate is three matched normal ten-minute runs including a focus change for a new native interaction, followed by an extended candidate run before integration. Historical 01a feedback does not satisfy that gate automatically. Where no guest is available, label the multiplayer case outstanding. The host may choose to test the next isolated experiment without declaring the prior one stable.

## Failure comparison matrix

| Observation | First comparison | Avoid concluding |
|---|---|---|
| Abrupt close during Rayak entry | Same client definition without the roster adapter, then observer baseline | Every seat failure is the same as a timer failure |
| Silent exit around 126–135 seconds | Same role, display count, tracing and window focus. Change one scheduled component. | The last printed line caused the fault |
| Failure during a save or near 255 seconds | Same physical activity with a bounded fixture and a checkpoint-disabled control | The last named airport is faulty |
| Failure after Alt+Tab | Same mission and role held continuously in focus | Returning focus is necessary for every crash |
| Failure after ordering | Separate order acceptance, physical dispatch and save into independent comparisons | The order button itself damaged memory |
| Good save followed by a crash | Verify checkpoint integrity and session outcome separately | A save certifies a normal mission exit |

## Rollback

Stop the affected mission, preserve local data and record the failed hash. Select the previous known comparison MIZ. If persistent data exists, verify the reader supports that schema, otherwise use a separate copy of the matching backup. Never downgrade a save in place. Compare restored balance, defeat status, serials, outstanding orders and site ownership before allowing new mutations. Publish the rollback reason and the narrowest remaining test.

