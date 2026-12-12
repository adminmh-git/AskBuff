-- Ask Buff - the bar: a small movable window (in the spirit of RestedXP's Active Targets) that lists
-- the players around you who can buff you. One row per player: portrait, name, and the buffs they
-- could give you.
--   Click a buff icon -> whisper them for that buff
--   Click the name    -> whisper them for what you are missing (a Paladin: the first blessing)
--   Shift-click       -> ask again although you just did
-- A click also targets that player (setting "Clicking also targets the player"), so you can buff
-- them back.
-- Buffs you already have are dimmed, with a check and the time left; the small number is the rank
-- you would get. The framed icons are what a click on the name asks for. The players who give you
-- the highest rank stand on top; your target's row is highlighted.
local ADDON, ns = ...

-- ================================================================ nearby players
-- Who is around: the players who could buff you.
-- Only players in sight (each pass): your target, group members in range, and the friendly player
-- nameplates (shown when the game's "friendly players" nameplates are on, so their range is the
-- nameplate range). Whoever drops out of sight leaves the bar at once, unless the setting "Keep
-- players out of sight for" asks to keep them a few minutes (faded; a whisper reaches them anyway).
local Nearby = { list = {} } -- lower-case name -> { name, first, class, level, seen, unit, source }
ns.Nearby = Nearby

-- Lower = listed first.
local RANK = { target = 1, group = 2, nameplate = 3 }
Nearby.RANK = RANK

local function Touch(unit, source, now)
  local info = ns.UnitInfo(unit)
  if not info then return end
  local key = info.name:lower()
  local e = Nearby.list[key]
  if not e then
    e = { name = info.name, first = info.first, class = info.class }
    Nearby.list[key] = e
  end
  if info.level > 0 then e.level = info.level end
  e.level = e.level or 0
  e.seen = now
  if not e.unit or RANK[source] < RANK[e.source] then e.unit, e.source = unit, source end
end

-- A group member counts while in range (about 40 yards). WoW Forever may hide UnitInRange's answer
-- (a secret value); then "visible" (about 100 yards) decides.
local function GroupMemberNear(unit)
  local near = ns.Read("boolean", UnitInRange, unit)
  if near == nil then near = ns.Read("boolean", UnitIsVisible, unit) end
  return near ~= false
end

local function TouchGroup(unit, now)
  if ns.Read("boolean", UnitExists, unit) and GroupMemberNear(unit) then Touch(unit, "group", now) end
end

local function InGroup(kind)
  local fn = kind == "raid" and IsInRaid or IsInGroup
  return fn and ns.Read("boolean", fn) or false
end

function Nearby:Scan()
  local now = ns.Now()
  for _, e in pairs(self.list) do e.unit, e.source = nil, nil end
  Touch("target", "target", now)
  local wide = ns.db.scanNearby
  if wide then
    if InGroup("raid") then
      for i = 1, 40 do TouchGroup("raid" .. i, now) end
    elseif InGroup("party") then
      for i = 1, 4 do TouchGroup("party" .. i, now) end
    end
    for i = 1, 40 do Touch("nameplate" .. i, "nameplate", now) end
  end
  local forget = (ns.db.forgetMinutes or 0) * 60
  for key, e in pairs(self.list) do
    if not e.unit and (not wide or forget <= 0 or now - e.seen > forget) then self.list[key] = nil end
  end
end

function Nearby:Clear() wipe(self.list) end

-- Target first, then group, then the rest by when they were last seen.
function Nearby:Sorted()
  local out = {}
  for _, e in pairs(self.list) do out[#out + 1] = e end
  table.sort(out, function(a, b)
    local ra, rb = RANK[a.source] or 9, RANK[b.source] or 9
    if ra ~= rb then return ra < rb end
    if a.seen ~= b.seen then return a.seen > b.seen end
    return a.name < b.name
  end)
  return out
end

-- Whether the game shows friendly player nameplates (else only target/group/mouseover are found).
function Nearby.FriendlyPlatesOn()
  local get = C_CVar and C_CVar.GetCVarBool
  if type(get) ~= "function" then return nil end
  for _, cvar in ipairs({ "nameplateShowFriendlyPlayers", "nameplateShowFriends" }) do
    local ok, v = pcall(get, cvar)
    if ok and ns.Plain(v, "boolean") == true then return true end
  end
  return false
end

-- ================================================================ the bar
local Skin = ns.Skin
local Bar = { rows = {} }
ns.Bar = Bar

local PAD, TITLE_H, ROW_H, ROW_GAP = 6, 16, 28, 2
local PORTRAIT, ICON, GAP = 24, 22, 3
local NAME_MIN, NAME_MAX = 46, 110
local GREY = "|cff9d9d9d"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 14,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- What the bar shows in move mode when nobody is around (made-up players).
local SAMPLE = {
  { info = { sample = true, name = "Bren Harrow", first = "Bren", class = "PALADIN", level = 60 },
    list = { { key = "wisdom", state = "missing", rank = 6, ranks = 6, known = 6 },
             { key = "might", state = "active", left = 1800, rank = 7, ranks = 7, known = 7 },
             { key = "kings", state = "missing", rank = 1, ranks = 1, known = 1 } } },
  { info = { sample = true, name = "Aldric Stone", first = "Aldric", class = "PRIEST", level = 60 },
    list = { { key = "fort", state = "missing", rank = 6, ranks = 6, known = 6 },
             { key = "spirit", state = "missing", rank = 4, ranks = 4, known = 4 } } },
}

function ns.FormatLeft(left)
  if not left or left == math.huge then return "" end
  if left >= 3600 then return math.floor(left / 3600) .. "h" end
  if left >= 60 then return math.floor(left / 60) .. "m" end
  return math.max(0, math.floor(left)) .. "s"
end
local FormatLeft = ns.FormatLeft

local function HideTooltip() GameTooltip:Hide() end
local function Shift() return IsShiftKeyDown() and true or false end
local function Locked() return (InCombatLockdown and InCombatLockdown()) and true or false end

-- ---------------------------------------------------------------- targeting on click
-- Targeting is a protected action: only a secure button can do it, and only on your click. One
-- invisible secure button moves over the row or icon under the mouse. Your click targets the
-- player (by unit while they are in sight, else "/targetexact <name>") and then runs the row's or
-- icon's own action. The button hangs off UIParent, not the bar: a secure child would make the bar
-- protected, and then it could not be hidden in combat. It lets go when combat starts (the bar
-- does that at PLAYER_REGEN_DISABLED, the last moment it may); in combat a click only whispers.
-- Same pattern as CraftersJournal's row mark button, which works on WoW Forever.
local hover

local function ReleaseHover()
  if not hover or Locked() then return end
  if hover.owner and hover.owner.UnlockHighlight then hover.owner:UnlockHighlight() end
  hover.owner = nil
  hover:ClearAllPoints()
  hover:Hide()
end
Bar.ReleaseHover = ReleaseHover

local function OwnerInfo(owner)
  local data = owner.data or (owner.row and owner.row.data)
  return data and data.info
end

local function SetTargetAttributes(info)
  if info.unit and ns.UnitFullName(info.unit) == info.name then
    hover:SetAttribute("type", "target")
    hover:SetAttribute("unit", info.unit)
    hover:SetAttribute("macrotext", nil)
  else
    hover:SetAttribute("type", "macro")
    hover:SetAttribute("unit", nil)
    hover:SetAttribute("macrotext", "/targetexact " .. info.name)
  end
end

-- owner = a row (covered up to `width`, the name part) or an icon (covered whole).
local function Hover(owner, width)
  if Locked() or ns.inCombat or not ns.db.targetOnClick then return end
  local info = OwnerInfo(owner)
  if not info or info.sample then return end
  if not hover then
    hover = CreateFrame("Button", "AskBuffTargetButton", UIParent, "SecureActionButtonTemplate")
    -- down and up, as the game's "cast on key down" option wants; the own action runs on up
    hover:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp")
    hover:HookScript("PostClick", function(self, button, down)
      if down or not self.owner then return end
      ns.Safe("bar click", self.owner.action, self.owner, button)
    end)
    hover:SetScript("OnEnter", function(self)
      if self.owner and self.owner.tooltip then ns.Safe("bar tooltip", self.owner.tooltip, self.owner) end
    end)
    hover:SetScript("OnLeave", function()
      GameTooltip:Hide()
      ReleaseHover()
    end)
  end
  if hover.owner and hover.owner ~= owner and hover.owner.UnlockHighlight then hover.owner:UnlockHighlight() end
  hover.owner = owner
  hover:SetFrameStrata(owner:GetFrameStrata())
  hover:SetFrameLevel(owner:GetFrameLevel() + 5)
  hover:ClearAllPoints()
  hover:SetPoint("TOPLEFT", owner, "TOPLEFT", 0, 0)
  if width then
    hover:SetPoint("BOTTOMRIGHT", owner, "BOTTOMLEFT", width, 0)
  else
    hover:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", 0, 0)
  end
  SetTargetAttributes(info)
  hover:Show()
  if owner.LockHighlight then owner:LockHighlight() end
end

-- After a refresh the row under the button may show someone else now: follow it.
local function RetargetHover()
  if not hover or not hover.owner or Locked() then return end
  local owner = hover.owner
  local info = owner:IsVisible() and OwnerInfo(owner)
  if info and not info.sample and ns.db.targetOnClick then
    SetTargetAttributes(info)
  else
    ReleaseHover()
  end
end

-- ---------------------------------------------------------------- widgets

local function NewIcon(row)
  local b = CreateFrame("Button", nil, row)
  b:SetSize(ICON, ICON)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.ring = b:CreateTexture(nil, "BACKGROUND") -- framed = what a click on the name asks for
  b.ring:SetPoint("TOPLEFT", -2, 2)
  b.ring:SetPoint("BOTTOMRIGHT", 2, -2)
  Skin.Tinted(b.ring, 0.95)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  Skin.Apply("Icon", b.icon, b)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  if b.cd.SetHideCountdownNumbers then b.cd:SetHideCountdownNumbers(true) end
  b.check = b:CreateTexture(nil, "OVERLAY")
  b.check:SetSize(12, 12)
  b.check:SetPoint("TOPRIGHT", 3, 3)
  b.check:SetTexture(CHECK)
  b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.time:SetPoint("BOTTOM", 0, 1)
  b.rankText = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.rankText:SetPoint("TOPLEFT", 1, -1)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b.action = function(self, button) Bar:ClickIcon(self, button) end
  b.tooltip = function(self) Bar:IconTooltip(self) end
  b:SetScript("OnClick", function(self, button) ns.Safe("bar click", self.action, self, button) end)
  b:SetScript("OnEnter", function(self)
    ns.Safe("bar tooltip", self.tooltip, self)
    ns.Safe("target button", Hover, self)
  end)
  b:SetScript("OnLeave", HideTooltip)
  return b
end

local function NewRow(f)
  local r = CreateFrame("Button", nil, f)
  r:SetHeight(ROW_H)
  r:RegisterForClicks("LeftButtonUp")
  r.bg = r:CreateTexture(nil, "BACKGROUND") -- your target's row
  r.bg:SetAllPoints()
  Skin.Tinted(r.bg, 0.16)
  r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
  Skin.Apply("Highlight", r, 0.06)
  r.portrait = r:CreateTexture(nil, "ARTWORK")
  r.portrait:SetSize(PORTRAIT, PORTRAIT)
  r.portrait:SetPoint("LEFT", 2, 0)
  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.name:SetPoint("TOPLEFT", r.portrait, "TOPRIGHT", 5, -1)
  r.name:SetJustifyH("LEFT")
  Skin.Apply("Font", r.name)
  r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
  r.sub:SetJustifyH("LEFT")
  Skin.Apply("Hint", r.sub)
  r.icons = {}
  r.action = function(self) Bar:ClickRow(self) end
  r.tooltip = function(self) Bar:RowTooltip(self) end
  r:SetScript("OnClick", function(self, button) ns.Safe("bar click", self.action, self, button) end)
  r:SetScript("OnEnter", function(self)
    ns.Safe("bar tooltip", self.tooltip, self)
    ns.Safe("target button", Hover, self, self.nameWidth)
  end)
  r:SetScript("OnLeave", HideTooltip)
  return r
end

function Bar:Build()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "AskBuffBar", UIParent, "BackdropTemplate")
  self.frame = f
  f:SetSize(140, 60)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(s) if Bar.moving or not ns.db.locked then s:StartMoving() end end)
  f:SetScript("OnDragStop", function(s) s:StopMovingOrSizing(); Bar:SavePosition() end)
  if f.SetBackdrop then
    f:SetBackdrop(BACKDROP)
    f:SetBackdropColor(0, 0, 0, 0.8)
    f:SetBackdropBorderColor(0.45, 0.45, 0.45, 1)
  end
  Skin.Apply("Panel", f)

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetPoint("TOPLEFT", PAD + 1, -PAD)
  f.title:SetJustifyH("LEFT")
  Skin.Apply("Font", f.title)

  f.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  f.empty:SetPoint("TOPLEFT", PAD + 1, -(PAD + TITLE_H + 2))
  f.empty:SetText("Nobody around can buff you.")
  Skin.Apply("Hint", f.empty)

  local cog = CreateFrame("Button", nil, f)
  cog:SetSize(13, 13)
  cog:SetPoint("TOPRIGHT", -PAD + 1, -PAD + 1)
  cog.tex = cog:CreateTexture(nil, "ARTWORK")
  cog.tex:SetAllPoints()
  cog.tex:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
  cog.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  cog:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  cog:SetScript("OnClick", function()
    if Bar.moving then Bar:SetMoving(false) end
    ns.Options:Toggle()
  end)
  cog:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Ask Buff settings")
    GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", HideTooltip)
  f.cog = cog

  f:SetScript("OnHide", function() Bar:StopTicker() end)
  f:Hide()
  self:RestorePosition()
  self:ApplyScale()
  return f
