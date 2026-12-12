-- Ask Buff - the buffs it can ask for.
--
-- ids = every spell that gives the buff (all ranks, the group version, other copies), so a buff
-- counts as "already up" whoever cast it. The lists are the WoW Forever (client 1.60.1) buff
-- families EllesmereUI ships (EllesmereUI.FOREVER_BUFF_FAMILIES); the three utility buffs at the
-- end are single-rank Classic spells.
-- spell  = rank 1: its name and icon are read from the client, name/icon here are fallbacks.
-- level  = level the caster learns rank 1 (a caster below it cannot have the buff). A player can
--          receive rank 1 from level - 10 on.
-- ranks  = the level each rank is learned at (Classic values; WoW Forever's spell data matches them
--          for the blessings). A rank can be put on you from its level - 10 on.
-- perCaster = one buff of this kind per caster (Paladin blessings): ask for one at a time.
-- talent = a talent spell, so not every player of the class has it.
-- serves = who it is useful for: "mana" (mana users) or "physical"; nil = everyone.
-- off    = not asked for by default (switch it on in the settings).
local _, ns = ...

ns.BUFFS = {
  wisdom = { class = "PALADIN", spell = 19742, level = 14, ranks = { 14, 24, 34, 44, 54, 60 }, perCaster = true, serves = "mana",
    name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom",
    ids = { 19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918 } },
  might = { class = "PALADIN", spell = 19740, level = 4, ranks = { 4, 12, 22, 32, 42, 52, 60 }, perCaster = true, serves = "physical",
    name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice",
    ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 } },
  kings = { class = "PALADIN", spell = 20217, level = 20, ranks = { 20 }, perCaster = true,
    name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_MageArmor",
    ids = { 20217, 1213408, 25898 } },
  salvation = { class = "PALADIN", spell = 1038, level = 26, ranks = { 26 }, perCaster = true, off = true,
    name = "Blessing of Salvation", icon = "Interface\\Icons\\Spell_Holy_SealOfSalvation",
    ids = { 1038, 1912, 25895 } },

  fort = { class = "PRIEST", spell = 1243, level = 1, ranks = { 1, 12, 24, 36, 48, 60 },
    name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude",
    ids = { 1243, 1244, 1245, 2791, 10937, 10938, 10939, 10940, 13864, 23947, 23948, 21562, 21564, 450086 } },
  spirit = { class = "PRIEST", spell = 14752, level = 30, ranks = { 30, 40, 50, 60 }, talent = true, serves = "mana",
    name = "Divine Spirit", icon = "Interface\\Icons\\Spell_Holy_DivineSpirit",
    ids = { 14752, 14818, 14819, 16875, 27841, 27681 } },
  shadowprot = { class = "PRIEST", spell = 976, level = 30, ranks = { 30, 42, 56 }, off = true,
    name = "Shadow Protection", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow",
    ids = { 976, 10957, 10958, 27683 } },

  ai = { class = "MAGE", spell = 1459, level = 1, ranks = { 1, 14, 28, 42, 56 }, serves = "mana",
    name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry",
    ids = { 1459, 1460, 1461, 10156, 10157, 13326, 16876, 364161, 23028 } },

  mark = { class = "DRUID", spell = 1126, level = 1, ranks = { 1, 10, 20, 30, 40, 50, 60 },
    name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration",
    ids = { 1126, 5232, 5234, 5286, 5287, 6756, 8907, 8908, 9884, 9885, 16878, 24752,
            364163, 1291335, 1310503, 21849, 21850 } },
  thorns = { class = "DRUID", spell = 467, level = 6, ranks = { 6, 14, 24, 34, 44, 54 }, off = true,
    name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns",
    ids = { 467, 782, 1075, 8914, 9756, 9910 } },

  breath = { class = "WARLOCK", spell = 5697, level = 16, ranks = { 16 }, off = true,
    name = "Unending Breath", icon = "Interface\\Icons\\Spell_Shadow_DemonBreath",
    ids = { 5697 } },

  waterbreathing = { class = "SHAMAN", spell = 131, level = 22, ranks = { 22 }, off = true,
    name = "Water Breathing", icon = "Interface\\Icons\\Spell_Shadow_DemonBreath",
    ids = { 131 } },
  waterwalking = { class = "SHAMAN", spell = 546, level = 28, ranks = { 28 }, off = true,
    name = "Water Walking", icon = "Interface\\Icons\\Spell_Frost_WindWalkOn",
    ids = { 546 } },
}

-- Classes that can buff others, in the order the settings list them, with their buffs in the
-- default priority order (the first missing one is what the hotkey asks a Paladin for).
ns.CLASS_ORDER = { "PALADIN", "PRIEST", "MAGE", "DRUID", "WARLOCK", "SHAMAN" }
ns.CLASS_BUFFS = {
  PALADIN = { "wisdom", "might", "kings", "salvation" },
  PRIEST = { "fort", "spirit", "shadowprot" },
  MAGE = { "ai" },
  DRUID = { "mark", "thorns" },
  WARLOCK = { "breath" },
  SHAMAN = { "waterbreathing", "waterwalking" },
}
ns.CLASS_ICON = {
  PALADIN = "Interface\\Icons\\ClassIcon_Paladin", PRIEST = "Interface\\Icons\\ClassIcon_Priest",
  MAGE = "Interface\\Icons\\ClassIcon_Mage", DRUID = "Interface\\Icons\\ClassIcon_Druid",
  WARLOCK = "Interface\\Icons\\ClassIcon_Warlock", SHAMAN = "Interface\\Icons\\ClassIcon_Shaman",
}

-- Who a "mana" / "physical" buff serves (every class with a mana bar takes Intellect and Spirit).
ns.MANA_USERS = { DRUID = true, HUNTER = true, MAGE = true, PALADIN = true, PRIEST = true, SHAMAN = true, WARLOCK = true }
ns.PHYSICAL = { WARRIOR = true, ROGUE = true, HUNTER = true, PALADIN = true, SHAMAN = true, DRUID = true }
-- Which blessing a class wants first: casters and healers Wisdom, the rest Might.
ns.MIGHT_FIRST = { WARRIOR = true, ROGUE = true, HUNTER = true }

-- spell id -> buff key, for the aura scan
ns.BY_ID = {}
for key, b in pairs(ns.BUFFS) do
  b.key = key
  for _, id in ipairs(b.ids) do ns.BY_ID[id] = key end
end
