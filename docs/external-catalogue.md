# External DCS catalogue expansion

Imported 70 additional definition-path candidates from [Quaggles/dcs-lua-datamine](https://github.com/Quaggles/dcs-lua-datamine), tree `583a4df0a806220679a60a4d2b669e9f805cc8ee`. These are not confirmed warehouse IDs until DCS advertises them through Warehouse.getResourceMap and getItemCount. No automatic aircraft compatibility is inferred. All new stock begins at zero. Existing prices and SKUs remain unchanged; edition 8 defines provisional freight weights and prices. The live support mask excludes unavailable items.

Added 21 bombs, 29 missiles, 12 rockets, 5 torpedoes and 3 expendable take-off boosters. Total: 478 finite catalogue entries. Unpriced torpedo and booster resources are cleared by the same existing finite-stock policy as other expendables.

The external reference index records aircraft, stores, weapons, racks, gun ammunition and fuzes separately. Store CLSIDs and rack names are not interchangeable with warehouse resource IDs. The index is informational, not an automatic stock grant. The live WarehouseAudit.json is still necessary for exact reusable equipment IDs and installed mods.

The legacy inventory and existing edition-7 save keys are accepted with new entries initialised to zero. Runtime changes are packed into the prepared mission on the next normal host. Offline regression tests added/updated; native behaviour not verified.