end

-- ---------------------------------------------------------------- position, scale, move mode

function Bar:RestorePosition()
  local f, p = self.frame, ns.db.barPos
  if not f then return end
  f:ClearAllPoints()
  if type(p) == "table" and p[1] then
    f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, -170)
  end
end

function Bar:SavePosition()
  local p, _, rp, x, y = self.frame:GetPoint()
  if p then ns.db.barPos = { p, rp, x, y } end
end

function Bar:ResetPosition()
  ns.db.barPos = nil
  self:RestorePosition()
end

function Bar:ApplyScale()
  if self.frame then self.frame:SetScale(ns.db.scale or 1) end
end

function Bar:SetMoving(on)
  self.moving = on and true or false
  if self.moving then ns.Print("drag the bar where you want it, then click Done (or /askbuff move).") end
  ns.Changed()
end

-- ---------------------------------------------------------------- content

function Bar:StartTicker()
  if not self.ticker and C_Timer and C_Timer.NewTicker then
    self.ticker = C_Timer.NewTicker(5, function() ns.Safe("bar", Bar.Refresh, Bar) end)
  end
end

function Bar:StopTicker()
  if self.ticker then self.ticker:Cancel(); self.ticker = nil end
end

function Bar:Hide()
  self.data = nil
  ReleaseHover()
  if self.frame then self.frame:Hide() end
  self:StopTicker()
