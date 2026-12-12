# Changelog

## 1.1.0 (2026-12-12)

The bar is now a movable list of everyone around you who can buff you, in the spirit of RestedXP's
Active Targets. It no longer only shows your target.

- One row per player: portrait, name, level and their buffs.
  - Click a buff icon to ask for it.
  - Click the name to ask for everything you are missing from them.
- Players come from:
  - your target (highlighted, always on top)
  - your group
  - the player under the mouse
  - friendly player nameplates
- Players out of sight stay for 2 minutes. You can set how long, and how many rows the bar shows.
- New options:
  - "List players nearby, not only my target"
  - "Hide the bar while nobody can buff me"
  - "Players out of sight stay for"
  - "Players on the bar at most"
  - The Options page warns when friendly player nameplates are off.
- New command `/askbuff clear` forgets the players on the bar.

**Update:** `/reload` is enough when 1.0.0 is already installed.

## 1.0.0 (2026-12-12)

First version.

- Request bar while you target a Paladin, Priest, Mage or Druid (Warlock and Shaman optional). It
  shows one icon per buff they could give you. Click whispers a request, Shift-click asks again,
  right-click opens that class's settings. "All" asks for several buffs in one whisper.
- "Ask for a buff" in the right-click menu of player portraits.
- Key binding "Ask target for a buff" and `/buffme`. A Paladin is asked for the first missing
  blessing, anyone else for all missing buffs.
- An automatic thank-you when an asked-for buff arrives from that player.
- Settings window with three pages:
  - Buffs: per class, per character, with priority order.
  - Messages: `{buff}`/`{name}` placeholders and a live example.
  - Options: bar, combat, own buffs, level check, cooldown, refresh threshold, size, position,
    minimap button.
- EllesmereUI look when EllesmereUI is installed.

**Install:** extract `AskBuff-1.0.0-forever.zip` into `World of Warcraft\_forever_\Interface\AddOns\`,
then restart the game. `/reload` does not load a new addon.
