-- The counters of the Global Terminal, script member 870.
local Terminal = {}
local DESK, ART, WAIT, INSIDE = 870, "a/0/9/6", 6, 0x966
local LAUNCHER = 19
local KINDS = { [0] = "Videos", "Photos" }

local function later(s) s.g:say((s.g.text:get(471, WAIT, true):gsub("{b%x%x%x:%d+}", ""))) end
local function closed(count)
  return function(s)
    for _ = 1, count do s:value() end
    later(s)
  end
end

-- The player goes through the door of member 855, entries 6 and 7.
function Terminal.walk(s, inside)
  s:write(0x4041, inside and 1 or 0)
  if not inside then require("src.core.game5.Lifecycle").setFlag(s.g, INSIDE, nil) end
end

function Terminal.install(C)
  local wireless = C[0x13b]
  C[0x13b] = function(s)
    if s.member ~= DESK then return wireless(s) end
    s:write(s:word(), 1)
  end
  C[0xdb] = function() end
  C[0x162] = function(s)
    local ok, why = pcall(s.g.cart.archive, s.g.cart, ART)
    if not ok then return s.g:say((tostring(why):gsub("^.-:%d+: ", ""))) end
    s.limit.committed = true
    require("src.core.game5.gts.App").open(s.g)
  end
  local rules = C[0x1ba]
  C[0x1ba] = function(s)
    if s.member ~= DESK then return rules(s) end
    local rule = s:value()
    if rule == LAUNCHER then later(s) end
    local answer = rule == LAUNCHER and 2 or require("src.core.game5.global.Matchup").team(s.g, rule)
    s:write(s:word(), answer)
  end
  C[0x164] = function(s)
    local rule, box = s:value(), s:value()
    require("src.core.game5.global.Matchup").open(s.g, rule, box == 1)
  end
  C[0x165] = function(s)
    local kind = KINDS[s:value()]
    if not kind or require("src.core.game5.global." .. kind).open(s.g) == false then later(s) end
  end
  C[0x166] = closed(0)
end

return Terminal
