-- Overlay 10 +0x92a0 to +0x96f8: the two Pokémon that travel Unova with
-- a storm. Script 674 starts Tornadus (index 1) in Black and Thundurus (index 0) in White.
local Clock=require("src.core.game5.Clock")
local DSHooks=require("src.mods.DSHooks")
local Runtime=require("src.mods.Runtime")
local Roamers={}

local nowhere=16
-- Overlay 10 0x021711c6.
local routes={[0]=319,321,326,329,331,337,345,348,355,365,368,370,374,378,383,387}
-- Overlay 10 0x021711a8, one row for each time of day.
local rows={[0]={0,1,15},{2,3,14},{4,5,6},{7,8,9},{10,11,12,13}}
local kinds={[0]={species=642,weather=6},{species=641,weather=7}}
-- ARM9 0x020113f0.
local limits={{5,10,17,20},{4,9,19,21},{6,10,17,20},{7,11,17,19}}

function Roamers.period(g)
  local d=Clock.date(g.player)
  local season=g.season or g.player.season or (d.month-1)%4+1
  local period=0
  for _,hour in ipairs(limits[season]) do if d.hour>=hour then period=period+1 end end
  return (period+4)%5
end

local function all(p)
  return p.services and p.services.roamers
end

local function place(at) return at~=nowhere and "ZONE_"..routes[at] or nil end
local function indexOf(g,entry)
  for index,row in ipairs(all(g.player)) do if row==entry then return index end end
end
local function moved(g,entry,from)
  if from==entry.at or not (DSHooks.live(g) and Runtime.wants("roamer.moved")) then return end
  Runtime.emit("roamer.moved",{index=indexOf(g,entry),slot=entry,species=DSHooks.named(g,"species",entry.mon.id),
    from=place(from),to=place(entry.at),reason="jump"})
end
function Roamers.met(g,entry)
  if not (DSHooks.live(g) and Runtime.wants("roamer.encountered")) then return end
  Runtime.emit("roamer.encountered",{index=indexOf(g,entry),slot=entry,species=DSHooks.named(g,"species",entry.mon.id),
    level=entry.mon.level,mapId=place(entry.at)})
end

local function move(g,entry,except)
  local at=entry.at
  if at~=nowhere and math.random(0,99)<20 then entry.at=nowhere return end
  local choices={}
  for _,id in ipairs(rows[Roamers.period(g)]) do
    if id~=at and id~=except then choices[#choices+1]=id end
  end
  entry.at=choices[math.random(#choices)]
end

function Roamers.state(p,index)
  local entry=all(p) and all(p)[index+1]
  return entry and entry.state or 0
end

function Roamers.start(g,index)
  local kind=assert(kinds[index],"unknown roaming Pokémon")
  local p=g.player
  if Roamers.state(p,index)==1 then return end
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  p.services.roamers=p.services.roamers or {{state=0},{state=0}}
  local entry=p.services.roamers[index+1]
  entry.mon=require("src.core.game5.Identity").gift(g.battle,p,kind.species,40)
  entry.at=nowhere
  move(g,entry,5)
  entry.state=1
  p.seen[tostring(kind.species)]=true
end

-- +0x9420 brings back only the ones that were defeated.
function Roamers.revive(g)
  for index in pairs(kinds) do
    if Roamers.state(g.player,index)==2 then Roamers.start(g,index) end
  end
end

function Roamers.moveAll(g)
  for _,entry in ipairs(all(g.player) or {}) do
    if entry.state==1 then
      local from=entry.at
      move(g,entry)
      moved(g,entry,from)
    end
  end
end

local function here(g,index)
  local entry=all(g.player) and all(g.player)[index+1]
  if not entry or entry.state~=1 or entry.at==nowhere then return end
  local zone=g.field:zone(g.player.map)
  if zone and zone.id==routes[entry.at] then return entry end
end

function Roamers.weather(g)
  for index=0,1 do if here(g,index) then return kinds[index].weather end end
end

-- Overlay 21 0x021a957c: half of the accepted grass and water encounters
-- become a roaming Pokémon that shares the route.
function Roamers.encounter(g)
  local found={}
  local lead
  for _,mon in ipairs(g.player.party) do
    if not mon.egg and mon.hp>0 then lead=mon break end
  end
  for index=0,1 do
    local entry=here(g,index)
    if entry and (not g.player.repelSteps or lead and entry.mon.level>=lead.level) then found[#found+1]=entry end
  end
  if #found==0 or math.random(0,999)<500 then return end
  return found[math.random(#found)]
end

-- Overlay 10 +0x9450.
function Roamers.finished(g,mon,result)
  local entry
  for _,row in ipairs(all(g.player) or {}) do if row.mon and row.mon==mon then entry=row end end
  if not entry then
    if math.random(0,99)<30 then Roamers.moveAll(g) end
    return
  end
  if result=="caught" then entry.state,entry.mon,entry.at=3,nil,nil
  elseif mon.hp==0 then entry.state,entry.mon,entry.at=2,nil,nil
  else
    for _,move in ipairs(mon.moves) do move.pp=g.battle:move(move.id).pp end
    Roamers.moveAll(g)
  end
end

function Roamers.valid(list,battle)
  if type(list)~="table" or #list~=2 then return false end
  for index,entry in ipairs(list) do
    if type(entry)~="table" then return false end
    local state=entry.state
    if type(state)~="number" or state<0 or state>3 or state%1~=0 then return false end
    if state==1 then
      if type(entry.at)~="number" or entry.at<0 or entry.at>nowhere or entry.at%1~=0
        or not battle:valid(entry.mon) or entry.mon.id~=kinds[index-1].species then return false end
    elseif entry.mon~=nil or entry.at~=nil then return false end
  end
  return true
end

function Roamers.install(C)
  C[0x1bc]=function(s) Roamers.start(s.g,s:value()) end
  C[0x1bd]=function(s)
    local index=s:value()
    s:write(s:word(),Roamers.state(s.g.player,index))
  end
end

return Roamers
