# Changelog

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
