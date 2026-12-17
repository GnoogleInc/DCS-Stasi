# Foundation 06a68 — loadout enforcement and game site streaming

* The game checks newly loaded weapons against spendable faction funds before
  creating an accounting charge. Local uncheckpointed charges are subtracted
  from the last host budget, and the host accounts for pending map purchases.
  The multiplayer hook queries currently rejected pilots and moves them to
  spectators, with an explanation. Players may reconnect to a cheaper slot.
* Distant tactical radar-equipped vehicles no longer keep entire garrisons
  persistent. Dedicated search/early-warning sensors stay available. Other
  game objects stream in tiers with a distance buffer on retirement; nearby
  support and infantry are distinct from the outer defence envelope.
* Native stage transitions retire the old verified group and rebuild only the
  eligible surviving slots. Destruction for streaming is not a combat loss.
  Surviving units may be recreated and their individual native damage/ammo
  states are not yet preserved. A streamed defender still blocks capture.
* The streaming distances are game performance settings, not a real-world
  weapon range table. Live DCS slot ejection and tier transitions need testing.
