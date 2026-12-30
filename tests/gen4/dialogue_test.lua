-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/dialogue_test.lua
local Dialogue = require("src.core.game4.Dialogue")
local S = require("tests.harness").suite("HeartGold field dialogue")

local fake = Dialogue.new({ member = function() error("unexpected ROM access") end })
for _, map in ipairs({60, 61, 63, 67, 68, 69, 144}) do
  S.eq(fake:npc(map, 0), nil, "leave interactive NPC to Game4 " .. map)
end
S.eq(fake:sign(134, 5, 5, "up"), nil, "unknown sign")
local broken = Dialogue.new({ member = function() return string.char(2, 0, 0, 0) end })
S.eq(broken:npc(72, 0), nil, "truncated message table")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local d = Dialogue.new(cart)
  local function readable(s)
    return type(s) == "string" and #s > 0 and not s:find("[%c{}]") and not s:find("  ")
  end
  local player = {name = "Alex", friendName = "Sam"}
  local npcs = {
    [33]={0,1,2,3}, [60]={1,2}, [62]={0,1}, [65]={0}, [66]={0},
    [67]={1,2}, [68]={1,2}, [69]={4,5,6}, [70]={0,1}, [71]={0},
    [72]={0,1}, [134]={0,1},
  }
  for map, ids in pairs(npcs) do
    for _, id in ipairs(ids) do
      S.check(readable(d:npc(map, id, player)), "NPC " .. map .. "/" .. id)
    end
  end
  S.check(d:npc(60, 2, player):find(player.name, 1, true), "NPC placeholder")
  S.check(d:sign(60, 693, 396, "up", player):find(player.name, 1, true), "home sign")
  S.check(d:sign(60, 688, 407, "up", player):find(player.friendName, 1, true), "neighbor sign")
  S.eq(d:sign(64, 6, 4, "left", player), nil, "directional prop")
  S.eq(d:sign(60, 682, 391, "up", player), nil, "hidden item is not a sign")
  S.eq(d:sign(61, 4, 3, "up", player), nil, "no unimplemented prompt")
  local Binary = require("src.import.gen5.Binary")
  local count = 0
  for map, zone in pairs({[33]=30, [60]=57, [61]=58, [63]=60, [64]=61, [67]=64, [384]=341}) do
    local r = Binary.reader(cart:member("a/0/3/2", zone))
    for i = 0, r.u32(0) - 1 do
      local p = 4 + i * 20
      local s = d:sign(map, r.u32(p + 4), r.u32(p + 8), "up", player)
      if readable(s) then count = count + 1 end
    end
  end
  S.eq(count, 26, "supported background event tiles")
end
S.finish()
