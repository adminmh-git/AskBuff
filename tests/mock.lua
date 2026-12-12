-- WoW API mock for Ask Buff: enough of the client to load the addon and drive it outside the game.
-- Strict: calling a widget method the mock does not know is an error (catches typos and APIs the
-- addon would need from the real client). Lower-case keys on widgets are plain fields.
MOCK = {
  now = 1000, timers = {}, tickers = {}, prints = {}, sent = {}, events = {},
  combat = false, shift = false, chatLocked = false, regional = true,
  menus = {}, contextMenus = {}, ldb = {}, icons = {},
  units = {}, auras = {}, known = {},
}
MOCK.SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
function issecretvalue(v) return v == MOCK.SECRET end

local methods = {}
local function method(kinds, name, fn)
  for kind in kinds:gmatch("%S+") do
    methods[kind] = methods[kind] or {}
    methods[kind][name] = fn
  end
end
local ALL = "Frame Button CheckButton EditBox Cooldown GameTooltip Texture FontString"
local FRAMES = "Frame Button CheckButton EditBox Cooldown GameTooltip"
local BUTTONS = "Button CheckButton"

-- A secure (protected) frame may not be moved, shown, hidden or changed during combat lockdown.
local function Guard(s, what)
  if s.__secure and MOCK.combat then
    error(("mock: ADDON_ACTION_BLOCKED %s on %s in combat"):format(what, tostring(s.__name)), 3)
  end
end
MOCK.Guard = Guard

local function newObject(kind, name, parent)
  local o = { __kind = kind, __name = name, __parent = parent, __shown = true, __text = "", __w = 100, __h = 20,
              __scripts = {}, __points = {}, __children = {}, __alpha = 1, __scale = 1, __enabled = true }
  setmetatable(o, { __index = function(t, k)
    local m = methods[kind] and methods[kind][k]
    if m then return m end
    if type(k) == "string" and k:match("^[A-Z]") then
      error(("mock: %s has no method %s"):format(kind, k), 2)
    end
    return nil
  end })
  if name then _G[name] = o end
  if parent then table.insert(parent.__children, o) end
  return o
end
MOCK.newObject = newObject

