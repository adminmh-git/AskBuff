# Ask Buff

A WoW: Forever addon for asking other players for buffs. A small movable bar (in the spirit of
RestedXP's Active Targets) lists the Paladins, Priests, Mages and Druids around you, each with the
buffs they could give you that you don't have yet. Click a buff, and the addon whispers them a
polite request.

## What it does

- **The bar.** A movable window with one row per player who can buff you: portrait, name,
  level, and their buffs.
  - Only players in sight: your target, group members in range, and every friendly player
    nameplate on screen (the game's nameplate range).
  - Sorted by the rank you would get: the players who give you the highest rank stand on top, then
    higher level. Your target's row is highlighted. The small number on an icon is that rank. It
    depends on their level and on yours: you can receive a rank from its level - 10 on.
  - A player who goes out of sight leaves the bar at once. The option "Keep players out of sight
    for" can keep them a few minutes, faded.
  - Click a buff icon: whisper them for that buff.
  - Click the name: ask for everything you are missing from them, in one whisper. A Paladin is
    asked for the first blessing only, because a Paladin keeps only one of their blessings on you.
  - Shift-click: ask again during the cooldown.
  - A click also targets that player, so you can buff them back. In combat the game doesn't let
    addons change your target, so a click there only whispers.
  - Buffs you already have are dimmed, with a check mark and the time left. Framed icons show what a
    click on the name asks for.
  - The bar hides when nobody around can buff you, and in combat.
- **Class detection.**
  - Paladin: Wisdom, Might, Kings, Salvation.
  - Priest: Fortitude, Divine Spirit, Shadow Protection.
  - Mage: Arcane Intellect.
  - Druid: Mark of the Wild, Thorns.
  - Optional: Warlock (Unending Breath) and Shaman (Water Breathing, Water Walking).
  - Buffs are left out if the target is too low to know them, or if you can cast them yourself.
- **Right-click menu (extra).** "Ask for a buff" on a player's portrait (target, party, raid,
  focus) lists every buff that player could give you.
- **Key binding and macro.** *Ask target for a buff* (Keybindings > AddOns > Ask Buff), or `/buffme`.
  A Paladin is asked for the first blessing you are missing. Everyone else is asked for all of
  them in one whisper.
- **Thank-you.** When a buff you asked for arrives, the addon whispers your thank-you text. It
  sends this only to the player you asked, and only within 3 minutes of asking.
- **Settings window** (`/askbuff`, the minimap button, or the cog on the bar):
  - Buffs: per class, which buffs to ask for and in which order. Saved per character, so your
    Mage asks for Wisdom and your Warrior for Might.
  - Messages: the request and thank-you texts, with `{buff}` and `{name}` placeholders and a live
    example.
  - Options:
    - bar on/off
    - players nearby or only your target
    - only players you are missing a buff from
    - hide the bar while nobody can buff you
    - keep players out of sight for a while (off)
    - players on the bar at most (6)
    - clicking also targets the player
    - hide in combat
    - skip your own buffs
    - level check
    - cooldown per player (60 s)
    - "counts as missing below" (3 min)
    - bar size
    - move/lock the bar
    - minimap button
- **EllesmereUI.** When EllesmereUI is installed, the bar and the window take on its look (theme,
  accent colour, font). Without EllesmereUI, they use the Blizzard look.

## Commands

| Command | |
|---|---|
| `/askbuff` | settings window |
| `/buffme` | ask your target (same as the key binding) |
| `/askbuff bar` | request bar on / off |
| `/askbuff move` | show the bar to drag it |
| `/askbuff clear` | forget the players on the bar |
| `/askbuff minimap` | minimap button on / off |
| `/askbuff reset` | texts and options back to default (buff choices stay) |

## Notes

- Players nearby are found through friendly player nameplates. If those are switched off in the
  game, the bar only finds your target and group members in range. The Options page warns you when
  that is the case.
- WoW: Forever hides your buffs from addons in combat. That is why the bar hides in combat by
  default.
- Whispers can't be sent during a chat lockdown (some combat and instance situations). The addon
  then tells you and sends nothing.
- Buff detection uses spell IDs, so every rank and the group version count, whoever cast them. The
  spell lists come from the Forever buff families in EllesmereUI.

## Install

Extract `AskBuff-<version>-forever.zip` into `World of Warcraft\_forever_\Interface\AddOns\`.
Then restart the game: a new addon only shows up after a full client restart.

## Development

```
pip install lupa luaparser
python -I tests/test.py      # syntax check + WoW API mock, plain / EllesmereUI early / late
python -I install.py         # zip to dist/ and install into the AddOns folder
python -I install.py --release
```
