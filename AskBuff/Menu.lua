-- Ask Buff - "Ask for a buff" in the right-click menu of a player (target, party, raid, focus).
-- Lists every buff that player could give you (also the ones you did not tick), each a click away.
local ADDON, ns = ...

local GREY = "|cff9d9d9d"
local MENU_TAGS = {
  "MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_RAID",
  "MENU_UNIT_TARGET", "MENU_UNIT_FOCUS",
}

local function IconText(key)
  local icon = ns.BuffIcon(key)
  return icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t ") or ""
end

function ns.AddMenuEntries(owner, root, context)
  if not ns.db or type(context) ~= "table" then return end
  local unit = ns.Plain(context.unit, "string")
  if not unit then return end
  local info = ns.UnitInfo(unit)
  if not info then return end
  local list = ns.BuffsFor(info, nil, true)
  if #list == 0 then return end
  root:CreateDivider()
  local sub = root:CreateButton("Ask for a buff")
  for _, e in ipairs(list) do
    local label = IconText(e.key) .. ns.BuffName(e.key)
    if e.state == "active" then
      label = label .. GREY .. " (you have it)|r"
    elseif e.state == "low" then
      label = label .. GREY .. " (" .. ns.FormatLeft(e.left) .. " left)|r"
    end
    sub:CreateButton(label, function() ns.Safe("ask", ns.Ask, info, { e.key }, true) end)
  end
  local keys = ns.PickKeys(list)
  if #keys > 1 then
    sub:CreateDivider()
    sub:CreateButton("Everything I'm missing", function() ns.Safe("ask", ns.Ask, info, keys, true) end)
  end
end

if Menu and Menu.ModifyMenu then
  for _, tag in ipairs(MENU_TAGS) do
    pcall(Menu.ModifyMenu, tag, function(owner, root, context)
      ns.Safe("menu", ns.AddMenuEntries, owner, root, context)
    end)
  end
end
