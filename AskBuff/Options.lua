-- Ask Buff - settings window (/askbuff, the minimap button, the cog on the bar).
-- Three pages:
--   Buffs    - per class: which buffs to ask for, and their order (= priority)
--   Messages - the request and thank-you whispers, with a live example
--   Options  - the bar, combat, cooldowns, size, minimap button
local ADDON, ns = ...
local Skin = ns.Skin
local Options = { updaters = {}, tabs = {}, pages = {}, page = "buffs" }
ns.Options = Options

local W, H = 620, 510
local COL2 = 340 -- x of the right column on the Options page
local FOOTER_H = 40
local ROW_H = 34
local GREY = "|cff9d9d9d"
local SAMPLE_NAME = "Bren" -- made-up first name for the example whispers

local DIALOG_BACKDROP = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
  tile = true, tileSize = 32, edgeSize = 32,
  insets = { left = 11, right = 12, top = 12, bottom = 11 },
}

local frame

-- ---------------------------------------------------------------- small builders

local function Tip(widget, title, text)
  widget:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(title)
    if text then GameTooltip:AddLine(text, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- look: "Header" (accent colour), "Label" (default) or "Hint" (grey), see Skin.lua
local function Label(parent, text, x, y, template, look)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
  fs:SetPoint("TOPLEFT", x, y)
  fs:SetJustifyH("LEFT")
  fs:SetText(text)
  Skin.Apply(look or "Label", fs)
  return fs
end

local function Button(parent, text, w, h)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h or 22)
  b:SetText(text)
  Skin.Apply("Button", b)
  return b
end

