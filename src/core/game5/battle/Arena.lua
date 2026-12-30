-- Overlay 21 0x021aa304 names a battlefield by the background type of the
-- zone and the ground under the player. a/1/5/2 turns the pair into models
-- (overlay 94 0x021f7668).
local Binary=require("src.import.gen5.Binary")
local Light=require("src.core.game5.field.Light")
local Arena={archive="a/1/5/2",models="a/0/1/1"}
local none=0xffffffff

-- Overlay 21 0x021d8ea0.
local terrain={[0]=4,[2]=2,[3]=1,[4]=5,[5]=5,[6]=5,[7]=5,[8]=5,[9]=5,[10]=10,[11]=8,[12]=8,[14]=7,
  [15]=7,[16]=13,[17]=4,[19]=4,[20]=11,[22]=14,[23]=12,[24]=13,[25]=8,[27]=4,[28]=9,[30]=3,[31]=0,
  [32]=4,[33]=5,[34]=5,[35]=8,[48]=10,[61]=6,[63]=6,[67]=6,[124]=8,[161]=1,[190]=1}

-- ARM9 0x0202a420: Ghetsis brings his own ground.
local classes={[82]=16}

-- Overlay 10 0x0216ea32: Professor Juniper always shows a catch on Route 1.
Arena.route={background=0,terrain=5}

function Arena.terrain(attr) return terrain[attr] or 0 end

function Arena.at(g,kind)
  local p,field=g.player,g.field
  local zone=field:zone(p.map)
  local season=g.season or p.season
  local place=kind~="tutorial" and {background=zone.background,terrain=Arena.terrain(field:attribute(p,p.x,p.y))}
    or {background=Arena.route.background,terrain=Arena.route.terrain}
  place.season,place.light=season,Light.member(field,zone,season)
  return place
end

-- The counters of the Global Terminal, zone 41.
function Arena.hall(g)
  local p={map="zone:41",x=10,y=5}
  local zone,season=g.field:zone(p.map),g.season or 1
  return {background=zone.background,terrain=Arena.terrain(g.field:attribute(p,p.x,p.y)),
    season=season,light=Light.member(g.field,zone,season)}
end

function Arena.classTerrain(place,class)
  local own=classes[class]
  if not own then return place end
  return {background=place.background,terrain=own,season=place.season,light=place.light}
end

function Arena.ids(cart,place,season)
  local rows=Binary.reader(cart:member(Arena.archive,0))
  local row=place.background*36
  local lit,seasonal=rows.u8(row)~=0,rows.u8(row+1)~=0
  local s=seasonal and season-1 or 0
  local fields=Binary.reader(cart:member(Arena.archive,1))
  local stages=Binary.reader(cart:member(Arena.archive,2))
  local field,stage=rows.u8(row+2+place.terrain)*64,4+rows.u8(row+19+place.terrain)*68
  local function pick(r,at)
    local id=r.u32(at+s*4)
    return id~=none and id or r.u32(at)
  end
  return {field=pick(fields,field),joints=pick(fields,field+16),stage=pick(stages,stage),lit=lit}
end

-- ARM9 0x0209e054.
local weathers={rain=7,hail=8,sand=9}

function Arena.color(cart,place,season,date,weather)
  local path,member=Light.tables,place.light
  if weathers[weather] then path,member="a/0/6/2",weathers[weather] end
  local list=Light.table(cart,path,member)
  return list[Light.pick(list,season,date.hour*60+date.min)].lamps[1].color
end

return Arena
