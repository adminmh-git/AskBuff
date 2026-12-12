-- Ask Buff - who is around: the players who could buff you, for the bar.
-- Sources (each pass): your target, your group, the mouseover unit and the friendly player
-- nameplates (shown when the game's "friendly players" nameplates are on). A player who drops out
-- of sight stays on the list for "forget after" minutes: a whisper reaches them anyway.
local ADDON, ns = ...
local Nearby = { list = {} } -- lower-case name -> { name, first, class, level, seen, unit, source }
ns.Nearby = Nearby

-- Lower = listed first.
local RANK = { target = 1, group = 2, mouseover = 3, nameplate = 4 }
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
      for i = 1, 40 do Touch("raid" .. i, "group", now) end
    elseif InGroup("party") then
      for i = 1, 4 do Touch("party" .. i, "group", now) end
    end
    Touch("mouseover", "mouseover", now)
    for i = 1, 40 do Touch("nameplate" .. i, "nameplate", now) end
  end
  local forget = (ns.db.forgetMinutes or 2) * 60
  for key, e in pairs(self.list) do
    if not e.unit and (not wide or now - e.seen > forget) then self.list[key] = nil end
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