-- geometry and visibility
method(ALL, "SetSize", function(s, w, h) s.__w, s.__h = w, h end)
method(ALL, "SetWidth", function(s, w) s.__w = w end)
method(ALL, "SetHeight", function(s, h) s.__h = h end)
method(ALL, "GetWidth", function(s) return s.__w end)
method(ALL, "GetHeight", function(s) return s.__h end)
method(ALL, "GetSize", function(s) return s.__w, s.__h end)
method(ALL, "SetPoint", function(s, ...) Guard(s, "SetPoint"); s.__points[#s.__points + 1] = { ... } end)
method(ALL, "ClearAllPoints", function(s) Guard(s, "ClearAllPoints"); s.__points = {} end)
method(ALL, "SetAllPoints", function() end)
method(ALL, "GetPoint", function(s)
  local p = s.__points[1]
  if not p then return nil end
  if type(p[2]) == "table" then return p[1], p[2], p[3], p[4], p[5] end
  return p[1], UIParent, p[1], p[2], p[3]
end)
method(ALL, "Show", function(s)
  Guard(s, "Show")
  local was = s.__shown
  s.__shown = true
  if not was and s.__scripts.OnShow then s.__scripts.OnShow(s) end
end)
method(ALL, "Hide", function(s)
  Guard(s, "Hide")
  local was = s.__shown
  s.__shown = false
  if s.__kind == "GameTooltip" then s.__owner = nil end
  if was and s.__scripts.OnHide then s.__scripts.OnHide(s) end
end)
method(ALL, "IsShown", function(s) return s.__shown end)
method(ALL, "SetShown", function(s, v) if v then s:Show() else s:Hide() end end)
method(ALL, "IsVisible", function(s)
  local f = s
  while f do if not f.__shown then return false end f = f.__parent end
  return true
end)
method(ALL, "SetAlpha", function(s, a) s.__alpha = a end)
method(ALL, "GetAlpha", function(s) return s.__alpha end)
method(ALL, "GetObjectType", function(s) return s.__kind end)
method(ALL, "IsObjectType", function(s, k) return s.__kind == k end)
method(ALL, "GetParent", function(s) return s.__parent end)
method(FRAMES, "SetScale", function(s, v) s.__scale = v end)
method(FRAMES, "GetScale", function(s) return s.__scale end)

-- frames
method(FRAMES, "SetScript", function(s, k, fn) s.__scripts[k] = fn end)
method(FRAMES, "GetScript", function(s, k) return s.__scripts[k] end)
method(FRAMES, "HookScript", function(s, k, fn)
  local old = s.__scripts[k]
  s.__scripts[k] = function(...) if old then old(...) end fn(...) end
end)
method(FRAMES, "SetFrameStrata", function(s, v) Guard(s, "SetFrameStrata"); s.__strata = v end)
method(FRAMES, "GetFrameStrata", function(s) return s.__strata or "MEDIUM" end)
method(FRAMES, "SetFrameLevel", function(s, l) Guard(s, "SetFrameLevel"); s.__level = l end)
method(FRAMES, "EnableMouseWheel", function() end)
method(FRAMES, "SetAttribute", function(s, k, v) Guard(s, "SetAttribute"); s.__attrs = s.__attrs or {}; s.__attrs[k] = v end)
method(FRAMES, "GetAttribute", function(s, k) return s.__attrs and s.__attrs[k] end)
method(FRAMES, "GetFrameLevel", function(s) return s.__level or 1 end)
method(FRAMES, "SetClampedToScreen", function() end)
method(FRAMES, "SetMovable", function() end)
method(FRAMES, "EnableMouse", function() end)
method(FRAMES, "RegisterForDrag", function() end)
method(FRAMES, "StartMoving", function(s) s.__moving = true end)
method(FRAMES, "StopMovingOrSizing", function(s)
  s.__moving = false
  if MOCK.dragTo then s.__points = { MOCK.dragTo } end
end)
method(FRAMES, "SetBackdrop", function(s, b) s.__backdrop = b end)
method(FRAMES, "SetBackdropColor", function() end)
method(FRAMES, "SetBackdropBorderColor", function() end)
method(FRAMES, "CreateFontString", function(s, n) return newObject("FontString", n, s) end)
method(FRAMES, "CreateTexture", function(s, n) return newObject("Texture", n, s) end)
method(FRAMES, "GetRegions", function(s)
  local out = {}
  for _, c in ipairs(s.__children) do
    if c.__kind == "Texture" or c.__kind == "FontString" then out[#out + 1] = c end
  end
  return unpack(out)
end)
method(FRAMES, "GetChildren", function(s)
  local out = {}
  for _, c in ipairs(s.__children) do
    if c.__kind ~= "Texture" and c.__kind ~= "FontString" then out[#out + 1] = c end
  end
  return unpack(out)
end)
method(FRAMES, "RegisterEvent", function(s, e)
  MOCK.events[e] = MOCK.events[e] or {}
  table.insert(MOCK.events[e], s)
end)
method(FRAMES, "RegisterUnitEvent", function(s, e, unit)
  MOCK.events[e] = MOCK.events[e] or {}
  table.insert(MOCK.events[e], s)
  s.__unitFilter = s.__unitFilter or {}
  s.__unitFilter[e] = unit
end)
method(FRAMES, "UnregisterEvent", function(s, e)
  local l = MOCK.events[e] or {}
  for i = #l, 1, -1 do if l[i] == s then table.remove(l, i) end end
end)
method(FRAMES, "UnregisterAllEvents", function(s)
  for e in pairs(MOCK.events) do s:UnregisterEvent(e) end
end)

-- textures
method("Texture", "SetTexture", function(s, t) s.__texture = t; s.__portrait = nil end)
method("Texture", "GetTexture", function(s) return s.__texture end)
method("Texture", "SetColorTexture", function(s, r, g, b, a) s.__color = { r, g, b, a } end)
method("Texture", "SetTexCoord", function() end)
method("Texture", "SetDesaturated", function(s, v) s.__desat = v and true or false end)
method("Texture", "IsDesaturated", function(s) return s.__desat end)
method("Texture", "SetVertexColor", function() end)
method("Texture", "SetBlendMode", function() end)
method("Texture", "SetAtlas", function(s, a) s.__atlas = a end)

-- text
method("FontString Button CheckButton EditBox", "SetText", function(s, t)
  s.__text = t == nil and "" or tostring(t)
  if s.__kind == "EditBox" and s.__scripts.OnTextChanged then s.__scripts.OnTextChanged(s, false) end
end)
method("FontString Button CheckButton EditBox", "GetText", function(s) return s.__text end)
method("FontString", "SetTextColor", function(s, r, g, b) s.__textColor = { r, g, b } end)
method("FontString EditBox", "SetJustifyH", function() end)
method("FontString", "SetJustifyV", function() end)
method("FontString", "SetWordWrap", function() end)
method("FontString", "GetStringWidth", function(s) return #(s.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) * 6 end)
method("FontString EditBox", "SetFont", function(s, p) s.__font = p end)
method("FontString EditBox", "GetFont", function(s) return s.__font or "Fonts\\FRIZQT__.TTF", 12, "" end)
method("FontString", "SetFontObject", function() end)

-- buttons
local function ButtonFont(s)
  if not s.__fs then s.__fs = newObject("FontString", nil, s) end
  return s.__fs
end
method(BUTTONS, "GetFontString", ButtonFont)
for _, k in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
  method(BUTTONS, "Set" .. k .. "Texture", function(s, t)
    s["__" .. k] = s["__" .. k] or newObject("Texture", nil, s)
    s["__" .. k].__texture = t
  end)
  method(BUTTONS, "Get" .. k .. "Texture", function(s) return s["__" .. k] end)
end
method(BUTTONS, "SetEnabled", function(s, v) s.__enabled = v and true or false end)
method(BUTTONS, "Enable", function(s) s.__enabled = true end)
method(BUTTONS, "Disable", function(s) s.__enabled = false end)
method(BUTTONS, "IsEnabled", function(s) return s.__enabled end)
method(BUTTONS, "LockHighlight", function(s) s.__locked = true end)
method(BUTTONS, "UnlockHighlight", function(s) s.__locked = false end)
method(BUTTONS, "RegisterForClicks", function() end)
method(BUTTONS, "Click", function(s, button)
  if not s.__enabled then return end
  button = button or "LeftButton"
  if s.__kind == "CheckButton" then s.__checked = not s.__checked end
  if s.__secure then MOCK.secureAction(s, button) end
  if s.__scripts.OnClick then s.__scripts.OnClick(s, button, false) end
  if s.__scripts.PostClick then s.__scripts.PostClick(s, button, false) end
end)
method("CheckButton", "SetChecked", function(s, v) s.__checked = v and true or false end)
method("CheckButton", "GetChecked", function(s) return s.__checked end)

-- edit boxes
method("EditBox", "SetAutoFocus", function() end)
method("EditBox", "SetMaxLetters", function(s, n) s.__max = n end)
method("EditBox", "HasFocus", function(s) return s.__focus == true end)
method("EditBox", "SetFocus", function(s) s.__focus = true end)
method("EditBox", "ClearFocus", function(s) s.__focus = false end)
method("EditBox", "SetTextInsets", function() end)
function MOCK.type(box, text)
  box.__focus = true
  box.__text = text
  if box.__scripts.OnTextChanged then box.__scripts.OnTextChanged(box, true) end
end

-- cooldown
method("Cooldown", "SetCooldown", function(s, start, dur) s.__cd = { start, dur } end)
method("Cooldown", "Clear", function(s) s.__cd = nil end)
method("Cooldown", "SetHideCountdownNumbers", function() end)
method("Cooldown", "SetDrawEdge", function() end)

-- tooltip
method("GameTooltip", "SetOwner", function(s, owner) s.__owner = owner; s.__lines = {} end)
method("GameTooltip", "AddLine", function(s, t) s.__lines = s.__lines or {}; table.insert(s.__lines, tostring(t)) end)
method("GameTooltip", "AddDoubleLine", function(s, a, b) s.__lines = s.__lines or {}; table.insert(s.__lines, tostring(a) .. " | " .. tostring(b)) end)
method("GameTooltip", "NumLines", function(s) return #(s.__lines or {}) end)

local TEMPLATES = {
  UIPanelButtonTemplate = true, UIPanelCloseButton = true, UICheckButtonTemplate = true,
  SecureActionButtonTemplate = true,
  InputBoxTemplate = true, BackdropTemplate = true, CooldownFrameTemplate = true,
}
function CreateFrame(kind, name, parent, template)
  if template then
    for t in template:gmatch("[^,%s]+") do
      assert(TEMPLATES[t], "mock: unknown template " .. t)
    end
  end
  local known = { Frame = true, Button = true, CheckButton = true, EditBox = true, Cooldown = true, GameTooltip = true }
  assert(known[kind], "mock: unknown frame type " .. tostring(kind))
  local o = newObject(kind, name, parent)
  o.__template = template
  if template and template:find("SecureActionButtonTemplate", 1, true) then o.__secure = true end
  if kind == "Button" and template == "UIPanelButtonTemplate" then ButtonFont(o) end
  return o
end

UIParent = newObject("Frame", "UIParent")
GameTooltip = newObject("GameTooltip", "GameTooltip")
GameTooltip.__shown = false
UISpecialFrames = {}
SlashCmdList = {}
function print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  table.insert(MOCK.prints, table.concat(parts, " "))
end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
function GetTime() return MOCK.now end
function InCombatLockdown() return MOCK.combat end
function IsShiftKeyDown() return MOCK.shift end

C_Timer = {
  After = function(_, fn) table.insert(MOCK.timers, fn) end,
  NewTicker = function(_, fn)
    local t = { fn = fn, cancelled = false }
    function t:Cancel() self.cancelled = true end
    table.insert(MOCK.tickers, t)
    return t
  end,
}
function MOCK.flush()
  local n = 0
  while #MOCK.timers > 0 and n < 50 do
    local fns = MOCK.timers
    MOCK.timers = {}
    for _, fn in ipairs(fns) do fn() end
    n = n + 1
  end
end
function MOCK.tick()
  for _, t in ipairs(MOCK.tickers) do if not t.cancelled then t.fn() end end
end
function MOCK.liveTickers()
  local n = 0
  for _, t in ipairs(MOCK.tickers) do if not t.cancelled then n = n + 1 end end
  return n
end
function MOCK.fire(event, ...)
  for _, f in ipairs(MOCK.events[event] or {}) do
    local unit = ...
    local filter = f.__unitFilter and f.__unitFilter[event]
    if (not filter or filter == unit) and f.__scripts.OnEvent then f.__scripts.OnEvent(f, event, ...) end
  end
end

-- ---------------------------------------------------------------- units

Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
function RegionalUniqueNamesEnabled() return MOCK.regional end
RAID_CLASS_COLORS = {}
for class, c in pairs({ PALADIN = { 0.96, 0.55, 0.73 }, PRIEST = { 1, 1, 1 }, MAGE = { 0.25, 0.78, 0.92 },
    DRUID = { 1, 0.49, 0.04 }, WARLOCK = { 0.53, 0.53, 0.93 }, SHAMAN = { 0, 0.44, 0.87 },
    WARRIOR = { 0.78, 0.61, 0.43 }, ROGUE = { 1, 0.96, 0.41 }, HUNTER = { 0.67, 0.83, 0.45 } }) do
  RAID_CLASS_COLORS[class] = { r = c[1], g = c[2], b = c[3] }
end
LOCALIZED_CLASS_NAMES_MALE = { PALADIN = "Paladin", PRIEST = "Priest", MAGE = "Mage", DRUID = "Druid",
  WARLOCK = "Warlock", SHAMAN = "Shaman", WARRIOR = "Warrior", ROGUE = "Rogue", HUNTER = "Hunter" }

-- MOCK.units[token] = { name=, surname=, class=, level=, faction=, offline=, npc= } (same table = same unit)
local function U(unit) return unit and MOCK.units[unit] end
function UnitExists(unit) return U(unit) ~= nil end
function UnitIsPlayer(unit) local u = U(unit); return u ~= nil and not u.npc end
function UnitIsUnit(a, b) return U(a) ~= nil and U(a) == U(b) end
function UnitFactionGroup(unit)
  local u = U(unit)
  if not u then return nil end
  local f = u.faction or "Horde"
  return f, f
end
function UnitIsConnected(unit) local u = U(unit); return u ~= nil and not u.offline end
function UnitClass(unit)
  local u = U(unit)
  if not u then return nil end
  if u.secretClass then return MOCK.SECRET, MOCK.SECRET end
  return LOCALIZED_CLASS_NAMES_MALE[u.class], u.class
end
function UnitName(unit)
  local u = U(unit)
  if not u then return nil end
  return u.name, u.surname
end
function UnitLevel(unit) local u = U(unit); return u and u.level or 0 end
-- u.far = out of range and out of sight; u.rangeSecret = UnitInRange answers with a secret value
function UnitInRange(unit)
  local u = U(unit)
  if not u then return false, false end
  if u.rangeSecret then return MOCK.SECRET, true end
  return not u.far, true
end
function UnitIsVisible(unit) local u = U(unit); return u ~= nil and not u.far end

function IsInGroup() return MOCK.group == true or MOCK.raid == true end
function IsInRaid() return MOCK.raid == true end
function SetPortraitTexture(tex, unit)
  assert(tex.__kind == "Texture" and U(unit), "SetPortraitTexture on a bad unit")
  tex.__portrait = unit
  tex.__texture = nil
end
MOCK.cvars = { nameplateShowFriendlyPlayers = true }
C_CVar = { GetCVarBool = function(name) return MOCK.cvars[name] == true end }

function MOCK.plate(i, u)
  MOCK.units["nameplate" .. i] = u
  MOCK.fire(u and "NAME_PLATE_UNIT_ADDED" or "NAME_PLATE_UNIT_REMOVED", "nameplate" .. i)
  MOCK.flush()
end

-- What a SecureActionButtonTemplate click does with type "target" / "macro" (/targetexact <name>).
function MOCK.secureAction(s, button)
  local a = s.__attrs or {}
  local kind = a["type" .. (button == "RightButton" and "2" or "1")] or a.type
  local target
  if kind == "target" then
    target = MOCK.units[a.unit]
  elseif kind == "macro" then
    local name = (a.macrotext or ""):match("^/targetexact (.+)$")
    for token, u in pairs(MOCK.units) do
      if token ~= "target" and name and (u.name .. (u.surname and (" " .. u.surname) or "")) == name
          and token:find("^nameplate") then
        target = u
      end
    end
  else
    return
  end
  MOCK.secureClicks = (MOCK.secureClicks or 0) + 1
  MOCK.units.target = target
  MOCK.fire("PLAYER_TARGET_CHANGED")
end

function MOCK.setTarget(u)
  MOCK.units.target = u
  MOCK.fire("PLAYER_TARGET_CHANGED")
end

-- ---------------------------------------------------------------- auras and spells

-- MOCK.auras = { { spellId=, expirationTime=, sourceUnit= } }, or MOCK.aurasSecret = true
C_UnitAuras = {}
function C_UnitAuras.GetAuraDataByIndex(unit, i, filter)
  assert(unit == "player" and filter == "HELPFUL")
  local a = MOCK.auras[i]
  if not a then return nil end
  if MOCK.aurasSecret then return { spellId = MOCK.SECRET, expirationTime = MOCK.SECRET } end
  return { spellId = a.spellId, expirationTime = a.expirationTime or 0, sourceUnit = a.sourceUnit, name = "aura" }
end
function MOCK.setAuras(list)
  MOCK.auras = list
  MOCK.fire("UNIT_AURA", "player")
end

MOCK.spellNames = { [19742] = "Blessing of Wisdom", [19740] = "Blessing of Might", [20217] = "Blessing of Kings",
  [1038] = "Blessing of Salvation", [1243] = "Power Word: Fortitude", [14752] = "Divine Spirit",
  [976] = "Shadow Protection", [1459] = "Arcane Intellect", [1126] = "Mark of the Wild", [467] = "Thorns",
  [5697] = "Unending Breath", [131] = "Water Breathing", [546] = "Water Walking" }
C_Spell = {
  GetSpellName = function(id) return MOCK.spellNames[id] end,
  GetSpellTexture = function(id) return MOCK.spellNames[id] and (100000 + id) or nil end,
}
function IsPlayerSpell(id) return MOCK.known[id] == true end
C_SpellBook = { IsSpellKnown = function(id) return MOCK.known[id] == true end }

-- ---------------------------------------------------------------- chat

C_ChatInfo = {
  SendChatMessage = function(msg, chatType, lang, target)
    assert(type(msg) == "string" and #msg <= 255, "bad message")
    table.insert(MOCK.sent, { msg = msg, type = chatType, target = target })
  end,
  InChatMessagingLockdown = function() return MOCK.chatLocked end,
}
C_AddOns = { GetAddOnMetadata = function(_, key) if key == "Version" then return "1.0.0" end end }

-- ---------------------------------------------------------------- menus

local function MenuNode(text, fn)
  local node = { text = text, fn = fn, children = {} }
  function node:CreateButton(t, f) local c = MenuNode(t, f); table.insert(self.children, c); return c end
  function node:CreateDivider() table.insert(self.children, { divider = true }) end
  function node:CreateTitle(t) table.insert(self.children, { title = t }) end
  function node:CreateCheckbox(t, get, set)
    local c = MenuNode(t, set); c.get = get; table.insert(self.children, c); return c
  end
  function node:SetEnabled(v) self.disabled = not v end
  return node
end
MOCK.MenuNode = MenuNode
Menu = { ModifyMenu = function(tag, fn) MOCK.menus[tag] = MOCK.menus[tag] or {}; table.insert(MOCK.menus[tag], fn) end }
MenuUtil = { CreateContextMenu = function(owner, gen)
  local root = MenuNode("root")
  gen(owner, root)
  table.insert(MOCK.contextMenus, root)
  return root
end }
function MOCK.openUnitMenu(tag, unit)
  local root = MenuNode("root")
  for _, fn in ipairs(MOCK.menus[tag] or {}) do fn(nil, root, { unit = unit }) end
  return root
end
function MOCK.find(node, pattern)
  for _, c in ipairs(node.children or {}) do
    if c.text and tostring(c.text):find(pattern) then return c end
  end
end

-- ---------------------------------------------------------------- LibStub (LDB + LibDBIcon fakes)

local fakeLDB = {
  GetDataObjectByName = function(_, n) return MOCK.ldb[n] end,
  NewDataObject = function(_, n, o) MOCK.ldb[n] = o; return o end,
}
local fakeIcon = {
  Register = function(_, n, o, db) MOCK.icons[n] = { object = o, db = db, shown = not db.hide } end,
  Show = function(_, n) MOCK.icons[n].shown = true end,
  Hide = function(_, n) MOCK.icons[n].shown = false end,
}
LibStub = setmetatable({}, { __call = function(_, name)
  if name == "LibDataBroker-1.1" then return fakeLDB end
  if name == "LibDBIcon-1.0" then return fakeIcon end
end })

-- ---------------------------------------------------------------- helpers for tests

function MOCK.lastSent() return MOCK.sent[#MOCK.sent] end
function MOCK.lastPrint() return MOCK.prints[#MOCK.prints] end
function MOCK.login()
  MOCK.fire("PLAYER_LOGIN")
end
