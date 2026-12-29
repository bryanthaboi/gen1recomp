-- ARM9 0x0202c794 chooses the weather of a zone. The numbers are the
-- cartridge's: 0 sun, 1 snow, 2 rain, 3 and 12 sandstorm, 4 blizzard,
-- 5 hail, 6 thunderstorm, 7 strong storm, 8 diamond dust, 9 mist.
local Clock=require("src.core.game5.Clock")
local GateBoard=require("src.core.game5.field.GateBoard")
local Roamers=require("src.core.game5.field.Roamers")
local Weather={}

-- Overlay 21 0x021aa69c.
local fights={[2]="rain",[6]="rain",[7]="rain",[3]="sand",[12]="sand",[4]="hail",[5]="hail"}

function Weather.natural(g)
  local p=g.player
  local zone=g.field.zone and g.field:zone(p.map)
  if not zone then return 0 end
  local storm=Roamers.weather(g)
  if storm then return storm end
  if zone.id==337 and p.flags and p.flags[0x96f] then
    return (g.version or g.cart and g.cart.version)=="white" and 6 or 7
  end
  local date=Clock.date(p)
  if (g.season or p.season)~=(date.month-1)%4+1 then return zone.weather or 0 end
  return GateBoard.weather(g.field,zone.id,date)
end

function Weather.current(g)
  local set=g.weather
  if set and set.map==g.player.map then return set.id end
  return Weather.natural(g)
end

function Weather.battle(g)
  return fights[Weather.current(g)]
end

function Weather.install(C)
  C[0x136]=function(s)
    local id=s:word()
    if id>=0x4000 and id~=0xffff then id=s:read(id) end
    local instant=s:value()
    s.g.weather=id~=0xffff and {map=s.g.player.map,id=id,instant=instant~=0} or nil
  end
end

return Weather
