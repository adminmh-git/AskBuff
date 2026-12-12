-- A stand-in for EllesmereUI's skinning API: records which primitive got which object.
MOCK.eui = { calls = {}, count = 0 }
local function rec(name)
  return function(obj, ...)
    MOCK.eui.count = MOCK.eui.count + 1
    MOCK.eui.calls[name] = (MOCK.eui.calls[name] or 0) + 1
    if name ~= "GetAccentColor" and name ~= "OnLooksChanged" then
      assert(type(obj) == "table", "EUI " .. name .. " called without an object")
    end
  end
end
local S = {}
for _, n in ipairs({ "Shell", "Panel", "Button", "StateButtonLabel", "Font", "EditBox", "Checkbox",
    "CloseButton", "SquareIcon" }) do
  S[n] = rec(n)
end
S.GetAccentColor = function() return 0.2, 0.6, 1 end
S.OnLooksChanged = function(fn) MOCK.eui.looks = fn end
EllesmereUI = { RegisterSkin = function(name, fn)
  assert(name == "AskBuff", "registered as " .. tostring(name))
  MOCK.eui.callback = fn
end }
function MOCK.euiArrive() MOCK.eui.callback(S) end
