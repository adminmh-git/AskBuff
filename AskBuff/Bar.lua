-- Ask Buff - the request bar. It appears while you target a player who can buff you: one icon per
-- buff on your list for their class. Click = whisper them for it, Shift-click = ask even though you
-- just did, Right-click = the settings for that class. The framed icon is what the key binding
-- (and /buffme) would ask for; "All" asks for every missing buff in one whisper.
local ADDON, ns = ...
local Skin = ns.Skin
local Bar = { buttons = {} }
ns.Bar = Bar

local ICON, GAP, PAD, TITLE_H = 32, 4, 6, 16
local GREY = "|cff9d9d9d"
local CHECK = "Interface\\RaidFrame\\ReadyCheck-Ready"
local BACKDROP = {
  bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
  edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  tile = true, tileSize = 16, edgeSize = 14,
  insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- What the bar shows in move mode without a target.
local SAMPLE = { sample = true, class = "PALADIN", name = "", first = "", level = 60 }
local SAMPLE_LIST = {
  { key = "wisdom", state = "missing" },
  { key = "might", state = "active", left = 1800 },
  { key = "kings", state = "missing" },
}

function ns.FormatLeft(left)
  if not left or left == math.huge then return "" end
  if left >= 3600 then return math.floor(left / 3600) .. "h" end
  if left >= 60 then return math.floor(left / 60) .. "m" end
  return math.max(0, math.floor(left)) .. "s"
end
local FormatLeft = ns.FormatLeft

local function HideTooltip() GameTooltip:Hide() end

-- ---------------------------------------------------------------- frame

local function NewButton(f)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(ICON, ICON)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  -- frame around the icon the key binding would ask for
  b.ring = b:CreateTexture(nil, "BACKGROUND")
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
  b.check:SetSize(14, 14)
  b.check:SetPoint("TOPRIGHT", 3, 3)
  b.check:SetTexture(CHECK)
  b.time = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.time:SetPoint("BOTTOM", 0, 1)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnClick", function(self, button) ns.Safe("bar click", Bar.Click, Bar, self, button) end)
  b:SetScript("OnEnter", function(self) ns.Safe("bar tooltip", Bar.Tooltip, Bar, self) end)
  b:SetScript("OnLeave", HideTooltip)
  return b
end

function Bar:Build()
  if self.frame then return self.frame end
  local f = CreateFrame("Frame", "AskBuffBar", UIParent, "BackdropTemplate")
  self.frame = f
  f:SetSize(120, PAD * 2 + TITLE_H + ICON)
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
    ns.Options:Open("buffs", Bar.info and not Bar.info.sample and Bar.info.class or nil)
  end)
  cog:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Ask Buff settings")
    GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", HideTooltip)
  f.cog = cog

  f.all = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  f.all:SetSize(34, ICON)
  f.all:SetText("All")
  Skin.Apply("Button", f.all)
  f.all:SetScript("OnClick", function() ns.Safe("bar click", Bar.AskAll, Bar) end)
  f.all:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_TOP")
    GameTooltip:AddLine("Ask for everything you are missing")
    if Bar.info and Bar.keys then
      GameTooltip:AddLine(ns.Fill(ns.db.askText, Bar.keys, Bar.info.first), 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  f.all:SetScript("OnLeave", HideTooltip)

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
  self.info, self.keys = nil, nil
  if self.frame then self.frame:Hide() end
  self:StopTicker()
end

local function InCombat()
  return (InCombatLockdown and InCombatLockdown()) and true or false
end

function Bar:Refresh()
  if not ns.db or not ns.char then return end
  local db = ns.db
  local info, list, missing
  if self.moving then
    info = ns.UnitInfo("target")
    if info then list = ns.BuffsFor(info) end
    if not info or #list == 0 then info, list = SAMPLE, SAMPLE_LIST end
  else
    if not db.showBar or (db.hideInCombat and InCombat()) then return self:Hide() end
    info = ns.UnitInfo("target")
    if not info then return self:Hide() end
    list, missing = ns.BuffsFor(info)
    if not db.showActive then
      local keep = {}
      for _, e in ipairs(list) do if e.state ~= "active" then keep[#keep + 1] = e end end
      list = keep
    end
    if #list == 0 or (db.onlyMissing and missing == 0) then return self:Hide() end
  end
  self:Build()
  self.info, self.list = info, list
  self:Layout(info, list)
  self.frame:Show()
  self:StartTicker()
end

function Bar:Layout(info, list)
  local f = self.frame
  if info.sample then
    f.title:SetText("Ask Buff  " .. GREY .. "drag to move|r")
  else
    f.title:SetText("Ask " .. ns.ClassColored(info.first, info.class))
  end
  local keys = info.sample and {} or ns.PickKeys(list)
  self.keys = keys
  local framed = {}
  for _, k in ipairs(keys) do framed[k] = true end
  local y = -(PAD + TITLE_H)
  for i, e in ipairs(list) do
    local b = self.buttons[i]
    if not b then b = NewButton(f); self.buttons[i] = b end
    b.entry = e
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + (i - 1) * (ICON + GAP), y)
    b.icon:SetTexture(ns.BuffIcon(e.key))
    local active = e.state == "active"
    b.icon:SetDesaturated(active)
    b.icon:SetAlpha(active and 0.5 or 1)
    b.check:SetShown(active)
    b.time:SetText(e.left and FormatLeft(e.left) or "")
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
  for i = #list + 1, #self.buttons do self.buttons[i]:Hide() end

  local n = #list
  local w = PAD * 2 + n * ICON + (n - 1) * GAP
  local showAll = #keys > 1
  f.all:SetShown(showAll)
  if showAll then
    f.all:ClearAllPoints()
    f.all:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + n * (ICON + GAP), y)
    w = w + GAP + f.all:GetWidth()
  end
  local tw = f.title:GetStringWidth() + PAD * 2 + 20
  f:SetSize(math.max(w, tw), PAD * 2 + TITLE_H + ICON)
