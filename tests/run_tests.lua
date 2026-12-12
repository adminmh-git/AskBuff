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
local PRIEST = { name = "Aldric", surname = "Stone", class = "PRIEST", level = 60 }
local MAGE = { name = "Mira", surname = "Vale", class = "MAGE", level = 60 }
local LOWPALA = { name = "Pip", surname = "Ashdown", class = "PALADIN", level = 10 }
local ENEMY = { name = "Ser", surname = "Holt", class = "PALADIN", level = 60, faction = "Alliance" }
local NPC = { name = "Guard", class = "PALADIN", level = 60, npc = true }
local WARRIOR = { name = "Rook", surname = "Dale", class = "WARRIOR", level = 60 }
MOCK.units.player = ME
MOCK.known[1459] = true -- Tilly knows Arcane Intellect

if EUI == "early" then MOCK.euiArrive() end
MOCK.login()

-- ------------------------------------------------ settings after login
check(AskBuffDB and AskBuffDB.askText == ns.DEFAULTS.askText, "account settings created")
check(AskBuffCharDB and AskBuffCharDB.order.PALADIN[1] == "wisdom", "a Mage wants Wisdom first")
check(AskBuffCharDB.enabled.wisdom == true and AskBuffCharDB.enabled.might == false, "Mage: Wisdom on, Might off")
check(AskBuffCharDB.enabled.salvation == false and AskBuffCharDB.enabled.thorns == false, "opt-in buffs off")
check(AskBuffCharDB.enabled.spirit == true and AskBuffCharDB.enabled.fort == true, "Priest buffs on")
check(MOCK.icons.AskBuff and MOCK.icons.AskBuff.shown, "minimap button registered")
check(SlashCmdList.ASKBUFF and SlashCmdList.ASKBUFFME, "slash commands")
check(MOCK.menus.MENU_UNIT_TARGET and MOCK.menus.MENU_UNIT_PARTY, "unit menus hooked")

-- ------------------------------------------------ no target / wrong targets: no bar
check(not (AskBuffBar and AskBuffBar:IsShown()), "no bar without a target")
for _, u in ipairs({ ENEMY, NPC, WARRIOR }) do
  MOCK.setTarget(u)
  check(not (AskBuffBar and AskBuffBar:IsShown()), "no bar for " .. u.name)
end
MOCK.setTarget(ME)
MOCK.units.target = ME
MOCK.fire("PLAYER_TARGET_CHANGED")
check(not (AskBuffBar and AskBuffBar:IsShown()), "no bar for yourself")

-- ------------------------------------------------ Paladin: bar, click, cooldown
MOCK.setTarget(PALA)
local bar = ns.Bar
check(AskBuffBar and AskBuffBar:IsShown(), "bar shown for a Paladin")
check(has(AskBuffBar.title:GetText(), "Bren"), "bar title has the first name")
check(bar.buttons[1]:IsShown() and bar.buttons[1].entry.key == "wisdom", "first icon = Wisdom")
check(bar.buttons[2]:IsShown() and bar.buttons[2].entry.key == "kings", "second icon = Kings (Might is off)")
check(not (bar.buttons[3] and bar.buttons[3]:IsShown()), "only two icons")
check(bar.buttons[1].ring:IsShown() and not bar.buttons[2].ring:IsShown(), "Wisdom framed (what the hotkey asks)")
check(not AskBuffBar.all:IsShown(), "no All button for a Paladin")
check(MOCK.liveTickers() == 1, "bar ticker running")

bar.buttons[1]:Click("LeftButton")
local s = MOCK.lastSent()
check(s and s.type == "WHISPER" and s.target == "Bren Harrow", "whisper goes to First Last")
check(s and s.msg == "Hi Bren! Could I get Blessing of Wisdom, please? Thank you!", "request text: " .. tostring(s and s.msg))
check(has(MOCK.lastPrint(), "Asked") and has(MOCK.lastPrint(), "Blessing of Wisdom"), "chat confirmation")
check(bar.buttons[1].cd.__cd and bar.buttons[1].cd.__cd[2] == 60, "cooldown swipe on the icon")

local n = sentCount()
bar.buttons[1]:Click("LeftButton")
check(sentCount() == n and has(MOCK.lastPrint(), "You just asked"), "second click within the cooldown does nothing")
MOCK.shift = true
bar.buttons[1]:Click("LeftButton")
MOCK.shift = false
check(sentCount() == n + 1, "Shift-click asks again")

GameTooltip.__lines = nil
bar.buttons[2].__scripts.OnEnter(bar.buttons[2])
check(GameTooltip.__lines and has(GameTooltip.__lines[1], "Blessing of Kings"), "tooltip names the buff")
check(has(table.concat(GameTooltip.__lines, "\n"), "Could I get Blessing of Kings"), "tooltip shows the whisper")

