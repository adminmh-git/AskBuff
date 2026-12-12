# Ask Buff

A WoW: Forever addon for asking other players for buffs. Target a Paladin, Priest, Mage or Druid,
and a small bar shows the buffs they could give you that you don't have yet. Click one, and the
addon whispers them a polite request.

## What it does

- **Request bar.** Appears while you target a friendly player who can buff you, with one icon per
  buff on your list.
  - Click: whisper them for that buff.
  - Shift-click: ask again during the cooldown.
  - Right-click: open the settings for that class.
  - Buffs you already have are dimmed, with a check mark and the time left.
  - A frame marks the buff the key binding would ask for.
  - "All" asks for every missing buff in one whisper (not for Paladins: a Paladin keeps only one of
    their blessings on you).
- **Class detection.**
  - Paladin: Wisdom, Might, Kings, Salvation.
  - Priest: Fortitude, Divine Spirit, Shadow Protection.
  - Mage: Arcane Intellect.
  - Druid: Mark of the Wild, Thorns.
  - Optional: Warlock (Unending Breath) and Shaman (Water Breathing, Water Walking).
  - Buffs are left out if the target is too low to know them, or if you can cast them yourself.
- **Right-click menu.** "Ask for a buff" on a player's portrait (target, party, raid, focus) lists
  every buff that player could give you.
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
    - only when a buff is missing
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
| `/askbuff minimap` | minimap button on / off |
| `/askbuff reset` | texts and options back to default (buff choices stay) |

## Notes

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
