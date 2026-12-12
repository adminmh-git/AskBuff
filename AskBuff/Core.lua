-- Ask Buff - core: settings, who can buff you with what, the aura scan, the whispers and the
-- automatic thank-you. The bar (Bar.lua), the settings window (Options.lua), the right-click
-- menu (Menu.lua) and the minimap button (Minimap.lua) all call into this file.
local ADDON, ns = ...
AskBuff = ns -- public: key bindings and macros

ns.SHORT = "Ask Buff"
local BLUE = "|cff66bbff"
local GREY = "|cff9d9d9d"
local PENDING_FOR = 180 -- seconds a request waits for its buff (for the thank-you)

ns.DEFAULTS = {
  askText = "Hi {name}! Could I get {buff}, please? Thank you!",
  thanksText = "Thanks for the {buff}, {name}!",
  autoThanks = true,     -- whisper the thanks text when an asked-for buff arrives
  showBar = true,        -- the bar with the players who can buff you
  scanNearby = true,     -- list players nearby (group, nameplates, mouseover), not only the target
  onlyMissing = true,    -- only players you are missing a buff from
  hideEmpty = true,      -- hide the bar while nobody can buff you
  showActive = true,     -- buffs you already have stay on the bar, dimmed
  hideInCombat = true,
  targetOnClick = true,  -- a click on the bar also targets that player (so you can buff them back)
  hideOwn = true,        -- leave out buffs you can cast yourself (not Paladin blessings)
  levelGate = true,      -- leave out buffs the target is too low to know
  confirm = true,        -- a chat line after each request
  locked = false,        -- bar cannot be dragged
  cooldown = 60,         -- seconds before the same player can be asked for the same buff again
  refreshMinutes = 3,    -- a buff with less time left counts as missing
  forgetMinutes = 0,     -- a player out of sight stays on the bar this long (0 = only who is in sight)
  maxRows = 6,           -- players on the bar at most
  scale = 1,
  minimap = {},
}

-- ---------------------------------------------------------------- small helpers

-- WoW Forever hides some values from addons in combat ("secret" values): treat those as unknown.
local function Plain(value, kind)
  if value == nil then return nil end
  if issecretvalue and issecretvalue(value) then return nil end
  if canaccessvalue and not canaccessvalue(value) then return nil end
  if kind and type(value) ~= kind then return nil end
  return value
end
ns.Plain = Plain

-- fn(...) through pcall, its first result only if it is a plain value of that kind.
local function Read(kind, fn, ...)
  if type(fn) ~= "function" then return nil end
  local ok, value = pcall(fn, ...)
  if ok then return Plain(value, kind) end
end
ns.Read = Read

function ns.Print(text)
  print(BLUE .. ns.SHORT .. ":|r " .. tostring(text))
end