-- ------------------------------------------------ the buff arrives: thank-you, bar updates
MOCK.now = MOCK.now + 10
n = sentCount()
MOCK.setAuras({ { spellId = 25894, expirationTime = MOCK.now + 3600, sourceUnit = "target" } }) -- Greater Wisdom
MOCK.flush()
s = MOCK.lastSent()
check(sentCount() == n + 1 and s.msg == "Thanks for the Blessing of Wisdom, Bren!" and s.target == "Bren Harrow",
  "thank-you whisper: " .. tostring(s and s.msg))
check(AskBuffBar:IsShown(), "bar stays: Kings still missing")
check(bar.buttons[1].check:IsShown() and bar.buttons[1].icon.__desat, "Wisdom dimmed with a check")
check(bar.buttons[1].time:GetText() == "1h", "time left on Wisdom")
check(bar.buttons[2].ring:IsShown() and not bar.buttons[1].ring:IsShown(), "Kings framed now")

-- hotkey asks the first missing one (Kings)
n = sentCount()
AskBuff_AskTarget()
check(sentCount() == n + 1 and has(MOCK.lastSent().msg, "Blessing of Kings"), "hotkey asks for Kings")
SlashCmdList.ASKBUFFME("")
check(sentCount() == n + 1 and has(MOCK.lastPrint(), "You just asked"), "/buffme respects the cooldown")

-- Kings arrives from someone else: no thank-you to Bren
MOCK.units.party1 = { name = "Other", surname = "Paladin", class = "PALADIN", level = 60 }
n = sentCount()
MOCK.now = MOCK.now + 5
MOCK.setAuras({
  { spellId = 25894, expirationTime = MOCK.now + 3590, sourceUnit = "target" },
  { spellId = 20217, expirationTime = MOCK.now + 3600, sourceUnit = "party1" },
})
MOCK.flush()
check(sentCount() == n, "no thank-you when someone else cast it")
check(not AskBuffBar:IsShown(), "bar hides: nothing missing (only-missing on)")
check(MOCK.liveTickers() == 0, "ticker stopped with the bar")
AskBuff_AskTarget()
check(sentCount() == n and has(MOCK.lastPrint(), "already have everything"), "hotkey: nothing to ask")

-- show the bar with everything active
AskBuffDB.onlyMissing = false
ns.Changed()
check(AskBuffBar:IsShown() and bar.buttons[1].check:IsShown() and bar.buttons[2].check:IsShown(), "only-missing off: all dimmed")
AskBuffDB.onlyMissing = true
ns.Changed()

-- buff running low counts as missing again
MOCK.now = MOCK.now + 3600 - 120
ns.Changed()
check(AskBuffBar:IsShown() and bar.buttons[1].entry.state == "low", "Wisdom with 2 min left counts as missing")

-- ------------------------------------------------ Priest: two buffs, All, one thank-you
MOCK.auras = {}
MOCK.now = MOCK.now + 7200
MOCK.setTarget(PRIEST)
check(AskBuffBar:IsShown() and bar.buttons[1].entry.key == "fort" and bar.buttons[2].entry.key == "spirit", "Priest: Fortitude, Spirit")
check(AskBuffBar.all:IsShown(), "All button for two missing buffs")
check(bar.buttons[1].ring:IsShown() and bar.buttons[2].ring:IsShown(), "both framed")
n = sentCount()
AskBuffBar.all:Click("LeftButton")
s = MOCK.lastSent()
check(sentCount() == n + 1 and s.msg == "Hi Aldric! Could I get Power Word: Fortitude and Divine Spirit, please? Thank you!",
  "one whisper for both: " .. tostring(s and s.msg))
MOCK.now = MOCK.now + 3
MOCK.setAuras({ { spellId = 10938, expirationTime = MOCK.now + 1800, sourceUnit = "target" } })
MOCK.setAuras({ { spellId = 10938, expirationTime = MOCK.now + 1800, sourceUnit = "target" },
                { spellId = 27841, expirationTime = MOCK.now + 1800, sourceUnit = "target" } })
check(sentCount() == n + 1, "thank-you waits a moment")
MOCK.flush()
s = MOCK.lastSent()
check(sentCount() == n + 2 and s.msg == "Thanks for the Power Word: Fortitude and Divine Spirit, Aldric!", "one thank-you for both: " .. tostring(s and s.msg))

-- ------------------------------------------------ Mage target: Arcane Intellect is mine, nothing to show
MOCK.setTarget(MAGE)
check(not AskBuffBar:IsShown(), "no bar for a Mage when I am a Mage")
AskBuffDB.hideOwn = false
ns.Changed()
check(AskBuffBar:IsShown() and bar.buttons[1].entry.key == "ai", "hide-own off: Arcane Intellect offered")
AskBuffDB.hideOwn = true
ns.Changed()