end

-- ---------------------------------------------------------------- clicks and tooltip

function Bar:Click(b, button)
  local info, e = self.info, b.entry
  if not info or not e then return end
  if button == "RightButton" then
    if self.moving then self:SetMoving(false) end
    ns.Options:Open("buffs", ns.BUFFS[e.key].class)
    return
  end
  if info.sample then return end
  ns.Ask(info, { e.key }, IsShiftKeyDown() and true or false)
end

function Bar:AskAll()
  if not self.info or self.info.sample or not self.keys or #self.keys == 0 then return end
  ns.Ask(self.info, self.keys, IsShiftKeyDown() and true or false)
end

function Bar:Tooltip(b)
  local e, info = b.entry, self.info
  if not e or not info then return end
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
  if buff.talent then
    GameTooltip:AddLine("A talent: not every " .. ns.ClassName(buff.class) .. " has it.", 0.6, 0.6, 0.6, true)
  end
  if buff.perCaster then
    GameTooltip:AddLine("A Paladin keeps only one of their blessings on you.", 0.6, 0.6, 0.6, true)
  end
  if not info.sample then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.Fill(ns.db.askText, { e.key }, info.first), 1, 1, 1, true)
    local left = ns.CooldownLeft(info.name, e.key)
    if left > 0 then
      GameTooltip:AddLine(("Asked %d s ago."):format(ns.db.cooldown - math.ceil(left)), 0.6, 0.6, 0.6)
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine(GREY .. "Click:|r ask   " .. GREY .. "Shift-click:|r ask again   "
    .. GREY .. "Right-click:|r settings", 1, 1, 1)
  GameTooltip:Show()
end

ns.OnChanged(function()
  Bar:ApplyScale()
  Bar:Refresh()
end)
Skin.OnLooksChanged(function() Bar:Refresh() end)
