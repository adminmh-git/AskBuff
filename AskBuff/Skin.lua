-- Ask Buff - look of the bar and the settings window.
--  * With EllesmereUI (its "Blizzard Skins+" module hands out a skinner at PLAYER_LOGIN) every frame
--    goes through EllesmereUI's skinning API (EllesmereUI\SKINNING_API.md) and follows the user's
--    EUI theme, accent colour and font, live.
--  * Without it the frames keep the Blizzard look they are built with.
-- UI code calls Skin.Apply("<Kind>", object, ...) once per object. Calls made before the skinner
-- arrives wait in a queue and run when it does.
-- Kinds: Shell, Panel, Button, EditBox, Checkbox, CloseButton, Icon, Font, Label, Hint, Header,
-- Highlight, Selection.
local ADDON, ns = ...
local Skin = { queue = {}, tinted = {}, looks = {} }
ns.Skin = Skin

local WHITE = "Interface\\Buttons\\WHITE8X8"
local GOLD = { 1, 0.82, 0 }
local K = {}

local HAS_EUI = (EllesmereUI and EllesmereUI.RegisterSkin) and true or false

local reported = {}
local function Run(kind, obj, ...)
  local fn = K[kind]
  if not fn then return end
  local ok, err = pcall(fn, Skin.S, obj, ...)
  if not ok and not reported[kind] then
    reported[kind] = true
    ns.Print("look (" .. kind .. ") failed: " .. tostring(err))
  end
end

function Skin.Apply(kind, obj, ...)
  if not obj then return end
  if Skin.S then
    Run(kind, obj, ...)
  elseif HAS_EUI then
    Skin.queue[#Skin.queue + 1] = { kind, obj, select("#", ...), ... }
  end
end

local function Flush()
  local q = Skin.queue
  Skin.queue = {}
  for _, e in ipairs(q) do Run(e[1], e[2], unpack(e, 4, 3 + e[3])) end
end

function Skin.IsEUI() return Skin.S ~= nil end
function Skin.Expected() return HAS_EUI end

-- The user's EUI accent colour; Blizzard gold without EllesmereUI.
function Skin.Accent()
  local S = Skin.S
  if S and S.GetAccentColor then
    local ok, r, g, b = pcall(S.GetAccentColor)
    if ok and r then return r, g, b end
  end
  return GOLD[1], GOLD[2], GOLD[3]
end

-- fn() runs when EUI's accent/theme changes live (and once when the skinner arrives).
function Skin.OnLooksChanged(fn) Skin.looks[#Skin.looks + 1] = fn end

local function Tint(e)
  local r, g, b = Skin.Accent()
  if e.tex then e.tex:SetColorTexture(r, g, b, e.alpha) else e.fs:SetTextColor(r, g, b) end
end

function Skin.LooksChanged()
  for _, e in ipairs(Skin.tinted) do pcall(Tint, e) end
  for _, fn in ipairs(Skin.looks) do pcall(fn) end
end

-- Keeps a texture or font string in the accent colour (EUI's or Blizzard gold).
function Skin.Tinted(obj, alpha)
  local e = obj:GetObjectType() == "Texture" and { tex = obj, alpha = alpha or 1 } or { fs = obj }
  Skin.tinted[#Skin.tinted + 1] = e
  Tint(e)
end

if HAS_EUI then
  EllesmereUI.RegisterSkin(ADDON, function(S)
    Skin.S = S
    if S.OnLooksChanged then S.OnLooksChanged(Skin.LooksChanged) end
    Flush()
    Skin.LooksChanged()
  end)
end

-- ---------------------------------------------------------------- EllesmereUI kinds

-- Main window. frame.TitleText / frame.CloseButton are moved into EUI's 25px title strip.
function K.Shell(S, f, opts)
  if f.SetBackdrop then f:SetBackdrop(nil) end -- EUI paints its own backdrop
  S.Shell(f, opts)
  local t = f.TitleText
  if t then
    t:ClearAllPoints()
    t:SetPoint("TOP", 0, -6)
    S.Font(t, 1, 1, 1)
  end
  local c = f.CloseButton
  if c then
    S.CloseButton(c)
    c:SetSize(24, 24)
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", -2, 0)
  end
end

function K.Panel(S, f, opts)
  if f.SetBackdrop then f:SetBackdrop(nil) end
  S.Panel(f, opts)
end

function K.Button(S, b)
  S.Button(b)
  if S.StateButtonLabel then S.StateButtonLabel(b) end
  local fs = b.GetFontString and b:GetFontString()
  if fs then S.Font(fs) end
end

function K.EditBox(S, eb)
  S.EditBox(eb, { padInput = true }) -- call after the box is anchored
  S.Font(eb)
end

function K.Checkbox(S, cb)
  S.Checkbox(cb)
end

function K.CloseButton(S, b) S.CloseButton(b) end

-- A spell icon: the bevel cropped square, with EUI's 1px border around its button.
function K.Icon(S, tex, parent)
  if S.SquareIcon then S.SquareIcon(tex, parent) end
end

function K.Font(S, fs, r, g, b) S.Font(fs, r, g, b) end
function K.Label(S, fs) S.Font(fs, 0.9, 0.9, 0.9) end
function K.Hint(S, fs) S.Font(fs, 0.55, 0.55, 0.55) end

-- Section headers in the accent colour (kept in sync with live accent changes).
function K.Header(S, fs)
  S.Font(fs)
  Skin.Tinted(fs)
end

-- Flat white hover instead of Blizzard's gold glow.
function K.Highlight(S, btn, alpha)
  btn:SetHighlightTexture(WHITE, "ADD")
  local h = btn:GetHighlightTexture()
  if h then
    h:SetAlpha(1)
    h:SetColorTexture(1, 1, 1, alpha or 0.07)
  end
end

-- Selected tab / row fill in the accent colour.
function K.Selection(S, tex, alpha)
  Skin.Tinted(tex, alpha or 0.22)
end