local reported = {}
function ns.Safe(label, fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and not reported[label] then
    reported[label] = true
    ns.Print(label .. " failed: " .. tostring(err))
  end
  return ok
end

local function Copy(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = Copy(x) end
  return t
end

function ns.Now() return GetTime() end

-- ---------------------------------------------------------------- names

local SEP = (Constants and Constants.CharacterNameSeparatorConsts
  and Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR) or " "

-- WoW Forever: names are "First Last", unique per region, no realm. Elsewhere "Name-Realm".
function ns.IsRegional()
  if type(RegionalUniqueNamesEnabled) == "function" then
    local ok, value = pcall(RegionalUniqueNamesEnabled)
    if ok and Plain(value, "boolean") ~= nil then return value == true end
  end
  return true
end

local function Clean(name)
  name = Plain(name, "string")
  if not name then return nil end
  name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
  if name == "" or name:find("[|%c]") or name == UNKNOWNOBJECT or name == UKNOWNBEING then return nil end
  return name
end

-- The name a whisper to this unit goes to: "First Last" on Forever, "Name-Realm" for another realm.
function ns.UnitFullName(unit)
  if not unit or not Read("boolean", UnitExists, unit) then return nil end
  local getName = UnitNameUnmodified or UnitName
  local ok, first, second = pcall(getName, unit)
  if not ok then return nil end
  first, second = Clean(first), Plain(second, "string")
  if not first then return nil end
  if second and second ~= "" then
    if ns.IsRegional() then
      local tail = SEP .. second
      if first:sub(-#tail) == tail then return first end
      return first .. tail
    end
    return first .. "-" .. second:gsub("%s", "")
  end
  return first
end

-- "Bren" from "Bren Harrow" (Forever) or "Bren-Realm".
function ns.FirstName(full)
  if not full then return "" end
  if ns.IsRegional() then
    local cut = full:find(SEP, 1, true)
    return cut and full:sub(1, cut - 1) or full
  end
  return full:match("^([^-]+)") or full
end

function ns.ClassColor(class)
  local c = (CUSTOM_CLASS_COLORS and CUSTOM_CLASS_COLORS[class]) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

function ns.ClassColored(text, class)
  local r, g, b = ns.ClassColor(class)
  return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, text)
end

function ns.ClassName(class)
  local n = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
  return n or (class:sub(1, 1) .. class:sub(2):lower())
end

-- ---------------------------------------------------------------- spells

local nameCache, iconCache, knownCache = {}, {}, {}

function ns.BuffName(key)
  if nameCache[key] then return nameCache[key] end
  local b = ns.BUFFS[key]
  local n = C_Spell and Read("string", C_Spell.GetSpellName, b.spell)
  if not n and GetSpellInfo then n = Read("string", GetSpellInfo, b.spell) end
  if n and n ~= "" then nameCache[key] = n; return n end
  return b.name
end

function ns.BuffIcon(key)
  if iconCache[key] then return iconCache[key] end
  local b = ns.BUFFS[key]
  local icon = C_Spell and Read(nil, C_Spell.GetSpellTexture, b.spell)
  if type(icon) ~= "number" and type(icon) ~= "string" then icon = nil end
  if icon then iconCache[key] = icon; return icon end
  return b.icon
end

-- Whether you can cast this buff yourself (only spells of your own class are checked).
function ns.KnowsBuff(key)
  local b = ns.BUFFS[key]
  if b.class ~= ns.myClass then return false end
  if knownCache[key] == nil then
    local known = false
    for _, id in ipairs(b.ids) do
      if (IsPlayerSpell and Read("boolean", IsPlayerSpell, id))
          or (C_SpellBook and Read("boolean", C_SpellBook.IsSpellKnown, id)) then
        known = true
        break
      end
    end
    knownCache[key] = known
  end
  return knownCache[key]
end

function ns.SpellsChanged() wipe(knownCache) end

-- "A", "A and B", "A, B and C"
function ns.JoinNames(keys)
  local names = {}
  for i, key in ipairs(keys) do names[i] = ns.BuffName(key) end
  if #names <= 1 then return names[1] or "" end
  return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- A message from a template: {buff} = the buff name(s), {name} = the player's first name.
function ns.Fill(template, keys, first)
  local buffs = ns.JoinNames(keys)
  local msg = (template or ""):gsub("{buff}", function() return buffs end)
  msg = msg:gsub("{name}", function() return first or "" end)
  msg = msg:gsub(" +([!?,.])", "%1"):gsub("  +", " "):match("^%s*(.-)%s*$")
  if #msg > 255 then msg = msg:sub(1, 255) end
  return msg
end

-- ---------------------------------------------------------------- settings

local function DefaultEnabled(key)
  local b = ns.BUFFS[key]
  if b.off then return false end
  if b.serves == "mana" then return ns.MANA_USERS[ns.myClass] == true end
  if b.serves == "physical" then return ns.PHYSICAL[ns.myClass] == true end
  return true
end

local function DefaultOrder(class)
  local list = Copy(ns.CLASS_BUFFS[class])
  if class == "PALADIN" and ns.MIGHT_FIRST[ns.myClass] then
    list[1], list[2] = "might", "wisdom"
  end
  return list
end

-- Per character: which buffs to ask for, and each class's order (= priority).
function ns.FixChar(c)
  c.enabled = type(c.enabled) == "table" and c.enabled or {}
  c.order = type(c.order) == "table" and c.order or {}
  for _, class in ipairs(ns.CLASS_ORDER) do
    local have, list = {}, {}
    for _, key in ipairs(type(c.order[class]) == "table" and c.order[class] or {}) do
      local b = ns.BUFFS[key]
      if b and b.class == class and not have[key] then have[key] = true; list[#list + 1] = key end
    end
    for _, key in ipairs(DefaultOrder(class)) do
      if not have[key] then list[#list + 1] = key end -- buffs added by a later version
    end
    c.order[class] = list
    for _, key in ipairs(list) do
      if c.enabled[key] == nil then c.enabled[key] = DefaultEnabled(key) end
    end
  end
  return c
end

function ns.ResetBuffs(class)
  local c = ns.char
  c.order[class] = DefaultOrder(class)
  for _, key in ipairs(c.order[class]) do c.enabled[key] = DefaultEnabled(key) end
  ns.Changed()
end

function ns.ResetSettings()
  local keep = { minimap = ns.db.minimap }
  wipe(ns.db)
  for k, v in pairs(ns.DEFAULTS) do ns.db[k] = Copy(v) end
  ns.db.minimap = keep.minimap
  ns.Changed()
end

function ns.Set(key, value)
  ns.db[key] = value
  ns.Changed()
end

function ns.MoveInOrder(class, index, delta)
  local list = ns.char.order[class]
  local j = index + delta
  if not list or j < 1 or j > #list then return end
  list[index], list[j] = list[j], list[index]
  ns.Changed()
end

-- ---------------------------------------------------------------- auras

-- Your buffs this addon knows: key -> { expires = time (0 = no end), source = unit token }.
-- nil while the client hides your auras (combat on Forever).
function ns.ScanPlayer()
  local out = {}
  local function Add(id, expires, source)
    local key = ns.BY_ID[id]
    if not key then return end
    local prev = out[key]
    if not prev or expires == 0 or (prev.expires ~= 0 and expires > prev.expires) then
      out[key] = { expires = expires, source = source }
    end
  end
  if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
    for i = 1, 255 do
      local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
      if not ok then return nil end
      if not a then break end
      local id = Plain(a.spellId, "number")
      if not id then return nil end
      Add(id, Plain(a.expirationTime, "number") or 0, Plain(a.sourceUnit, "string"))
    end
    return out
  end
  if UnitBuff then
    for i = 1, 40 do
      local ok, name, _, _, _, _, expires, source, _, _, id = pcall(UnitBuff, "player", i)
      if not ok then return nil end
      if not name then break end
      id = Plain(id, "number")
      if not id then return nil end
      Add(id, Plain(expires, "number") or 0, Plain(source, "string"))
    end
    return out
  end
  return nil
end

-- ---------------------------------------------------------------- who can buff you

-- A player who could buff you: { unit, name, first, class, level }, or nil and why not.
function ns.UnitInfo(unit)
  if not unit or not Read("boolean", UnitExists, unit) then return nil, "none" end
  if not Read("boolean", UnitIsPlayer, unit) then return nil, "npc" end
  if Read("boolean", UnitIsUnit, unit, "player") then return nil, "self" end
  local mine, theirs = Read("string", UnitFactionGroup, "player"), Read("string", UnitFactionGroup, unit)
  if mine and theirs and mine ~= theirs then return nil, "enemy" end
  if UnitIsConnected and Read("boolean", UnitIsConnected, unit) == false then return nil, "offline" end
  local ok, _, class = pcall(UnitClass, unit)
  class = ok and Plain(class, "string") or nil
  if not class or not ns.CLASS_BUFFS[class] then return nil, "class", class end
  local name = ns.UnitFullName(unit)
  if not name then return nil, "name" end
  return {
    unit = unit, name = name, first = ns.FirstName(name), class = class,
    level = Read("number", UnitLevel, unit) or 0,
  }
end

-- Whether this buff belongs on the list for that player at all (settings, levels, own spells).
function ns.Usable(key, info, myLevel)
  local b = ns.BUFFS[key]
  local db = ns.db
  if db.levelGate and info.level > 0 and info.level < b.level then return false end
  if myLevel < b.level - 10 then return false end
  if db.hideOwn and not b.perCaster and ns.KnowsBuff(key) then return false end
  return true
end

-- The best rank of a buff that player can put on you. A caster knows the ranks up to their level,
-- and you can receive a rank from its level - 10 on. Returns the rank you would get, the number of
-- ranks, and the best rank the caster knows (higher than the first when your level limits it).
function ns.RankFor(key, casterLevel, myLevel)
  local b = ns.BUFFS[key]
  local ranks = b.ranks or { b.level }
  if not casterLevel or casterLevel <= 0 then casterLevel = math.huge end -- unknown: assume max
  myLevel = myLevel or Read("number", UnitLevel, "player") or 1
  local got, known = 0, 0
  for i, lvl in ipairs(ranks) do
    if lvl <= casterLevel then
      known = i
      if lvl - 10 <= myLevel then got = i end
    end
  end
  return got, #ranks, known
end

-- The buffs that player could give you, in your order, each { key, state, left, rank, ranks, known }:
-- state "missing", "low" (runs out soon, counts as missing) or "active". Plus the missing count.
function ns.BuffsFor(info, auras, all)
  local db, char = ns.db, ns.char
  local myLevel = Read("number", UnitLevel, "player") or 1
  auras = auras or ns.ScanPlayer() or {}
  local now = ns.Now()
  local list, missing = {}, 0
  for _, key in ipairs(char.order[info.class] or {}) do
    if (all or char.enabled[key]) and ns.Usable(key, info, myLevel) then
      local a, state, left = auras[key], "missing", nil
      if a then
        left = a.expires == 0 and math.huge or (a.expires - now)
        state = left > db.refreshMinutes * 60 and "active" or "low"
      end
      if state ~= "active" then missing = missing + 1 end
      local rank, ranks, known = ns.RankFor(key, info.level, myLevel)
      list[#list + 1] = { key = key, state = state, left = left, enabled = char.enabled[key],
                          rank = rank, ranks = ranks, known = known }
    end
  end
  return list, missing
end

-- What the hotkey asks for: a Paladin the first missing blessing (one per Paladin), everyone else
-- every missing buff in one whisper.
function ns.PickKeys(list)
  local keys = {}
  for _, e in ipairs(list) do
    if e.state ~= "active" and e.enabled ~= false then
      keys[#keys + 1] = e.key
      if ns.BUFFS[e.key].perCaster then break end
    end
  end
  return keys
end

-- ---------------------------------------------------------------- whispers

ns.asked = {}   -- "name:key" -> time of the last request
ns.pending = {} -- key -> { name, first, t }: waiting for that buff to arrive

function ns.ChatLocked()
  local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
  if type(fn) ~= "function" then return false end
  local ok, value = pcall(fn)
  return not ok or Plain(value, "boolean") ~= false
end

local function Sender()
  return (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
end

function ns.CooldownLeft(name, key)
  local t = ns.asked[name:lower() .. ":" .. key]
  if not t then return 0 end
  local left = ns.db.cooldown - (ns.Now() - t)
  return left > 0 and left or 0
end

-- Whisper `info`'s player for these buffs. force = ignore the per-player cooldown.
function ns.Ask(info, keys, force)
  if not info or not keys or #keys == 0 then return false end
  if not force then
    local fresh, wait = {}, 0
    for _, key in ipairs(keys) do
      local left = ns.CooldownLeft(info.name, key)
      if left <= 0 then fresh[#fresh + 1] = key elseif left > wait then wait = left end
    end
    if #fresh == 0 then
      ns.Print(("You just asked %s (again in %d s). Shift-click asks anyway."):format(info.first, math.ceil(wait)))
      return false
    end
    keys = fresh
  end
  if ns.ChatLocked() then
    ns.Print("Whispers are blocked right now (chat lockdown in combat or in an instance). Try again in a moment.")
    return false
  end
  local send = Sender()
  if not send then return false end
  local msg = ns.Fill(ns.db.askText, keys, info.first)
  if msg == "" then msg = ns.Fill(ns.DEFAULTS.askText, keys, info.first) end
  local ok, result = pcall(send, msg, "WHISPER", nil, info.name)
  if not ok or result == false then
    ns.Print("Couldn't whisper " .. info.name .. ".")
    return false
  end
  local now = ns.Now()
  for _, key in ipairs(keys) do
    ns.asked[info.name:lower() .. ":" .. key] = now
    ns.pending[key] = { name = info.name, first = info.first, t = now }
  end
  if ns.db.confirm then
    ns.Print(("Asked %s for %s."):format(ns.ClassColored(info.name, info.class), ns.JoinNames(keys)))
  end
  ns.Changed()
  return true
end

-- The hotkey, /buffme and the menu: ask a unit for what you are missing.
function ns.AskUnit(unit, force)
  local info, why = ns.UnitInfo(unit or "target")
  if not info then
    if why == "class" then
      ns.Print("That class has no buff to ask for (Paladin, Priest, Mage, Druid, Warlock or Shaman).")
    elseif why == "offline" then
      ns.Print("That player is offline.")
    else
      ns.Print("Target a friendly player first.")
    end
    return false
  end
  local list = ns.BuffsFor(info)
  if #list == 0 then
    ns.Print(info.first .. " has no buff on your list (" .. GREY .. "/askbuff|r to pick buffs).")
    return false
  end
  local keys = ns.PickKeys(list)
  if #keys == 0 then
    ns.Print("You already have everything " .. info.first .. " can give you.")
    return false
  end
  return ns.Ask(info, keys, force)
end

-- ---------------------------------------------------------------- thank-you

local lastAuras
local thanksQueue, thanksDue = {}, false

local function FlushThanks()
  thanksDue = false
  local queue = thanksQueue
  thanksQueue = {}
  local send = Sender()
  if not send or ns.ChatLocked() then return end
  for name, e in pairs(queue) do
    local text = ns.db.thanksText
    if text and text:find("%S") then
      table.sort(e.keys, function(a, b) return ns.SortIndex(a) < ns.SortIndex(b) end)
      pcall(send, ns.Fill(text, e.keys, e.first), "WHISPER", nil, name)
    end
  end
end

-- A short wait, so two buffs from one player (Fortitude + Spirit) get one thank-you.
local function QueueThanks(p, key)
  if not ns.db.autoThanks then return end
  local e = thanksQueue[p.name]
  if not e then e = { first = p.first, keys = {} }; thanksQueue[p.name] = e end
  e.keys[#e.keys + 1] = key
  if not thanksDue then
    thanksDue = true
    C_Timer.After(1.5, function() ns.Safe("thanks", FlushThanks) end)
  end
end

function ns.SortIndex(key)
  local b = ns.BUFFS[key]
  for i, k in ipairs(ns.char.order[b.class] or {}) do if k == key then return i end end
  return 99
end

-- Your auras changed: a buff you asked for that is new (or renewed) gets its thank-you, unless
-- the aura says someone else cast it.
function ns.AurasChanged()
  local auras = ns.ScanPlayer()
  if not auras then return end
  local prev = lastAuras
  lastAuras = auras
  if not prev then return end
  local now = ns.Now()
  for key, p in pairs(ns.pending) do
    if now - p.t > PENDING_FOR then ns.pending[key] = nil end
  end
  for key, a in pairs(auras) do
    local p = ns.pending[key]
    local old = prev[key]
    local fresh = not old or (a.expires ~= 0 and old.expires ~= 0 and a.expires > old.expires + 5)
    if p and fresh then
      ns.pending[key] = nil
      local from = a.source and ns.UnitFullName(a.source)
      if not from or from == p.name then QueueThanks(p, key) end
    end
  end
end

-- ---------------------------------------------------------------- refresh fan-out

local listeners = {}
function ns.OnChanged(fn) listeners[#listeners + 1] = fn end
function ns.Changed()
  for _, fn in ipairs(listeners) do ns.Safe("refresh", fn) end
end

-- For events that come in bursts (nameplates, mouseover, roster): one refresh a moment later.
local soon = false
function ns.ChangedSoon()
  if soon then return end
  soon = true
  C_Timer.After(0.25, function() soon = false; ns.Changed() end)
end

-- ---------------------------------------------------------------- slash commands

local function Help()
  ns.Print("commands:")
  print("  /askbuff " .. GREY .. "- settings window|r")
  print("  /buffme " .. GREY .. "- ask your target (same as the key binding)|r")
  print("  /askbuff bar " .. GREY .. "- request bar on / off|r")
  print("  /askbuff move " .. GREY .. "- show the bar to drag it|r")
  print("  /askbuff clear " .. GREY .. "- forget the players on the bar|r")
  print("  /askbuff minimap " .. GREY .. "- minimap button on / off|r")
  print("  /askbuff reset " .. GREY .. "- texts and options back to default|r")
end

function ns.Slash(msg)
  local cmd = (msg or ""):lower():match("^%s*(%S*)")
  if cmd == "" or cmd == "options" or cmd == "config" then
    if ns.Options then ns.Options:Toggle() end
  elseif cmd == "ask" then
    ns.AskUnit("target", false)
  elseif cmd == "bar" then
    ns.Set("showBar", not ns.db.showBar)
    ns.Print("request bar " .. (ns.db.showBar and "|cff00ff00on|r" or "|cffff5555off|r"))
  elseif cmd == "move" then
    if ns.Bar then ns.Bar:SetMoving(not ns.Bar.moving) end
  elseif cmd == "clear" then
    if ns.Nearby then ns.Nearby:Clear() end
    ns.Changed()
  elseif cmd == "minimap" then
    if ns.MinimapButton then ns.MinimapButton:Toggle() end
  elseif cmd == "reset" then
    ns.ResetSettings()
    ns.Print("texts and options reset (your buff choices are kept).")
  else
    Help()
  end
end

SLASH_ASKBUFF1 = "/askbuff"
SlashCmdList.ASKBUFF = function(msg) ns.Safe("command", ns.Slash, msg) end
SLASH_ASKBUFFME1 = "/buffme"
SlashCmdList.ASKBUFFME = function() ns.Safe("ask", ns.AskUnit, "target", false) end

-- Key bindings (Bindings.xml)
BINDING_HEADER_ASKBUFF = "Ask Buff"
BINDING_NAME_ASKBUFF_ASK = "Ask target for a buff"
BINDING_NAME_ASKBUFF_OPTIONS = "Ask Buff settings"
function AskBuff_AskTarget() ns.Safe("ask", ns.AskUnit, "target", false) end
function AskBuff_ToggleOptions() if ns.Options then ns.Safe("options", ns.Options.Toggle, ns.Options) end end

-- ---------------------------------------------------------------- events

local ev = CreateFrame("Frame")
ns.eventFrame = ev

local function Init()
  AskBuffDB = type(AskBuffDB) == "table" and AskBuffDB or {}
  for k, v in pairs(ns.DEFAULTS) do
    if AskBuffDB[k] == nil then AskBuffDB[k] = Copy(v) end
  end
  ns.db = AskBuffDB
  -- 1.3.0: the bar shows only who is in sight; 1.1/1.2 saved a 2 minute memory as the default.
  if (AskBuffDB.version or 1) < 2 then AskBuffDB.forgetMinutes = 0 end
  AskBuffDB.version = 2
  local ok, _, class = pcall(UnitClass, "player")
  ns.myClass = ok and Plain(class, "string") or "WARRIOR"
  AskBuffCharDB = ns.FixChar(type(AskBuffCharDB) == "table" and AskBuffCharDB or {})
  ns.char = AskBuffCharDB
end

ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, unit)
  if event == "PLAYER_LOGIN" then
    Init()
    lastAuras = ns.ScanPlayer()
    if self.RegisterUnitEvent then
      self:RegisterUnitEvent("UNIT_AURA", "player")
    else
      self:RegisterEvent("UNIT_AURA")
    end
    for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "UNIT_LEVEL", "UNIT_CONNECTION",
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "GROUP_ROSTER_UPDATE" }) do
      self:RegisterEvent(e)
    end
    pcall(self.RegisterEvent, self, "UNIT_IN_RANGE_UPDATE") -- a group member walks in or out of range
    if ns.MinimapButton then ns.Safe("minimap setup", ns.MinimapButton.Setup, ns.MinimapButton) end
    ns.Changed()
  elseif event == "UNIT_AURA" then
    if unit ~= "player" then return end
    ns.Safe("aura scan", ns.AurasChanged)
    ns.Changed()
  elseif event == "UNIT_LEVEL" or event == "UNIT_CONNECTION" or event == "NAME_PLATE_UNIT_ADDED"
      or event == "NAME_PLATE_UNIT_REMOVED" or event == "GROUP_ROSTER_UPDATE" or event == "UNIT_IN_RANGE_UPDATE" then
    ns.ChangedSoon()
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    -- PLAYER_REGEN_DISABLED comes just before the combat lockdown: the last moment the bar can
    -- still let go of its secure target button.
    ns.inCombat = event == "PLAYER_REGEN_DISABLED"
    ns.Changed()
  elseif event == "SPELLS_CHANGED" then
    ns.SpellsChanged()
    ns.Changed()
  else
    ns.Changed()
  end
end)
