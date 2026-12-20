# Foundation 06a77 — deploy-zone replacement and outline fixes

- Deploy-zone purchases now use a multi-tick native transaction. Verify original members, wait for their native retirement, create the replacement, then wait for positive member verification before acknowledging the order and saving new paid equipment. The original ledger is protected from false combat losses during this process. If creation fails, wait for removal of partial objects and restore the original group, retrying as needed. No supply charge on a rejected transaction. A brief live absence during replacement is expected; checkpointed original equipment is retained while recovery is pending.
- Accept stale non-existent native group/unit handles when spawning; actual existing objects are still rejected.
- The polygon now uses the convex outer hull of all numbered marker positions rather than connecting corners in numbering order. Crossing marker order or adding an out-of-order fourth marker will not produce crossed edges; interior markers do not affect the outline. Collinear/duplicate or insufficient points still cannot define a valid zone. Draw edges with fresh markup IDs and retry removal of retired edges, avoiding reuse while DCS is processing old drawings.
- Mock tests cover delayed native destruction, delayed registration, rollback, independent groups, clean polygon ordering and stale markup ID cleanup. The reported live failure is not independently reproduced; live DCS testing remains outstanding.

New Foundation releases start a new campaign.
