# Foundation 03c — opening fleet amendment

Adds four MiG-21Bis at Rayak, for 15 aircraft. Reviewed legacy src/mission/campaign/fleet.lua and src/Commander/CampaignDefaults.json: the native type is MiG-21Bis, and the older warehouse-backed dynamic-slot approach remains appropriate. No additional scripted spawns or slot mutations.

The release is derived from verified 03b SHA256. Only Rayak's MiG-21Bis initialAmount changed from zero to four; all other aircraft counts and other airports retained. Native observation script and mission dictionary updated. Recompressed members were decompressed and byte-compared; the mission geometry is unchanged. The separate Python builder produces equivalent members with potentially different ZIP compression. Native DCS behaviour and module availability require live confirmation.

Fixed a malformed Commander regex and accidental duplicate module body in the 03b update. 03c supports the new five-type status frames. No claim of live Windows or DCS verification. Launch normally using Start Stasi.cmd and host releases/DCS_Stasi_Foundation_03c.miz.
