# Stasi next — implementation foundation

Syria only. Existing 06a30 launcher and release remain unchanged.
This is an isolated implementation increment, not a playable release.

Build on Windows with Visual Studio C++ tools and CMake:

    cmake -S next -B out/stasi-next
    cmake --build out/stasi-next --config Release
    ctest --test-dir out/stasi-next -C Release --output-on-failure
    out\stasi-next\Release\StasiGuard.exe --probe

On Linux use the same CMake commands and run out/stasi-next/StasiGuard --probe.
Pass an explicit campaign/log path to measure its volume. The probe reports
Windows power, charge, physical memory, system commit and free disk.
Unknown readings remain unknown. Exit code zero means probe execution, not
a launch permit. The probe never launches, attaches to or terminates DCS.
No verified CPU sensor provider is present; normal work cannot be enabled
from actual probe results. No permission IPC, process supervision, shutdown
or launcher integration exists yet. Do not rely on this for laptop safety.

The C++ policy is separate from OS acquisition and uses explicit monotonic
timestamps for deterministic offline tests. Missing required readings block
work immediately and sample gaps during a live session latch stop: conservative
initial choices. A sustained protect state requests stop because no verified
load-reduction command exists yet. Remaining N02A-H requirements include
verified sensor provider and profile, independent stop coordinator, process
identity, watchdogs, authenticated expiring permits, battery notifications,
checkpoint and shutdown, optional metrics, WHEA, and target measurement.
No public web listener or network access has been added.

## First implementation evidence

- CMake/GNU C++ 14.2 on Linux built both targets in Release mode; CTest passed (1/1 executable, 472 individual assertions). The four local source files matched fetched main by length and FNV-1a 64-bit fingerprint. The Linux probe correctly returned STARTUP_HOLD, unknown unsupported metrics and protection_operational=false.
- GitHub Actions run 49600986420 reported failure for both jobs; step lists were empty and log retrieval returned BlobNotFound. Windows compilation and target sensor acquisition remain unverified. Do not count CI as passing.
- The preserved 06a30 MIZ SHA-256 matched the recorded digest, its stored Lua CRC was valid, and the five differing source lines were restored. Re-fetched source equals archived Lua (0a7c50b0). Full release checker and prepared-runtime regression still pending.

Next: add verified sensor adapter and independent supervisor before enabling the new launcher; run full release checks.
Keep proven Lua and Python functions behind the integration boundary; no
second authoritative ledger. Commander is private authenticated LAN-only;
friends have no access. Bulk native tests follow offline validation.
