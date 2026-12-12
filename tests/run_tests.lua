-- Ask Buff scenarios. Run by test.py after mock.lua (+ fake_eui.lua) and the addon files.
-- EUI = nil (plain Blizzard look), "early" (skinner before login) or "late" (after the windows).
local ns = ADDON_NS
local failed, passed = 0, 0
local function check(cond, label)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. label) end
end
local function has(s, pattern) return type(s) == "string" and s:find(pattern, 1, true) ~= nil end
local function sentCount() return #MOCK.sent end

-- made-up players
local ME = { name = "Tilly", surname = "Brook", class = "MAGE", level = 40 }
local PALA = { name = "Bren", surname = "Harrow", class = "PALADIN", level = 60 }
local PALA2 = { name = "Cora", surname = "Finch", class = "PALADIN", level = 50 }
local PRIEST = { name = "Aldric", surname = "Stone", class = "PRIEST", level = 60 }
local DRUID = { name = "Fenn", surname = "Moss", class = "DRUID", level = 40 }
local MAGE = { name = "Mira", surname = "Vale", class = "MAGE", level = 60 }
local LOWPALA = { name = "Pip", surname = "Ashdown", class = "PALADIN", level = 10 }
local ENEMY = { name = "Ser", surname = "Holt", class = "PALADIN", level = 60, faction = "Alliance" }
local NPC = { name = "Guard", class = "PALADIN", level = 60, npc = true }
local WARRIOR = { name = "Rook", surname = "Dale", class = "WARRIOR", level = 60 }
MOCK.units.player = ME
MOCK.known[1459] = true -- Tilly knows Arcane Intellect