end

local function InCombat()
  return ns.inCombat or Locked()
end

-- How good a player's buff is for you: the rank you would get of the buff a click on their name
-- asks for (or of the first buff shown, when you have everything), as a share of that buff's ranks.
local function Score(list)
  local keys = ns.PickKeys(list)
  local key = keys[1] or (list[1] and list[1].key)
  for _, e in ipairs(list) do
    if e.key == key then return (e.rank or 0) / math.max(e.ranks or 1, 1) end
  end
  return 0
end

-- The rows: { info = player, list = buffs (see ns.BuffsFor) }, at most db.maxRows. Highest rank
-- first, then higher level, then target, group, the rest (last seen first).
function Bar:Collect()
  local db = ns.db
  ns.Nearby:Scan()
  local auras = ns.ScanPlayer() or {}
  local rows = {}
  for i, e in ipairs(ns.Nearby:Sorted()) do
    local list, missing = ns.BuffsFor(e, auras)
    if not db.showActive then
      local keep = {}
      for _, x in ipairs(list) do if x.state ~= "active" then keep[#keep + 1] = x end end
      list = keep
    end
    if #list > 0 and (not db.onlyMissing or missing > 0) then
      rows[#rows + 1] = { info = e, list = list, score = Score(list), order = i }
    end
  end
  table.sort(rows, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    local la, lb = a.info.level or 0, b.info.level or 0
    if la ~= lb then return la > lb end
    return a.order < b.order
  end)
  for i = #rows, (db.maxRows or 6) + 1, -1 do rows[i] = nil end
  return rows
end

function Bar:Refresh()
  if not ns.db or not ns.char then return end
  local db = ns.db
  local rows
  if self.moving then
    rows = self:Collect()
    if #rows == 0 then rows = SAMPLE end
  else
    if InCombat() then ReleaseHover() end
    if not db.showBar or (db.hideInCombat and InCombat()) then return self:Hide() end
    rows = self:Collect()
    if #rows == 0 and db.hideEmpty then return self:Hide() end
  end
  self:Build()
  self.data = rows
  self:Layout(rows)
  self.frame:Show()
  self:StartTicker()
end

local function SetPortrait(tex, info)
  local unit = info.unit
  if unit and SetPortraitTexture and ns.UnitFullName(unit) == info.name then
    tex:SetTexCoord(0, 1, 0, 1)
    if pcall(SetPortraitTexture, tex, unit) then return end
  end
  tex:SetTexture(ns.CLASS_ICON[info.class])
  tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
end

local SOURCE_TEXT = { target = "target", group = "group", nameplate = "nearby" }

local function SubText(info)
  local lvl = (info.level and info.level > 0) and tostring(info.level) or "??"
  local where = SOURCE_TEXT[info.source]
  if not where and info.seen then
    where = ns.FormatLeft(ns.Now() - info.seen) .. " ago"
  end
  if info.sample then where = "sample" end
  return lvl .. (where and ("  " .. where) or "")
end

function Bar:Layout(rows)
  local f = self.frame
  f.title:SetText(self.moving and ("Ask Buff  " .. GREY .. "drag to move|r") or "Ask Buff")
  f.empty:SetShown(#rows == 0)

  -- name column as wide as the longest name (within limits)
  local nameW = NAME_MIN
  for i, data in ipairs(rows) do
    local r = self.rows[i]
    if not r then r = NewRow(f); self.rows[i] = r end
    r.name:SetText(ns.ClassColored(data.info.first, data.info.class))
    r.sub:SetText(SubText(data.info))
    nameW = math.max(nameW, r.name:GetStringWidth() + 4, r.sub:GetStringWidth() + 4)
  end
  nameW = math.min(nameW, NAME_MAX)

  local iconX = 2 + PORTRAIT + 5 + nameW + 4
  for i = 1, #rows do self.rows[i].nameWidth = iconX - 2 end
  local widest = 0
  for i, data in ipairs(rows) do
    local r, info = self.rows[i], data.info
    r.data = data
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -(PAD + TITLE_H + (i - 1) * (ROW_H + ROW_GAP)))
    r.name:SetWidth(nameW)
    r.sub:SetWidth(nameW)
    r.bg:SetShown(info.source == "target")
    if info.sample then
      r.portrait:SetTexture(ns.CLASS_ICON[info.class])
      r.portrait:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    else
      SetPortrait(r.portrait, info)
    end
    r.portrait:SetAlpha(info.unit and 1 or 0.6)

    local keys = info.sample and {} or ns.PickKeys(data.list)
    local framed = {}
    for _, k in ipairs(keys) do framed[k] = true end
    for j, e in ipairs(data.list) do
      local b = r.icons[j]
      if not b then b = NewIcon(r); r.icons[j] = b end
      b.entry, b.row = e, r
      b:ClearAllPoints()
      b:SetPoint("LEFT", r, "LEFT", iconX + (j - 1) * (ICON + GAP), 0)
      b.icon:SetTexture(ns.BuffIcon(e.key))
      local active = e.state == "active"
      b.icon:SetDesaturated(active)
      b.icon:SetAlpha(active and 0.5 or 1)
      b.check:SetShown(active)
      b.time:SetText(e.left and FormatLeft(e.left) or "")
      b.rankText:SetText((e.ranks or 1) > 1 and (e.rank or "") or "")
      b.ring:SetShown(framed[e.key] == true)
      local t = not info.sample and ns.asked[info.name:lower() .. ":" .. e.key]
      if t and ns.CooldownLeft(info.name, e.key) > 0 then
        b.cd:SetCooldown(t, ns.db.cooldown)
      elseif b.cd.Clear then
        b.cd:Clear()
      else
        b.cd:SetCooldown(0, 0)
      end
      b:Show()
    end
    for j = #data.list + 1, #r.icons do r.icons[j]:Hide() end
    local w = iconX + #data.list * (ICON + GAP) - GAP + 2
    r:SetWidth(w)
    widest = math.max(widest, w)
    r:Show()
  end
  for i = #rows + 1, #self.rows do self.rows[i]:Hide() end

  local titleW = f.title:GetStringWidth() + 30
  local emptyW = #rows == 0 and (f.empty:GetStringWidth() + PAD * 2 + 4) or 0
  for i = 1, #rows do self.rows[i]:SetWidth(math.max(widest, titleW - PAD * 2)) end
  f:SetWidth(math.max(PAD * 2 + widest, titleW, emptyW))
  local body = #rows > 0 and (#rows * (ROW_H + ROW_GAP) - ROW_GAP) or 16
  f:SetHeight(PAD * 2 + TITLE_H + body)
  RetargetHover()
end

-- ---------------------------------------------------------------- clicks

function Bar:ClickIcon(b, button)
  local data, e = b.row and b.row.data, b.entry
  if not data or not e then return end
  if button == "RightButton" then
    if self.moving then self:SetMoving(false) end
    ns.Options:Open("buffs", ns.BUFFS[e.key].class)
    return
  end
  if data.info.sample then return end
  ns.Ask(data.info, { e.key }, Shift())
end

function Bar:ClickRow(r)
  local data = r.data
  if not data or data.info.sample then return end
  local keys = ns.PickKeys(data.list)
  if #keys == 0 then
    ns.Print("You already have everything " .. data.info.first .. " can give you.")
    return
  end
  ns.Ask(data.info, keys, Shift())
end

-- ---------------------------------------------------------------- tooltips

local WHERE = { target = "Your target", group = "In your group", nameplate = "Nearby" }

function Bar:RowTooltip(r)
  local data = r.data
  if not data then return end
  local info = data.info
  GameTooltip:SetOwner(r, "ANCHOR_TOP")
  GameTooltip:AddLine(ns.ClassColored(info.name, info.class))
  local lvl = (info.level and info.level > 0) and ("Level " .. info.level .. " ") or ""
  GameTooltip:AddLine(lvl .. ns.ClassName(info.class), 1, 1, 1)
  if not info.sample then
    local where = WHERE[info.source] or ("Seen " .. FormatLeft(ns.Now() - (info.seen or ns.Now())) .. " ago")
    GameTooltip:AddLine(where, 0.6, 0.6, 0.6)
    local keys = ns.PickKeys(data.list)
    for _, e in ipairs(data.list) do
      if e.key == keys[1] and (e.ranks or 1) > 1 then
        GameTooltip:AddLine(("%s: rank %d of %d for you"):format(ns.BuffName(e.key), e.rank, e.ranks), 1, 0.82, 0)
      end
    end
    GameTooltip:AddLine(" ")
    if #keys > 0 then
      GameTooltip:AddLine("Click: " .. ns.Fill(ns.db.askText, keys, info.first), 1, 1, 1, true)
      GameTooltip:AddLine(GREY .. "Shift-click:|r ask again", 1, 1, 1)
      if ns.db.targetOnClick then GameTooltip:AddLine(GREY .. "A click also targets " .. info.first .. ".|r", 1, 1, 1) end
    else
      GameTooltip:AddLine("You have everything " .. info.first .. " can give you.", 0.5, 1, 0.5, true)
    end
  end
  GameTooltip:Show()
end

function Bar:IconTooltip(b)
  local e, data = b.entry, b.row and b.row.data
  if not e or not data then return end
  local info = data.info
  local buff = ns.BUFFS[e.key]
  GameTooltip:SetOwner(b, "ANCHOR_TOP")
  GameTooltip:AddLine(ns.BuffName(e.key))
  if e.state == "active" then
    GameTooltip:AddLine("You have it (" .. FormatLeft(e.left) .. " left).", 0.5, 1, 0.5)
  elseif e.state == "low" then
    GameTooltip:AddLine("Runs out soon (" .. FormatLeft(e.left) .. " left).", 1, 0.75, 0.3)
  else
    GameTooltip:AddLine("You don't have it.", 1, 0.5, 0.5)
  end
  if (e.ranks or 1) > 1 and e.rank then
    local line = ("Rank %d of %d for you"):format(e.rank, e.ranks)
    if e.known and e.known > e.rank and buff.ranks then
      line = line .. (" (%s knows rank %d: you need level %d)"):format(info.first, e.known, buff.ranks[e.known] - 10)
    end
    GameTooltip:AddLine(line, 1, 0.82, 0, true)
  end
  if buff.talent then
    GameTooltip:AddLine("A talent: not every " .. ns.ClassName(buff.class) .. " has it.", 0.6, 0.6, 0.6, true)
  end
  if buff.perCaster then
    GameTooltip:AddLine("A Paladin keeps only one of their blessings on you.", 0.6, 0.6, 0.6, true)
  end
  if not info.sample then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: " .. ns.Fill(ns.db.askText, { e.key }, info.first), 1, 1, 1, true)
    local left = ns.CooldownLeft(info.name, e.key)
    if left > 0 then
      GameTooltip:AddLine(("Asked %d s ago."):format(ns.db.cooldown - math.ceil(left)), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(GREY .. "Shift-click:|r ask again   " .. GREY .. "Right-click:|r buff settings", 1, 1, 1)
  end
  GameTooltip:Show()
end

ns.OnChanged(function()
  Bar:ApplyScale()
  Bar:Refresh()
end)
Skin.OnLooksChanged(function() Bar:Refresh() end)
