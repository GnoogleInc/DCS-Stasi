# Crash investigation | 13 December 2026

## The last observed normal mission end

The log in dcs.log-20261213-034903.zip contains two missions. Classifying the entire archive as one failure would lose the most useful control. The 0.28b Auto mission started at 03:27:12 UTC. At 03:30:04.891 the journal completed. Dispatcher Stop at 03:30:28.392 was followed by mission end at model time 143.551 and ssIdle at 03:30:36.546. That process loaded 0.30 at 03:46:57 and later crashed. See [the two extracted sessions](../records/028b-to-030.json).

The 0.28b payload was reconstructed from 825 numbered parts. The encoded 593,512 bytes matched both checksum components (30761, 23088). Decoding gave 201 zones, 49 warehouses, 11 fleet records, $250,000 and zero orders at model second 64. There were two minute log messages. No evidence here proves player checkout, delivery, a restored save, or a longer soak. Matching the historical package uses the logged mission name. The log contains no complete MIZ digest.

Six later runs in [the additional session summaries](../records/other-runs.json) also completed an integrity-checked journal. These include 0.30b, 0.31g, three 0.31i sessions and one 0.31k run, with 0.28b counted separately. The first two and 0.31k later had access violations. The three 0.31i logs end without affirmative shutdown evidence. A complete journal is one milestone, not a successful session.

## Changes actually observed

| Transition | Direct comparison | Consequence for testing |
|---|---|---|
| 0.28b to 0.29 | Identical mission, warehouses, modified MIST and minute function body. Parked aircraft change from static objects to uncontrolled native groups. Income and other Lua also change. | Test initial group creation independently. 0.29 has no verified live outcome here. |
| 0.29 to 0.30 | Those four inputs remain identical. Stand spacing, candidate ranking, aircraft dimensions, bridge payload and health reporting change. | Earliest later failure observed is 0.30, not proof of first bad commit. Compare slot entry separately from spectator runs. |
| 0.30 to 0.30b | Same campaign script and warehouses, different mission member. Both crashes follow the Rayak player-slot check at the same DCS.exe offset. | Separate this failure signature from the 135 s failure. |
| 0.31i to 0.31k | Same mission and warehouse hashes. 0.31k introduced extensive trace wrapping and a different MIST file. | An early exit can predate the trace system. Logging volume can still change failure timing. |
| 0.31x | Changed mission, warehouse and MIST files, direct disk bridge, streaming, delayed checkpoint and nested trace wrappers. | A direct rollback changes too many variables. Compare by subsystem. |

[Inventory](inventory.json) contains SHA-256 hashes from the archived builds. 0.30b, 0.31i and 0.31k comparisons use additional historical packages sampled during the investigation. See [sample fingerprints](sampled.json). The older run used a different host hook environment, including gRPC and SRS. Clock rates and user activity differed. No single difference proves causality.

## What the failures establish

- The two 0.30 family dumps report DCS.exe + 0x7eea1d. The later 0.31g crash is in dx11backend.dll. Three 0.31k dumps report lua.dll + 0x1c6c. Keep separate signatures until evidence links them.
- Original 031x stopped at 126.100 s after both getParking calls returned. B retained startup groups and removed subsequent reserve placement. Both B traces end at 135.100 s, with no orders. The focus-monitored B run was continuously foreground for about 138 seconds. Repeated parking, purchases and returning from another window were unnecessary for that symptom.
- C ran beyond 135 s. A C-130 was created at 13:07:37.277. The checkpoint began at 13:07:47.266. The dump started 107 ms later. The recovery trace contains 44 completed named airbase reads through Konya and no journal completion. The dump records an invalid read at address 0x20 in lua.dll + 0x120ba. This does not identify the faulting Lua line or implicate Konya.
- E inherited the recurring timer and disabled the journal. It still exited with 0xC0000374 at 135.100 s. The last marker was entry to the minute function, before the first zone marker. The supplier was airborne. E never reached the later checkpoint window. C therefore never established a timer fix.
- Windows heap corruption status identifies detection, not the instruction that damaged memory. No matching native dump was supplied for these silent exits. The last emitted marker is only a time boundary.

## Next comparison

Keep the old and new tracks separate. First establish that Foundation 01 can repeatedly survive the original time windows on the same machine. For the legacy investigation, match the same server conditions and compare E with initial display groups completely omitted, then static-only displays, then uncontrolled displays. Preserve the same bridge, clock and logging. Test no-order spectator, slot entry, and delivery cases separately. Use G and H only for the independent timing and trace-volume questions. Never call an early exit without a dump a pass.
