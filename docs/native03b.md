# Foundation 03b — native DCS dynamic slots

Rayak uses the DCS native dynamic slot menu. Select Blue, Rayak, an owned aircraft and hot/cold start. No fixed client or custom aircraft creation. Opening native warehouse stock is 4 Su-25T, 4 A-10A, 2 AH-64D_BLK_II and 1 C-130J-30; other aircraft at Rayak have zero initial stock. Existing ammunition is retained as a provisional baseline; native fuel is unlimited.

The legacy fleet used native menu availability with a separate campaign ownership ledger, and used scripted parked displays. This increment restores the native slot mechanism only. Do not reintroduce artificial 16-aircraft menu counts, scripted destruction, or parking proxies until the native behaviour is confirmed. DCS may handle its native stock differently on slot entry/release depending on version; verify by checking F10 > Stasi | Native fleet stock and [STASI-03b] log lines. The opening stock is not a claim that all modules are installed or that native limits are enforced correctly.

Host the new release using the ordinary Start Stasi.cmd. Join a cold and hot aircraft, leave/rejoin, have a second pilot join, and verify remaining stock and crash-free behaviour. Check what happens after a confirmed loss. No persistence, campaign serial handoff or AI disconnect recovery is provided in this increment. 02, 02c and 03a remain separate rollback releases.