-- ------------------------------------------------ level gate
MOCK.auras = {}
MOCK.setTarget(LOWPALA)
check(not AskBuffBar:IsShown(), "level 10 Paladin: no Wisdom (14) or Kings (20)")
AskBuffDB.levelGate = false
ns.Changed()
check(AskBuffBar:IsShown(), "level gate off: bar shown")
AskBuffDB.levelGate = true
ns.Changed()

-- ------------------------------------------------ combat, chat lockdown, secret auras
MOCK.setTarget(PALA)
check(AskBuffBar:IsShown(), "bar back for Bren")
MOCK.combat = true
MOCK.fire("PLAYER_REGEN_DISABLED")
check(not AskBuffBar:IsShown(), "bar hidden in combat")
MOCK.aurasSecret = true
MOCK.fire("UNIT_AURA", "player")
check(true, "secret auras do not error")
MOCK.combat = false
MOCK.aurasSecret = false
MOCK.fire("PLAYER_REGEN_ENABLED")
check(AskBuffBar:IsShown(), "bar back after combat")
MOCK.chatLocked = true
MOCK.now = MOCK.now + 600
n = sentCount()
bar.buttons[1]:Click("LeftButton")
check(sentCount() == n and has(MOCK.lastPrint(), "blocked"), "no whisper during chat lockdown")
MOCK.chatLocked = false

-- secret class value on the target
MOCK.setTarget({ name = "Hidden", surname = "One", class = "PALADIN", level = 60, secretClass = true })
check(not AskBuffBar:IsShown(), "secret class: no bar, no error")

-- ------------------------------------------------ right-click menu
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

-- tick Might on for Paladins and move it to the top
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
check(bar.buttons[1].entry.key == "might", "bar follows the new order")
rowFor("might").down:Click()
check(AskBuffCharDB.order.PALADIN[2] == "might", "moved it back down")

-- Messages page: typing changes the text and the example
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

-- Options page: switch the bar off, steppers
O.tabs.general:Click()
check(O.pages.general:IsShown(), "Options page")
local showBarCheck
for _, c in ipairs({ O.pages.general:GetChildren() }) do
  if c.__kind == "CheckButton" and c.label and has(c.label:GetText(), "Show the bar") then showBarCheck = c end
end
check(showBarCheck and showBarCheck:GetChecked(), "bar checkbox ticked")
showBarCheck:Click()
check(AskBuffDB.showBar == false and not AskBuffBar:IsShown(), "unticking hides the bar")
showBarCheck:Click()
check(AskBuffBar:IsShown(), "ticking brings it back")

local plusButtons = {}
local function collect(frame)
  for _, c in ipairs({ frame:GetChildren() }) do
    if c.__kind == "Button" and c:GetText() == "+" then plusButtons[#plusButtons + 1] = c end
    collect(c)
  end
end
collect(O.pages.general)
check(#plusButtons == 3, "three steppers")
plusButtons[1]:Click()
check(AskBuffDB.cooldown == 70, "cooldown stepper +10 s")
plusButtons[3]:Click()
check(math.abs(AskBuffDB.scale - 1.1) < 1e-9 and math.abs(AskBuffBar.__scale - 1.1) < 1e-9, "bar size stepper scales the bar")

-- move mode without a target shows the sample bar
MOCK.setTarget(nil)
check(not AskBuffBar:IsShown(), "no target: no bar")
ns.Bar:SetMoving(true)
check(AskBuffBar:IsShown() and has(AskBuffBar.title:GetText(), "drag"), "move mode shows a sample bar")
MOCK.dragTo = { "TOPLEFT", UIParent, "TOPLEFT", 100, -200 }
AskBuffBar.__scripts.OnDragStart(AskBuffBar)
AskBuffBar.__scripts.OnDragStop(AskBuffBar)
check(AskBuffDB.barPos and AskBuffDB.barPos[1] == "TOPLEFT" and AskBuffDB.barPos[3] == 100, "position saved")
AskBuffOptions:Hide()
check(not ns.Bar.moving and not AskBuffBar:IsShown(), "closing the settings ends move mode")

-- reset keeps buff choices
ns.ResetSettings()
check(AskBuffDB.askText == ns.DEFAULTS.askText and AskBuffDB.cooldown == 60, "reset restores texts and numbers")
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

-- ------------------------------------------------ thank-you off, empty thank-you
AskBuffDB.autoThanks = false
MOCK.auras = {}
MOCK.now = MOCK.now + 7200
MOCK.setTarget(PRIEST)
AskBuffDB.onlyMissing = true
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
  check((c.Checkbox or 0) >= 10, "EUI: checkboxes skinned")
  check((c.EditBox or 0) == 2, "EUI: two text boxes")
  check((c.SquareIcon or 0) >= 3, "EUI: icons squared")
  check(bar.buttons[1].ring.__color and math.abs(bar.buttons[1].ring.__color[1] - 0.2) < 1e-9, "EUI: accent colour on the frame")
end

print(("%d passed, %d failed"):format(passed, failed))
return failed