local function Updater(fn) Options.updaters[#Options.updaters + 1] = fn end

-- A checkbox for ns.db[key], or for { get = fn, set = fn }.
local function Check(parent, text, x, y, key, tip)
  local get, set
  if type(key) == "table" then
    get, set = key.get, key.set
  else
    get = function() return ns.db[key] end
    set = function(v) ns.Set(key, v) end
  end
  local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  cb:SetSize(24, 24)
  cb:SetPoint("TOPLEFT", x, y)
  cb.label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  cb.label:SetPoint("LEFT", cb, "RIGHT", 4, 1)
  cb.label:SetText(text)
  Skin.Apply("Label", cb.label)
  Skin.Apply("Checkbox", cb)
  cb:SetScript("OnClick", function(self) ns.Safe("setting", set, self:GetChecked() and true or false) end)
  if tip then Tip(cb, text, tip) end
  Updater(function() cb:SetChecked(get() and true or false) end)
  return cb
end

-- Label, and under it [-] value [+]
local function Stepper(parent, text, x, y, key, min, max, step, fmt, tip)
  Label(parent, text, x, y)
  local minus = Button(parent, "-", 24, 20)
  minus:SetPoint("TOPLEFT", x, y - 18)
  local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  value:SetPoint("LEFT", minus, "RIGHT", 4, 0)
  value:SetWidth(64)
  value:SetJustifyH("CENTER")
  Skin.Apply("Font", value)
  local plus = Button(parent, "+", 24, 20)
  plus:SetPoint("LEFT", value, "RIGHT", 4, 0)
  local function Step(d)
    local v = math.min(max, math.max(min, (ns.db[key] or min) + d))
    ns.Set(key, math.floor(v * 100 + 0.5) / 100)
  end
  minus:SetScript("OnClick", function() Step(-step) end)
  plus:SetScript("OnClick", function() Step(step) end)
  if tip then Tip(minus, text, tip); Tip(plus, text, tip) end
  Updater(function()
    local v = ns.db[key] or min
    value:SetText(fmt(v))
    minus:SetEnabled(v > min + 1e-6)
    plus:SetEnabled(v < max - 1e-6)
  end)
end

-- ---------------------------------------------------------------- page: Buffs

local function BuffNote(key)
  local b = ns.BUFFS[key]
  local parts = { "level " .. b.level }
  if b.serves == "mana" then parts[#parts + 1] = "for mana users" end
  if b.serves == "physical" then parts[#parts + 1] = "for melee and hunters" end
  if b.talent then parts[#parts + 1] = "talent" end
  if b.perCaster and ns.myClass == "PALADIN" then parts[#parts + 1] = "stacks with your own" end
  if not b.perCaster and ns.KnowsBuff(key) then
    parts[#parts + 1] = ns.db.hideOwn and "you cast it yourself: not shown" or "you cast it yourself"
  end
  return table.concat(parts, "  ·  ")
end

local function BuildBuffs(page)
  Options.class = Options.class or "PALADIN"
  -- left: the classes
  local classRows = {}
  for i, class in ipairs(ns.CLASS_ORDER) do
    local r = CreateFrame("Button", nil, page)
    r:SetSize(156, 28)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 30)
    r.sel = r:CreateTexture(nil, "BACKGROUND")
    r.sel:SetAllPoints()
    r.sel:SetColorTexture(1, 0.82, 0, 0.25)
    Skin.Apply("Selection", r.sel)
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    Skin.Apply("Highlight", r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 6, 0)
    r.icon:SetTexture(ns.CLASS_ICON[class])
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
    r.text:SetText(ns.ClassColored(ns.ClassName(class), class))
    Skin.Apply("Font", r.text)
    r.count = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.count:SetPoint("RIGHT", -8, 0)
    Skin.Apply("Hint", r.count)
    r:SetScript("OnClick", function() Options.class = class; Options:Refresh() end)
    classRows[class] = r
  end

  -- right: that class's buffs
  local X = 176
  local header = Label(page, "", X, -6, "GameFontNormalLarge", "Header")
  local hint = Label(page, "", X, -30, "GameFontHighlightSmall", "Hint")
  hint:SetWidth(W - X - 40)
  hint:SetWordWrap(true)

  local rows = {}
  for i = 1, 4 do
    local r = CreateFrame("Frame", nil, page)
    r:SetSize(W - X - 34, ROW_H - 2)
    r:SetPoint("TOPLEFT", X, -64 - (i - 1) * ROW_H)
    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.check:SetSize(24, 24)
    r.check:SetPoint("LEFT", 0, 0)
    Skin.Apply("Checkbox", r.check)
    r.iconFrame = CreateFrame("Frame", nil, r)
    r.iconFrame:SetSize(26, 26)
    r.iconFrame:SetPoint("LEFT", r.check, "RIGHT", 6, 0)
    r.icon = r.iconFrame:CreateTexture(nil, "ARTWORK")
    r.icon:SetAllPoints()
    r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    Skin.Apply("Icon", r.icon, r.iconFrame)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("TOPLEFT", r.iconFrame, "TOPRIGHT", 8, 0)
    Skin.Apply("Font", r.name)
    r.note = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    r.note:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    Skin.Apply("Hint", r.note)
    local function Arrow(dir)
      local b = CreateFrame("Button", nil, r)
      b:SetSize(24, 24)
      local base = "Interface\\ChatFrame\\UI-ChatIcon-Scroll" .. dir
      b:SetNormalTexture(base .. "-Up")
      b:SetPushedTexture(base .. "-Down")
      b:SetDisabledTexture(base .. "-Disabled")
      b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
      return b
    end
    r.down = Arrow("Down")
    r.down:SetPoint("RIGHT", 0, 0)
    r.up = Arrow("Up")
    r.up:SetPoint("RIGHT", r.down, "LEFT", -2, 0)
    Tip(r.up, "Higher priority")
    Tip(r.down, "Lower priority")
    r.check:SetScript("OnClick", function(self)
      ns.char.enabled[r.key] = self:GetChecked() and true or false
      ns.Changed()
    end)
    r.up:SetScript("OnClick", function() ns.MoveInOrder(Options.class, r.index, -1) end)
    r.down:SetScript("OnClick", function() ns.MoveInOrder(Options.class, r.index, 1) end)
    rows[i] = r
  end

  local reset = Button(page, "Default for this class", 170)
  reset:SetPoint("TOPLEFT", X, -64 - 4 * ROW_H - 6)
  reset:SetScript("OnClick", function() ns.ResetBuffs(Options.class) end)

  local you = Label(page, "", 8, -200, "GameFontDisableSmall", "Hint")
  you:SetWidth(150)
  you:SetWordWrap(true)

  Updater(function()
    local class = Options.class
    for c, r in pairs(classRows) do
      r.sel:SetShown(c == class)
      local on, all = 0, 0
      for _, key in ipairs(ns.char.order[c]) do
        all = all + 1
        if ns.char.enabled[key] then on = on + 1 end
      end
      r.count:SetText(on .. "/" .. all)
    end
    header:SetText(ns.ClassColored(ns.ClassName(class), class) .. " buffs")
    local first = class == "PALADIN" and "One blessing per Paladin: the hotkey asks for the first one you are missing."
      or "The hotkey and \"All\" ask for every ticked buff you are missing, in one whisper."
    hint:SetText("Tick the buffs you want to ask a " .. ns.ClassName(class) .. " for. Top = highest priority. " .. first)
    local list = ns.char.order[class]
    for i, r in ipairs(rows) do
      local key = list[i]
      r:SetShown(key ~= nil)
      if key then
        r.key, r.index = key, i
        r.check:SetChecked(ns.char.enabled[key] and true or false)
        r.icon:SetTexture(ns.BuffIcon(key))
        r.icon:SetDesaturated(not ns.char.enabled[key])
        r.name:SetText(ns.BuffName(key))
        r.note:SetText(BuffNote(key))
        r.up:SetEnabled(i > 1)
        r.down:SetEnabled(i < #list)
      end
    end
    you:SetText("Your choices are saved per character (" .. ns.ClassColored(ns.ClassName(ns.myClass), ns.myClass) .. ").")
  end)
end

-- ---------------------------------------------------------------- page: Messages

local function MessageBox(page, y, key)
  local e = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
  e:SetSize(W - 60, 22)
  e:SetPoint("TOPLEFT", 14, y)
  e:SetAutoFocus(false)
  e:SetMaxLetters(200)
  Skin.Apply("EditBox", e)
  e:SetScript("OnTextChanged", function(self, user)
    if user then
      ns.db[key] = self:GetText()
      Options:Refresh()
    end
  end)
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  Updater(function()
    if not e:HasFocus() then e:SetText(ns.db[key] or "") end
  end)
  return e
end

-- The example uses the first ticked Paladin blessing (or Fortitude), as you would see it.
local function ExampleKeys()
  for _, key in ipairs(ns.char.order.PALADIN) do
    if ns.char.enabled[key] then return { key } end
  end
  return { "fort" }
end

local function BuildMessages(page)
  Label(page, "Request", 8, -6, "GameFontNormal", "Header")
  MessageBox(page, -26, "askText")
  local ex1 = Label(page, "", 10, -54, "GameFontHighlightSmall", "Hint")
  ex1:SetWidth(W - 60)
  ex1:SetWordWrap(true)

  Label(page, "Thank-you", 8, -96, "GameFontNormal", "Header")
  Check(page, "Whisper it automatically when the buff you asked for arrives", 8, -114, "autoThanks",
    "Only for buffs you asked for in the last 3 minutes, and only to the player you asked (when the game says who cast it).")
  MessageBox(page, -142, "thanksText")
  local ex2 = Label(page, "", 10, -170, "GameFontHighlightSmall", "Hint")
  ex2:SetWidth(W - 60)
  ex2:SetWordWrap(true)

  local help = Label(page, "{buff} = the buff name (several are joined: \"A and B\")\n{name} = the player's first name",
    10, -206, "GameFontHighlightSmall", "Hint")
  help:SetWidth(W - 60)

  local defaults = Button(page, "Default texts", 130)
  defaults:SetPoint("TOPLEFT", 10, -246)
  defaults:SetScript("OnClick", function()
    ns.db.askText, ns.db.thanksText = ns.DEFAULTS.askText, ns.DEFAULTS.thanksText
    ns.Changed()
  end)
  local test = Button(page, "Show in chat", 130)
  test:SetPoint("LEFT", defaults, "RIGHT", 8, 0)
  Tip(test, "Show in chat", "Prints both whispers in your own chat window. Nothing is sent.")
  test:SetScript("OnClick", function()
    local keys = ExampleKeys()
    ns.Print("request: " .. ns.Fill(ns.db.askText, keys, SAMPLE_NAME))
    ns.Print("thank-you: " .. ns.Fill(ns.db.thanksText, keys, SAMPLE_NAME))
  end)

  Updater(function()
    local keys = ExampleKeys()
    ex1:SetText("Example: " .. ns.Fill(ns.db.askText, keys, SAMPLE_NAME))
    local thanks = ns.db.thanksText and ns.db.thanksText:find("%S") and ns.Fill(ns.db.thanksText, keys, SAMPLE_NAME)
    ex2:SetText("Example: " .. (thanks or "(empty: no thank-you)"))
  end)
end

-- ---------------------------------------------------------------- page: Options

local function Seconds(v) return v .. " s" end
local function Minutes(v) return v == 0 and "off" or (v .. " min") end
local function Percent(v) return math.floor(v * 100 + 0.5) .. " %" end

local function BuildGeneral(page)
  local y = -4
  local function Row(extra) local cur = y - (extra or 0); y = cur - 26; return cur end
  Label(page, "The bar", 8, Row(), "GameFontNormal", "Header")
  Check(page, "Show the bar", 8, Row(), "showBar",
    "A small movable window with the players around you who can buff you, and their buffs.")
  Check(page, "List players nearby, not only my target", 32, Row(), "scanNearby",
    "Group members in range and every friendly player nameplate on screen.")
  Check(page, "Only players I'm missing a buff from", 32, Row(), "onlyMissing")
  Check(page, "Show buffs I already have (dimmed)", 32, Row(), "showActive")
  Check(page, "Hide the bar while nobody can buff me", 32, Row(), "hideEmpty")
  Check(page, "Hide it in combat", 32, Row(), "hideInCombat",
    "WoW Forever hides your buffs from addons in combat, so the bar cannot tell what you are missing then.")
  Check(page, "Clicking also targets the player", 32, Row(), "targetOnClick",
    "So you can buff them back. Out of combat only: the game does not let addons change your target in combat.")
  Check(page, "Lock its position", 32, Row(), "locked")
  Label(page, "Which buffs", 8, Row(6), "GameFontNormal", "Header")
  Check(page, "Skip buffs I can cast myself", 8, Row(), "hideOwn",
    "A Mage is not offered Arcane Intellect, a Priest not Fortitude. Paladin blessings always stay: another Paladin's blessing stacks with yours.")
  Check(page, "Skip buffs the target is too low for", 8, Row(), "levelGate",
    "A level 10 Paladin has no Blessing of Wisdom yet (level 14).")
  Check(page, "Chat line after each request", 8, Row(), "confirm")
  Check(page, "Minimap button", 8, Row(), {
    get = function() return ns.MinimapButton and ns.MinimapButton:IsShown() end,
    set = function() if ns.MinimapButton then ns.MinimapButton:Toggle() end; Options:Refresh() end,
  })

  -- right column
  local box = CreateFrame("Frame", nil, page)
  box:SetPoint("TOPLEFT", COL2, 0)
  box:SetPoint("BOTTOMRIGHT", 0, 0)
  local by = -4
  local function BRow(h) local cur = by; by = by - (h or 42); return cur end
  Label(box, "Timing and size", 0, BRow(26), "GameFontNormal", "Header")
  Stepper(box, "Ask the same player again after", 0, BRow(), "cooldown", 10, 600, 10, Seconds,
    "Clicking again before that does nothing (Shift-click asks anyway).")
  Stepper(box, "A buff counts as missing below", 0, BRow(), "refreshMinutes", 0, 30, 1, Minutes,
    "So you can ask for a fresh buff before the old one runs out.")
  Stepper(box, "Keep players out of sight for", 0, BRow(), "forgetMinutes", 0, 15, 1, Minutes,
    "Off: only players you can see right now. Otherwise someone whose nameplate is gone stays on the bar this long, faded (a whisper still reaches them).")
  Stepper(box, "Players on the bar at most", 0, BRow(), "maxRows", 1, 15, 1, tostring)
  Stepper(box, "Bar size", 0, BRow(), "scale", 0.6, 2, 0.1, Percent)

  local move = Button(box, "Move bar", 118)
  move:SetPoint("TOPLEFT", 0, BRow(30) - 4)
  move:SetScript("OnClick", function() ns.Bar:SetMoving(not ns.Bar.moving) end)
  Tip(move, "Move bar", "Shows the bar so you can drag it, even without a target.")
  local resetPos = Button(box, "Reset position", 118)
  resetPos:SetPoint("LEFT", move, "RIGHT", 8, 0)
  resetPos:SetScript("OnClick", function() ns.Bar:ResetPosition() end)
  local resetAll = Button(box, "Reset all options", 244)
  resetAll:SetPoint("TOPLEFT", 0, BRow(34) - 4)
  Tip(resetAll, "Reset all options", "Texts and options back to default. Your buff choices stay.")
  resetAll:SetScript("OnClick", function() ns.ResetSettings() end)

  local keys = Label(box, "Key binding: Options > Keybindings > AddOns > Ask Buff\nMacro: /buffme (asks your target)",
    0, BRow() - 6, "GameFontHighlightSmall", "Hint")
  keys:SetWidth(244)
  keys:SetWordWrap(true)

  local plates = Label(box, "", 0, BRow() + 8, "GameFontHighlightSmall", "Hint")
  plates:SetWidth(244)
  plates:SetWordWrap(true)

  Updater(function()
    move:SetText(ns.Bar.moving and "Done" or "Move bar")
    local on = ns.Nearby.FriendlyPlatesOn()
    plates:SetText(on == false and ns.db.scanNearby
      and "|cffff9933Friendly player nameplates are off,|r so the bar only finds your target and group members in range."
      or "")
  end)
end

-- ---------------------------------------------------------------- window

local PAGES = {
  { key = "buffs", label = "Buffs", build = BuildBuffs },
  { key = "messages", label = "Messages", build = BuildMessages },
  { key = "general", label = "Options", build = BuildGeneral },
}

function Options:Build()
  if frame then return frame end
  frame = CreateFrame("Frame", "AskBuffOptions", UIParent, "BackdropTemplate")
  self.frame = frame
  frame:SetSize(W, H)
  frame:SetBackdrop(DIALOG_BACKDROP)
  frame:SetFrameStrata("DIALOG")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(s)
    s:StopMovingOrSizing()
    local p, _, rp, x, y = s:GetPoint()
    ns.db.optionsPos = { p, rp, x, y }
  end)
  local pt = ns.db.optionsPos
  if type(pt) == "table" and pt[1] then frame:SetPoint(pt[1], UIParent, pt[2], pt[3], pt[4]) else frame:SetPoint("CENTER") end
  frame:Hide()
  tinsert(UISpecialFrames, "AskBuffOptions") -- Escape closes it
  frame:SetScript("OnHide", function()
    if ns.Bar.moving then ns.Bar:SetMoving(false) end
  end)

  local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -18)
  local version = C_AddOns and C_AddOns.GetAddOnMetadata and ns.Read("string", C_AddOns.GetAddOnMetadata, ADDON, "Version")
  title:SetText("Ask Buff" .. (version and (GREY .. "  " .. version .. "|r") or ""))
  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -6, -6)
  frame.TitleText, frame.CloseButton = title, close
  local eui = Skin.IsEUI()
  Skin.Apply("Shell", frame, eui and { bottomBar = FOOTER_H } or nil)

  -- tabs
  local top = eui and -34 or -42
  for i, p in ipairs(PAGES) do
    local b = Button(frame, p.label, 110, 24)
    b:SetPoint("TOPLEFT", 18 + (i - 1) * 116, top)
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetHeight(2)
    b.line:SetPoint("BOTTOMLEFT", 2, -3)
    b.line:SetPoint("BOTTOMRIGHT", -2, -3)
    b.line:SetColorTexture(1, 0.82, 0, 1)
    Skin.Tinted(b.line, 1)
    b:SetScript("OnClick", function() Options.page = p.key; Options:Refresh() end)
    self.tabs[p.key] = b
  end

  -- pages
  for _, p in ipairs(PAGES) do
    local page = CreateFrame("Frame", nil, frame)
    page:SetPoint("TOPLEFT", 16, top - 36)
    page:SetPoint("BOTTOMRIGHT", -16, FOOTER_H + 4)
    p.build(page)
    self.pages[p.key] = page
  end

  -- footer
  local foot = Label(frame, "", 22, 0, "GameFontDisableSmall", "Hint")
  foot:ClearAllPoints()
  foot:SetPoint("BOTTOMLEFT", 22, eui and 14 or 20)
  foot:SetText("On the bar: click a buff icon to ask for it, or the name to ask for everything you're missing.")
  return frame
end

function Options:Refresh()
  if not frame or not frame:IsShown() then return end
  for key, page in pairs(self.pages) do page:SetShown(key == self.page) end
  for key, tab in pairs(self.tabs) do
    tab.line:SetShown(key == self.page)
    if tab.LockHighlight then
      if key == self.page then tab:LockHighlight() else tab:UnlockHighlight() end
    end
  end
  for _, fn in ipairs(self.updaters) do ns.Safe("settings", fn) end
end

function Options:Open(page, class)
  if not ns.db then return end
  self:Build()
  if page then self.page = page end
  if class and ns.CLASS_BUFFS[class] then self.class = class end
  frame:Show()
  self:Refresh()
end

function Options:Toggle()
  if frame and frame:IsShown() then frame:Hide() else self:Open() end
end

ns.OnChanged(function() Options:Refresh() end)
