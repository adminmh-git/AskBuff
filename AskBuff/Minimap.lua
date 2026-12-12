-- Ask Buff - minimap button: a LibDataBroker launcher shown by LibDBIcon (both embedded in Libs\).
-- EllesmereUI's minimap collects it into its addon-button bar like any other LibDBIcon button.
-- Left-click: settings. Right-click: quick menu (ask target, bar on/off, move bar).
local ADDON, ns = ...
local Btn = {}
ns.MinimapButton = Btn

local NAME = "AskBuff"
local ICON = "Interface\\Icons\\Spell_Holy_SealOfWisdom"
local GREY = "|cff9d9d9d"

local function Libs()
  local stub = _G.LibStub
  if not stub then return nil end
  return stub("LibDataBroker-1.1", true), stub("LibDBIcon-1.0", true)
end

function Btn.FillTooltip(tt)
  tt:AddLine("Ask Buff")
  local info = ns.UnitInfo("target")
  if info then
    local list = ns.BuffsFor(info)
    local keys = ns.PickKeys(list)
    if #keys > 0 then
      tt:AddLine(ns.ClassColored(info.first, info.class) .. ": " .. ns.JoinNames(keys), 1, 1, 1, true)
    else
      tt:AddLine(ns.ClassColored(info.first, info.class) .. ": nothing missing", 1, 1, 1)
    end
  end
  tt:AddLine(" ")
  tt:AddLine(GREY .. "Left-click:|r settings", 1, 1, 1)
  tt:AddLine(GREY .. "Right-click:|r quick menu", 1, 1, 1)
  tt:AddLine(GREY .. "Drag:|r move it", 1, 1, 1)
end

function Btn.ShowMenu(owner)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    ns.Options:Toggle()
    return
  end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle("Ask Buff")
    local info = ns.UnitInfo("target")
    local ask = root:CreateButton(info and ("Ask " .. ns.ClassColored(info.first, info.class)) or (GREY .. "Ask target (no buffer targeted)|r"),
      function() ns.Safe("ask", ns.AskUnit, "target", false) end)
    if not info and ask.SetEnabled then ask:SetEnabled(false) end
    root:CreateCheckbox("Request bar", function() return ns.db.showBar end,
      function() ns.Set("showBar", not ns.db.showBar) end)
    root:CreateButton(ns.Bar.moving and "Done moving the bar" or "Move the bar", function() ns.Bar:SetMoving(not ns.Bar.moving) end)
    root:CreateDivider()
    root:CreateButton("Settings", function() ns.Options:Open() end)
  end)
end

function Btn.OnClick(frame, button)
  if button == "RightButton" then
    Btn.ShowMenu(frame)
  else
    ns.Options:Toggle()
  end
end

-- Called by Core.lua at PLAYER_LOGIN, once the settings are loaded.
function Btn:Setup()
  if self.registered or not ns.db then return end
  local ldb, icon = Libs()
  if not ldb or not icon then return end
  ns.db.minimap = type(ns.db.minimap) == "table" and ns.db.minimap or {}
  self.object = ldb:GetDataObjectByName(NAME) or ldb:NewDataObject(NAME, {
    type = "launcher",
    label = "Ask Buff",
    icon = ICON,
    OnClick = function(frame, button) ns.Safe("minimap click", Btn.OnClick, frame, button) end,
    OnTooltipShow = function(tt) ns.Safe("minimap tooltip", Btn.FillTooltip, tt) end,
  })
  icon:Register(NAME, self.object, ns.db.minimap)
  self.registered = true
end

function Btn:IsShown()
  return not (ns.db and ns.db.minimap and ns.db.minimap.hide)
end

function Btn:Toggle()
  ns.db.minimap = type(ns.db.minimap) == "table" and ns.db.minimap or {}
  local show = not self:IsShown()
  ns.db.minimap.hide = not show
  local _, icon = Libs()
  if icon and self.registered then
    if show then icon:Show(NAME) else icon:Hide(NAME) end
  end
  ns.Print("minimap button " .. (show and "|cff00ff00on|r" or "|cffff5555off|r (/askbuff minimap brings it back)"))
end