local bar = ns.Bar
local function shown() return AskBuffBar ~= nil and AskBuffBar:IsShown() end
local function visibleRows()
  local out = {}
  for _, r in ipairs(bar.rows) do if r:IsShown() then out[#out + 1] = r end end
  return out
end
local function rowOf(first)
  for _, r in ipairs(visibleRows()) do if r.data.info.first == first then return r end end
end
local function iconOf(r, key)
  for _, b in ipairs(r and r.icons or {}) do if b:IsShown() and b.entry.key == key then return b end end
end
local function iconKeys(r)
  local out = {}
  for _, b in ipairs(r and r.icons or {}) do if b:IsShown() then out[#out + 1] = b.entry.key end end
  return table.concat(out, ",")
end
local function names()
  local out = {}
  for _, r in ipairs(visibleRows()) do out[#out + 1] = r.data.info.first end
  return table.concat(out, ",")
end

if EUI == "early" then MOCK.euiArrive() end
MOCK.login()

-- ------------------------------------------------ settings after login
check(AskBuffDB and AskBuffDB.askText == ns.DEFAULTS.askText, "account settings created")
check(AskBuffDB.scanNearby == true and AskBuffDB.maxRows == 6 and AskBuffDB.forgetMinutes == 0, "bar defaults")
check(AskBuffDB.version == 2, "settings version")
check(AskBuffCharDB and AskBuffCharDB.order.PALADIN[1] == "wisdom", "a Mage wants Wisdom first")
check(AskBuffCharDB.enabled.wisdom == true and AskBuffCharDB.enabled.might == false, "Mage: Wisdom on, Might off")
check(AskBuffCharDB.enabled.salvation == false and AskBuffCharDB.enabled.thorns == false, "opt-in buffs off")
check(AskBuffCharDB.enabled.spirit == true and AskBuffCharDB.enabled.fort == true, "Priest buffs on")
check(MOCK.icons.AskBuff and MOCK.icons.AskBuff.shown, "minimap button registered")
check(SlashCmdList.ASKBUFF and SlashCmdList.ASKBUFFME, "slash commands")
check(MOCK.menus.MENU_UNIT_TARGET and MOCK.menus.MENU_UNIT_PARTY, "unit menus hooked")

-- ------------------------------------------------ nobody around / wrong targets: no bar
check(not shown(), "no bar while nobody is around")
for _, u in ipairs({ ENEMY, NPC, WARRIOR }) do
  MOCK.setTarget(u)
  check(not shown(), "no bar for " .. u.name)
end
MOCK.setTarget(ME)
check(not shown(), "no bar for yourself")

-- ------------------------------------------------ target a Paladin: one row
MOCK.setTarget(PALA)
check(shown() and names() == "Bren", "one row for the targeted Paladin: " .. names())
local row = rowOf("Bren")
check(row and iconKeys(row) == "wisdom,kings", "Wisdom and Kings (Might is off): " .. iconKeys(row))
check(row and row.bg:IsShown(), "target row highlighted")
check(row and row.portrait.__portrait == "target", "portrait of the target")
check(has(row and row.sub:GetText(), "60") and has(row and row.sub:GetText(), "target"), "level and 'target' under the name")
check(iconOf(row, "wisdom").ring:IsShown() and not iconOf(row, "kings").ring:IsShown(), "Wisdom framed (one blessing per Paladin)")
check(MOCK.liveTickers() == 1, "bar ticker running")

iconOf(row, "wisdom"):Click("LeftButton")
local s = MOCK.lastSent()
check(s and s.type == "WHISPER" and s.target == "Bren Harrow", "whisper goes to First Last")
check(s and s.msg == "Hi Bren! Could I get Blessing of Wisdom, please? Thank you!", "request text: " .. tostring(s and s.msg))
check(has(MOCK.lastPrint(), "Asked") and has(MOCK.lastPrint(), "Blessing of Wisdom"), "chat confirmation")
row = rowOf("Bren")
check(iconOf(row, "wisdom").cd.__cd and iconOf(row, "wisdom").cd.__cd[2] == 60, "cooldown swipe on the icon")

local n = sentCount()
iconOf(row, "wisdom"):Click("LeftButton")
check(sentCount() == n and has(MOCK.lastPrint(), "You just asked"), "second click within the cooldown does nothing")
MOCK.shift = true
iconOf(row, "wisdom"):Click("LeftButton")
MOCK.shift = false
check(sentCount() == n + 1, "Shift-click asks again")

GameTooltip.__lines = nil
local kings = iconOf(row, "kings")
kings.__scripts.OnEnter(kings)
check(GameTooltip.__lines and has(GameTooltip.__lines[1], "Blessing of Kings"), "icon tooltip names the buff")
check(has(table.concat(GameTooltip.__lines, "\n"), "Could I get Blessing of Kings"), "icon tooltip shows the whisper")
row.__scripts.OnEnter(row)
check(has(table.concat(GameTooltip.__lines, "\n"), "Your target"), "row tooltip says where the player is")

-- ------------------------------------------------ the buff arrives: thank-you, row updates
MOCK.now = MOCK.now + 10
n = sentCount()
MOCK.setAuras({ { spellId = 25894, expirationTime = MOCK.now + 3600, sourceUnit = "target" } }) -- Greater Wisdom
MOCK.flush()
s = MOCK.lastSent()
check(sentCount() == n + 1 and s.msg == "Thanks for the Blessing of Wisdom, Bren!" and s.target == "Bren Harrow",
  "thank-you whisper: " .. tostring(s and s.msg))
row = rowOf("Bren")
check(row ~= nil, "row stays: Kings still missing")
check(iconOf(row, "wisdom").check:IsShown() and iconOf(row, "wisdom").icon.__desat, "Wisdom dimmed with a check")
check(iconOf(row, "wisdom").time:GetText() == "1h", "time left on Wisdom")
check(iconOf(row, "kings").ring:IsShown() and not iconOf(row, "wisdom").ring:IsShown(), "Kings framed now")

-- clicking the name asks for the framed buff
n = sentCount()
row:Click("LeftButton")
check(sentCount() == n + 1 and has(MOCK.lastSent().msg, "Blessing of Kings"), "name click asks for Kings")
SlashCmdList.ASKBUFFME("")
check(sentCount() == n + 1 and has(MOCK.lastPrint(), "You just asked"), "/buffme respects the cooldown")

-- Kings arrives from someone else: no thank-you to Bren, and Bren's row goes
MOCK.units.party1 = { name = "Other", surname = "Paladin", class = "PALADIN", level = 60 }
n = sentCount()
MOCK.now = MOCK.now + 5
MOCK.setAuras({
  { spellId = 25894, expirationTime = MOCK.now + 3590, sourceUnit = "target" },
  { spellId = 20217, expirationTime = MOCK.now + 3600, sourceUnit = "party1" },
})
MOCK.flush()
MOCK.units.party1 = nil
check(sentCount() == n, "no thank-you when someone else cast it")
check(not shown(), "bar hides: nothing missing")
check(MOCK.liveTickers() == 0, "ticker stopped with the bar")
AskBuff_AskTarget()
check(sentCount() == n and has(MOCK.lastPrint(), "already have everything"), "hotkey: nothing to ask")

AskBuffDB.onlyMissing = false
ns.Changed()
row = rowOf("Bren")
check(row and iconOf(row, "wisdom").check:IsShown() and iconOf(row, "kings").check:IsShown(), "only-missing off: row with all dimmed")
AskBuffDB.onlyMissing = true
ns.Changed()

MOCK.now = MOCK.now + 3600 - 120
ns.Changed()
row = rowOf("Bren")
check(row and iconOf(row, "wisdom") and iconOf(row, "wisdom").entry.state == "low", "Wisdom with 2 min left counts as missing")

-- ------------------------------------------------ players nearby (nameplates)
MOCK.auras = {}
ns.Changed()
MOCK.setTarget(nil)
check(not shown(), "Bren leaves the bar as soon as he is out of sight")
AskBuffDB.forgetMinutes = 2
MOCK.setTarget(PALA)
MOCK.setTarget(nil)
check(shown() and names() == "Bren", "keep-out-of-sight on: Bren stays a while")
check(rowOf("Bren").portrait.__portrait == nil and rowOf("Bren").portrait.__texture == ns.CLASS_ICON.PALADIN, "class icon when out of sight")
MOCK.now = MOCK.now + 7200
ns.Changed()
check(not shown(), "forgotten after 2 minutes")
AskBuffDB.forgetMinutes = 0

MOCK.plate(1, PRIEST)
MOCK.plate(2, MAGE)
MOCK.plate(3, ENEMY)
MOCK.plate(4, PALA2)
check(shown() and names() == "Aldric,Cora", "nearby rows: Priest and Paladin, not the Mage or the enemy: " .. names())
check(rowOf("Aldric").portrait.__portrait == "nameplate1", "portrait from the nameplate")
check(not rowOf("Aldric").bg:IsShown(), "no target highlight")
check(has(rowOf("Cora").sub:GetText(), "50"), "level of the nearby Paladin")
local pr = rowOf("Aldric")
check(iconKeys(pr) == "fort,spirit" and iconOf(pr, "fort").ring:IsShown() and iconOf(pr, "spirit").ring:IsShown(),
  "Priest: Fortitude and Spirit, both framed")
n = sentCount()
pr:Click("LeftButton")
s = MOCK.lastSent()
check(sentCount() == n + 1 and s.target == "Aldric Stone"
  and s.msg == "Hi Aldric! Could I get Power Word: Fortitude and Divine Spirit, please? Thank you!",
  "name click asks for both: " .. tostring(s and s.msg))
MOCK.now = MOCK.now + 3
MOCK.setAuras({ { spellId = 10938, expirationTime = MOCK.now + 1800, sourceUnit = "nameplate1" } })
MOCK.setAuras({ { spellId = 10938, expirationTime = MOCK.now + 1800, sourceUnit = "nameplate1" },
                { spellId = 27841, expirationTime = MOCK.now + 1800, sourceUnit = "nameplate1" } })
check(sentCount() == n + 1, "thank-you waits a moment")
MOCK.flush()
s = MOCK.lastSent()
check(sentCount() == n + 2 and s.msg == "Thanks for the Power Word: Fortitude and Divine Spirit, Aldric!",
  "one thank-you for both: " .. tostring(s and s.msg))
check(names() == "Cora", "Aldric's row gone once buffed")

-- a nameplate goes away: the player leaves the bar (or stays a while, faded, if kept)
MOCK.plate(4, nil)
check(not shown(), "Cora gone with her nameplate")
MOCK.plate(4, PALA2)
AskBuffDB.forgetMinutes = 2
MOCK.plate(4, nil)
check(names() == "Cora" and rowOf("Cora").portrait.__alpha == 0.6, "kept: Cora stays, faded")
MOCK.now = MOCK.now + 30
ns.Changed()
check(has(rowOf("Cora").sub:GetText(), "30s ago"), "shows when last seen")
iconOf(rowOf("Cora"), "wisdom"):Click("LeftButton")
check(MOCK.lastSent().target == "Cora Finch", "whisper reaches a player out of sight")
AskBuffDB.forgetMinutes = 0
MOCK.plate(4, PALA2)

-- ------------------------------------------------ group, order, limits
MOCK.group = true
MOCK.units.party1 = DRUID
MOCK.fire("GROUP_ROSTER_UPDATE")
MOCK.flush()
check(names() == "Fenn,Cora", "group member before nearby players: " .. names())
check(has(rowOf("Fenn").sub:GetText(), "group"), "group label")
DRUID.far = true
ns.Changed()
check(names() == "Cora", "group member out of range: not listed")
DRUID.far, DRUID.rangeSecret = nil, true
ns.Changed()
check(names() == "Fenn,Cora", "secret range answer: visible decides")
DRUID.rangeSecret = nil
MOCK.setTarget(PALA)
-- Fenn's Mark: rank 5 of 7 for a level 40; Bren's and Cora's Wisdom: rank 4 of 6 (Bren higher level)
check(names() == "Fenn,Bren,Cora", "highest rank first, then level: " .. names())
check(rowOf("Bren").bg:IsShown(), "target still highlighted")
AskBuffDB.maxRows = 2
ns.Changed()
check(names() == "Fenn,Bren", "max rows keep the best ranks")
AskBuffDB.maxRows = 6
AskBuffDB.scanNearby = false
ns.Changed()
check(names() == "Bren", "nearby off: only the target")
AskBuffDB.scanNearby = true
ns.Changed()
MOCK.group = false
MOCK.units.party1 = nil
MOCK.plate(1, nil)
MOCK.plate(2, nil)
MOCK.plate(3, nil)
MOCK.plate(4, nil)
SlashCmdList.ASKBUFF("clear")
check(names() == "Bren", "/askbuff clear forgets everyone but who is in sight")

-- ------------------------------------------------ rank order
local CASS = { name = "Cass", surname = "Wren", class = "PALADIN", level = 30 }
SlashCmdList.ASKBUFF("clear")
MOCK.setTarget(CASS)
MOCK.plate(5, PALA)
check(names() == "Bren,Cass", "a level 60 Paladin above the targeted level 30 one: " .. names())
local bw = iconOf(rowOf("Bren"), "wisdom")
local cw = iconOf(rowOf("Cass"), "wisdom")
check(bw.rankText:GetText() == "4" and cw.rankText:GetText() == "2", "rank on the icons (4 and 2)")
check(iconOf(rowOf("Bren"), "kings").rankText:GetText() == "", "no rank number on single-rank Kings")
GameTooltip.__lines = nil
bw.__scripts.OnEnter(bw)
check(has(table.concat(GameTooltip.__lines, "|"), "Rank 4 of 6 for you (Bren knows rank 6: you need level 50)"),
  "tooltip explains the level limit")
ME.level = 60
ns.Changed()
check(iconOf(rowOf("Bren"), "wisdom").rankText:GetText() == "6", "at level 60 Bren gives rank 6")
ME.level = 40
MOCK.plate(5, nil)
SlashCmdList.ASKBUFF("clear")

-- ------------------------------------------------ a click also targets the player
SlashCmdList.ASKBUFF("clear")
MOCK.setTarget(nil)
MOCK.plate(6, PALA)
MOCK.now = MOCK.now + 600
local br = rowOf("Bren")
br.__scripts.OnEnter(br)
local tb = AskBuffTargetButton
check(tb and tb:IsShown() and tb.__secure, "secure button over the row")
check(tb and tb:GetAttribute("type") == "target" and tb:GetAttribute("unit") == "nameplate6", "targets by unit while in sight")
check(tb and tb.__points[2] and tb.__points[2][4] == br.nameWidth, "covers only the name part, not the icons")
check(tb and tb:GetParent() == UIParent, "hangs off UIParent (the bar stays unprotected)")
n = sentCount()
tb:Click("LeftButton")
check(MOCK.units.target == PALA, "click targets Bren")
check(sentCount() == n + 1 and MOCK.lastSent().target == "Bren Harrow", "and whispers him")
check(rowOf("Bren").bg:IsShown(), "his row now shows as target")

MOCK.units.target = nil
MOCK.fire("PLAYER_TARGET_CHANGED")
local ic = iconOf(rowOf("Bren"), "kings")
ic.__scripts.OnEnter(ic)
check(tb.owner == ic and tb:GetAttribute("unit") == "nameplate6", "button moves over the icon")
n = sentCount()
tb:Click("LeftButton")
check(MOCK.units.target == PALA and sentCount() == n + 1 and has(MOCK.lastSent().msg, "Blessing of Kings"),
  "icon click targets and asks for Kings")

MOCK.units.target = nil
AskBuffDB.forgetMinutes = 2
MOCK.plate(6, nil)
br = rowOf("Bren")
br.__scripts.OnEnter(br)
check(tb:GetAttribute("type") == "macro" and tb:GetAttribute("macrotext") == "/targetexact Bren Harrow",
  "out of sight: /targetexact with the full name")
AskBuffDB.forgetMinutes = 0
MOCK.plate(6, PALA)
br = rowOf("Bren")

tb.__scripts.OnLeave(tb)
check(not tb:IsShown() and tb.owner == nil, "released when the mouse leaves")

AskBuffDB.targetOnClick = false
br.__scripts.OnEnter(br)
check(not tb:IsShown(), "setting off: no target button")
AskBuffDB.targetOnClick = true

-- combat: let go just before the lockdown, then a click only whispers
AskBuffDB.hideInCombat = false
br.__scripts.OnEnter(br)
check(tb:IsShown(), "button back")
MOCK.fire("PLAYER_REGEN_DISABLED")
MOCK.combat = true
check(not tb:IsShown(), "released at combat start")
check(shown(), "bar stays in combat when hide-in-combat is off")
br = rowOf("Bren")
br.__scripts.OnEnter(br)
check(not tb:IsShown(), "no target button in combat")
MOCK.fire("UNIT_AURA", "player")
check(true, "refresh in combat does not touch the secure button")
MOCK.combat = false
MOCK.fire("PLAYER_REGEN_ENABLED")
AskBuffDB.hideInCombat = true
MOCK.plate(6, nil)
SlashCmdList.ASKBUFF("clear")

-- ------------------------------------------------ Mage target, level gate
MOCK.setTarget(MAGE)
SlashCmdList.ASKBUFF("clear")
check(not shown(), "no row for a Mage when I am a Mage")
AskBuffDB.hideOwn = false
ns.Changed()
check(shown() and iconKeys(rowOf("Mira")) == "ai", "hide-own off: Arcane Intellect offered")
AskBuffDB.hideOwn = true
SlashCmdList.ASKBUFF("clear")
MOCK.setTarget(LOWPALA)
check(not shown(), "level 10 Paladin: no Wisdom (14) or Kings (20)")
AskBuffDB.levelGate = false
ns.Changed()
check(shown() and rowOf("Pip") ~= nil, "level gate off: row shown")
AskBuffDB.levelGate = true
SlashCmdList.ASKBUFF("clear")

-- ------------------------------------------------ combat, chat lockdown, secret values
MOCK.setTarget(PALA)
check(shown(), "bar back for Bren")
MOCK.fire("PLAYER_REGEN_DISABLED") -- comes just before the lockdown
MOCK.combat = true
check(not shown(), "bar hidden in combat")
MOCK.aurasSecret = true
MOCK.fire("UNIT_AURA", "player")
check(true, "secret auras do not error")
MOCK.combat = false
MOCK.aurasSecret = false
MOCK.fire("PLAYER_REGEN_ENABLED")
check(shown(), "bar back after combat")
MOCK.chatLocked = true
MOCK.now = MOCK.now + 600
n = sentCount()
iconOf(rowOf("Bren"), "wisdom"):Click("LeftButton")
check(sentCount() == n and has(MOCK.lastPrint(), "blocked"), "no whisper during chat lockdown")
MOCK.chatLocked = false
MOCK.setTarget({ name = "Hidden", surname = "One", class = "PALADIN", level = 60, secretClass = true })
SlashCmdList.ASKBUFF("clear")
check(not shown(), "secret class: no row, no error")

-- ------------------------------------------------ right-click menu (still there)
MOCK.setTarget(PALA)
local root = MOCK.openUnitMenu("MENU_UNIT_TARGET", "target")
local sub = MOCK.find(root, "Ask for a buff")
check(sub ~= nil, "menu entry present")
local might = sub and MOCK.find(sub, "Blessing of Might")
check(might ~= nil, "menu lists Might too (all buffs)")
n = sentCount()
if might then might.fn() end
check(sentCount() == n + 1 and has(MOCK.lastSent().msg, "Blessing of Might"), "menu click whispers")
root = MOCK.openUnitMenu("MENU_UNIT_TARGET", "player")
check(MOCK.find(root, "Ask for a buff") == nil, "no menu entry on yourself")

-- ------------------------------------------------ settings window
ns.Options:Open()
local O = ns.Options
check(AskBuffOptions and AskBuffOptions:IsShown(), "settings window opens")
check(O.pages.buffs:IsShown() and not O.pages.messages:IsShown(), "Buffs page first")
check(O.tabs.buffs.line:IsShown() and not O.tabs.messages.line:IsShown(), "active tab underlined")

local function rowFor(key)
  for _, c in ipairs({ O.pages.buffs:GetChildren() }) do
    if c.key == key and c.check then return c end
  end
end
local mrow = rowFor("might")
check(mrow ~= nil and not mrow.check:GetChecked(), "Might row unticked")
mrow.check:Click()
check(AskBuffCharDB.enabled.might == true, "ticking saves per character")
mrow.up:Click()
check(AskBuffCharDB.order.PALADIN[1] == "might", "moved Might to the top")
check(iconKeys(rowOf("Bren")):sub(1, 5) == "might", "bar follows the new order")
rowFor("might").down:Click()
check(AskBuffCharDB.order.PALADIN[2] == "might", "moved it back down")

O.tabs.messages:Click()
check(O.pages.messages:IsShown() and not O.pages.buffs:IsShown(), "Messages page")
local askBox
for _, c in ipairs({ O.pages.messages:GetChildren() }) do
  if c.__kind == "EditBox" and c:GetText() == ns.DEFAULTS.askText then askBox = c end
end
check(askBox ~= nil, "request text box filled")
if askBox then MOCK.type(askBox, "{name}, {buff} pls :)") end
check(AskBuffDB.askText == "{name}, {buff} pls :)", "typed text saved")
local example
for _, r in ipairs({ O.pages.messages:GetRegions() }) do
  if r.__kind == "FontString" and has(r:GetText(), "Example: Bren, ") then example = r end
end
check(example ~= nil, "example follows the typed text")
MOCK.now = MOCK.now + 600
n = sentCount()
AskBuff_AskTarget()
check(sentCount() == n + 1 and MOCK.lastSent().msg == "Bren, Blessing of Wisdom pls :)", "custom text used: " .. tostring(MOCK.lastSent().msg))

O.tabs.general:Click()
check(O.pages.general:IsShown(), "Options page")
local function checkbox(text)
  for _, c in ipairs({ O.pages.general:GetChildren() }) do
    if c.__kind == "CheckButton" and c.label and has(c.label:GetText(), text) then return c end
  end
end
local showBarCheck = checkbox("Show the bar")
check(showBarCheck and showBarCheck:GetChecked(), "bar checkbox ticked")
showBarCheck:Click()
check(AskBuffDB.showBar == false and not shown(), "unticking hides the bar")
showBarCheck:Click()
check(shown(), "ticking brings it back")
local nearbyCheck = checkbox("List players nearby")
check(nearbyCheck and nearbyCheck:GetChecked(), "nearby checkbox ticked")

local plusButtons = {}
local function collect(frame)
  for _, c in ipairs({ frame:GetChildren() }) do
    if c.__kind == "Button" and c:GetText() == "+" then plusButtons[#plusButtons + 1] = c end
    collect(c)
  end
end
collect(O.pages.general)
check(#plusButtons == 5, "five steppers")
plusButtons[1]:Click()
check(AskBuffDB.cooldown == 70, "cooldown stepper +10 s")
plusButtons[3]:Click()
check(AskBuffDB.forgetMinutes == 1, "keep-out-of-sight stepper: off -> 1 min")
plusButtons[5]:Click()
check(math.abs(AskBuffDB.scale - 1.1) < 1e-9 and math.abs(AskBuffBar.__scale - 1.1) < 1e-9, "bar size stepper scales the bar")

local function platesHint()
  local box = select(1, O.pages.general:GetChildren())
  for _, c in ipairs({ O.pages.general:GetChildren() }) do
    if c.__kind == "Frame" then box = c end
  end
  for _, r in ipairs({ box:GetRegions() }) do
    if r.__kind == "FontString" and has(r:GetText(), "nameplates are off") then return true end
  end
  return false
end
check(not platesHint(), "no nameplate warning while friendly plates are on")
MOCK.cvars.nameplateShowFriendlyPlayers = false
O:Refresh()
check(platesHint(), "warning when friendly player nameplates are off")
MOCK.cvars.nameplateShowFriendlyPlayers = true

-- move mode without anyone around shows sample rows
MOCK.setTarget(nil)
SlashCmdList.ASKBUFF("clear")
ns.Changed()
check(not shown(), "nobody around: no bar")
ns.Bar:SetMoving(true)
check(shown() and has(AskBuffBar.title:GetText(), "drag") and #visibleRows() == 2, "move mode shows two sample rows")
local n2 = sentCount()
visibleRows()[1]:Click("LeftButton")
check(sentCount() == n2, "sample rows send nothing")
MOCK.dragTo = { "TOPLEFT", UIParent, "TOPLEFT", 100, -200 }
AskBuffBar.__scripts.OnDragStart(AskBuffBar)
AskBuffBar.__scripts.OnDragStop(AskBuffBar)
check(AskBuffDB.barPos and AskBuffDB.barPos[1] == "TOPLEFT" and AskBuffDB.barPos[3] == 100, "position saved")
AskBuffOptions:Hide()
check(not ns.Bar.moving and not shown(), "closing the settings ends move mode")

AskBuffDB.hideEmpty = false
ns.Changed()
check(shown() and AskBuffBar.empty:IsShown() and #visibleRows() == 0, "hide-when-empty off: empty bar with a note")
AskBuffDB.hideEmpty = true
ns.Changed()

ns.ResetSettings()
check(AskBuffDB.askText == ns.DEFAULTS.askText and AskBuffDB.cooldown == 60 and AskBuffDB.forgetMinutes == 0, "reset restores texts and numbers")
check(AskBuffCharDB.enabled.might == true, "reset keeps the buff choices")
check(MOCK.icons.AskBuff ~= nil and AskBuffDB.minimap ~= nil, "reset keeps the minimap entry")

-- ------------------------------------------------ minimap button
local obj = MOCK.ldb.AskBuff
MOCK.setTarget(PALA)
local tt = { lines = {} }
function tt:AddLine(t) table.insert(self.lines, tostring(t)) end
obj.OnTooltipShow(tt)
check(has(table.concat(tt.lines, "\n"), "Bren"), "minimap tooltip names the target")
obj.OnClick(nil, "RightButton")
local menu = MOCK.contextMenus[#MOCK.contextMenus]
check(menu and MOCK.find(menu, "Ask ") ~= nil and MOCK.find(menu, "Request bar") ~= nil, "minimap quick menu")
obj.OnClick(nil, "LeftButton")
check(AskBuffOptions:IsShown(), "left-click opens the settings")
SlashCmdList.ASKBUFF("minimap")
check(MOCK.icons.AskBuff.shown == false and AskBuffDB.minimap.hide == true, "/askbuff minimap hides the button")
SlashCmdList.ASKBUFF("")
check(not AskBuffOptions:IsShown(), "/askbuff toggles the window")

-- ------------------------------------------------ names on a client with realms
MOCK.regional = false
MOCK.setTarget({ name = "Bren", surname = "Some Realm", class = "PALADIN", level = 60 })
MOCK.now = MOCK.now + 600
n = sentCount()
AskBuff_AskTarget()
check(sentCount() == n + 1 and MOCK.lastSent().target == "Bren-SomeRealm", "realm clients whisper Name-Realm")
MOCK.regional = true

-- ------------------------------------------------ thank-you off
AskBuffDB.autoThanks = false
MOCK.auras = {}
MOCK.now = MOCK.now + 7200
MOCK.setTarget(PRIEST)
n = sentCount()
AskBuff_AskTarget()
MOCK.now = MOCK.now + 2
MOCK.setAuras({ { spellId = 10938, expirationTime = MOCK.now + 1800, sourceUnit = "target" },
                { spellId = 27841, expirationTime = MOCK.now + 1800, sourceUnit = "target" } })
MOCK.flush()
check(sentCount() == n + 1, "auto thank-you off: only the request")
AskBuffDB.autoThanks = true

-- ------------------------------------------------ EllesmereUI
if EUI then
  if EUI == "late" then MOCK.euiArrive() end
  local c = MOCK.eui.calls
  check((c.Shell or 0) == 1, "EUI: settings window shell")
  check((c.Panel or 0) >= 1, "EUI: bar panel")
  check((c.Checkbox or 0) >= 12, "EUI: checkboxes skinned")
  check((c.EditBox or 0) == 2, "EUI: two text boxes")
  check((c.SquareIcon or 0) >= 3, "EUI: icons squared")
  local b = bar.rows[1].icons[1]
  check(b.ring.__color and math.abs(b.ring.__color[1] - 0.2) < 1e-9, "EUI: accent colour on the frame")
end

local errors = {}
for _, line in ipairs(MOCK.prints) do
  if line:find("failed:", 1, true) then errors[#errors + 1] = line end
end
check(#errors == 0, "no Lua errors caught by the addon: " .. table.concat(errors, " / "))

print(("%d passed, %d failed"):format(passed, failed))
return failed
