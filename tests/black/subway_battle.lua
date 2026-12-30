-- Play the Singles test teams by touch. Read the game's command screen
-- and species types to pick attacks. Opponent teams and rolls vary.
local station=dofile("tests/black/subway_station.lua")
local rules=require("src.core.game4.battle.Rules")
local file=assert(io.open(core.paths.data.."/data/a/0/1/6","rb"))
local personal=require("src.import.gen5.Narc").open(file:read("*a")).member
file:close()
local function types(species)
  local a,b=personal(species):byte(7,8)
  return {primary=a>=9 and a+1 or a,secondary=b>=9 and b+1 or b}
end
local function choose()
  local msg=station.text()
  local raw=core:inspect()
  local id=tonumber(raw:match("side 2 (%d+)"))
  local opponent=tonumber(raw:match("side 3 (%d+)"))
  print(raw:match("side 2 ([^\n]+)"),raw:match("side 3 ([^\n]+)"))
  local target=types(opponent)
  local function value(kind,strength)
    return rules.multiplier(kind,target)*strength
  end
  local blocked=msg:find("disabled") or msg:find("torment") or msg:find("no PP")
  if id==245 then -- Suicune
    if msg:find("Water Absorb") or msg:find("Storm Drain") then return 4 end
    local ice=value(15,65)>value(11,97)
    if not blocked and value(2,40)>math.max(value(11,97),value(15,65)) then return 3 end
    if blocked then ice=not ice end
    return ice and 4 or 1
  elseif id==243 then -- Raikou
    if value(13,65)==0 and value(0,40)==0 then return nil end
    if value(13,65)==0 or msg:find("Lightningrod") or msg:find("Volt Absorb") then return 3 end
    return blocked and 1 or 4
  elseif id==580 then -- Ducklett
    return value(11,65)>value(2,60) and 2 or 1
  elseif id==511 then -- Pansage
    return value(12,52)>value(0,50) and 4 or 1
  end
  assert(id==499 or id==500,"expected Pignite or Emboar")
  if blocked then return 1 end
  if value(1,55)>value(10,95) then return 2 end
  if id==500 and value(0,80)>value(10,150) then return 4 end
  return 3
end

function station.fight()
  local nextSlot=2
  for _=1,70 do
    if not has(c.BLACK_BATTLE) then break end
    local slot=station.command() and choose()
    while f.battle_screen==198 or not slot do
      -- Switch out of a Ground/Ghost matchup that Raikou cannot damage.
      local forced=f.battle_screen==198
      if nextSlot>3 and not forced then slot=3 break end
      assert(nextSlot<=3,"no reserve")
      if not forced then tap(210,165) F(119) end
      F(74)
      tap(nextSlot==2 and 185 or 55,nextSlot==2 and 27 or 72)
      if forced then nextSlot=nextSlot+1 end
      F(55)
      tap(124,92)
      F(140)
      assert(M(1700,"B",16,function()
        return station.command() or f.battle_screen==198 or not has(c.BLACK_BATTLE)
      end))
      if not has(c.BLACK_BATTLE) then break end
      slot=station.command() and choose()
    end
    if not has(c.BLACK_BATTLE) then break end
    assert(station.command())
    tap(124,90)
    assert(M(120,0,16,function() return f.battle_screen==2 and f.battle_busy==0 end))
    tap(58+130*((slot-1)%2),56+48*math.floor((slot-1)/2))
    F(30)
    assert(M(3100,"B",16,function()
      return station.command() or not has(c.BLACK_BATTLE) or f.battle_screen==198
    end))
  end
  F(675)
  local msg=station.text()
  print(msg)
  return msg
end

return station
