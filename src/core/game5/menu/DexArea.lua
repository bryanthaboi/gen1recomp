-- The AREA page, overlay 208 0x021bf788. a/1/7/8 holds the places.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local TownMap=require("src.core.game5.menu.TownMap")
local Area={path="a/1/7/8"}
local path,common="a/1/5/9","a/0/8/3"
local floor,min,max=math.floor,math.min,math.max
local TURN,CHOOSE,BACK=0x54a,0x54c,0x551

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local light={color=rgb(255,255,255),shadow=rgb(165,165,173)}

local function id(s) return s.list[s.index] end

-- 0x021c1ad4. A flag, then a flag and 61 places for each season.
function Area.read(cart,species)
  local bytes=cart:member(Area.path,Species.base(species)-1)
  local area={seasonal=bytes:byte(1)==0}
  for season=1,4 do
    local from=2+62*(area.seasonal and season-1 or 0)
    area[season]={known=bytes:byte(from)==0,places={bytes:byte(from+1,from+61)}}
  end
  return area
end

local function now(s) return s.area[s.season] end

local function tick(g) return floor(g.time*60) end

function Area.enter(g,s,fresh)
  if fresh then s.season,s.map,s.rise=g.season,nil,0 end
  s.area=Area.read(g.cart,id(s))
  s.home,s.since=TownMap.current(g),g.time
end

-- 0x021c0ccc, 0x021c1920
local function look(g,s,x,y)
  local at=s.home
  s.map={places=TownMap.places(g.cart),zoom=1,x=0,y=0,clock=0,since=g.time,
    cx=x or at and at.x or 128,cy=y or at and at.y or 96,touch=x~=nil}
  s.map.place=TownMap.under(s.map,g.player)
  g.audio:effect(CHOOSE)
end

-- 0x021c1e10
local function season(g,s,by)
  s.season=(s.season-1+by)%4+1
  s.turned={at=g.time,by=by}
  s.since=g.time
  if s.map then
    s.map.touch=nil
    s.map.place=now(s).known and TownMap.under(s.map,g.player) or nil
  end
  g.audio:effect(TURN)
end

function Area.press(g,s,key)
  if (key=="l" or key=="r") and s.area.seasonal then
    season(g,s,key=="r" and 1 or -1)
    return true
  end
  if s.map then
    if key=="b" then
      s.map=nil
      g.audio:effect(BACK)
    end
    return true
  end
  if key=="a" then
    if s.area.seasonal or now(s).known then look(g,s) end
    return true
  end
end

-- 0x021c10b8
function Area.tap(g,s,x,y)
  if y>=168 then
    if not s.map then return end
    if x>=232 then Area.press(g,s,"b") end
    return true
  end
  if s.area.seasonal then
    if x<24 and y<16 then season(g,s,-1) return true end
    if x>=136 and x<160 and y<16 then season(g,s,1) return true end
    if x<160 and y<24 then return true end
  end
  if not s.map then
    if s.area.seasonal or now(s).known then look(g,s,min(248,x),max(8,y)) end
    return true
  end
  if now(s).known then
    local map=s.map
    map.touch,map.cx,map.cy=true,min(248,x),max(8,y)
    map.place=TownMap.under(map,g.player)
    map.since=g.time
    if map.place then g.audio:effect(CHOOSE) end
  end
  return true
end

function Area.update(g,s,dt,held)
  s.clock=(s.clock or 0)+dt
  while s.clock>=1/60 do
    s.clock=s.clock-1/60
    s.rise=max(0,min(64,s.rise+(s.map and 8 or -8)))
    if s.map and now(s).known then TownMap.step(g,s.map,held or {}) end
  end
end

function Area.ground(g,s,a,upper)
  if upper then return a.wall(3) end
  TownMap.picture(g)
end

local function plate(g,s,a,sequence,since,x,y)
  local bank=a.image("plates",function() return assert(Animation.nanr(g.cart:member(path,46))) end)
  local frame=Animation.frame(bank,sequence,since)
  a.cell(path,16,29,frame.index,6,floor(x+frame.translate_x),floor(y+frame.translate_y),nil,4)
end

-- 0x021c23bc
local function pulse(g,s)
  local phase=(floor((g.time-s.since)*60)+32)/64*2*math.pi
  return (floor((math.cos(phase)+1)/2*14)+1)/16
end

local function routes(g,s,a)
  local bank=a.image("routes",function() return assert(Animation.nanr(g.cart:member(path,45))) end)
  love.graphics.setColor(1,1,1,pulse(g,s))
  for i,place in ipairs(TownMap.places(g.cart)) do
    if now(s).places[i]~=0 and not TownMap.hidden(g.player,place) then
      local mark=place.mark
      a.cell(path,15,28,Animation.frame(bank,mark.sequence,0).index,5,mark.x,mark.y,nil,4)
    end
  end
  love.graphics.setColor(1,1,1)
end

-- 0x021c2238: the grass, the water and the rod.
local kinds={{bits=7,x=56,bank=-3},{bits=24,x=112,bank=-6},{bits=96,x=168,bank=-3}}

local function has(value,bits)
  return require("bit").band(value,bits)~=0
end

function Area.lit(s)
  local list={false,false,false}
  local place=s.map and now(s).known and s.map.place
  if not place then return list end
  for i,kind in ipairs(kinds) do list[i]=has(now(s).places[place.index],kind.bits) end
  return list
end

local function panel(g,s,a)
  local lg=love.graphics
  local y=-s.rise
  local put=require("src.core.game5.menu.DexDetail").put
  lg.setColor(1,1,1,0.75)
  local function part(bank,left,top,width,height)
    local image=a.image("panel"..bank,function()
      return Art.screen(g.cart,path,12,38,2,{height=256,bank=bank})
    end)
    lg.draw(image,lg.newQuad(left,top,width,height,image:getDimensions()),left,top+y)
  end
  part(0,0,0,256,224)
  part(0,0,248,256,8)
  local lit,left=Area.lit(s),0
  for i,kind in ipairs(kinds) do
    part(0,left,224,kind.x-left,24)
    part(lit[i] and 0 or kind.bank,kind.x,224,32,24)
    left=kind.x+32
  end
  part(0,left,224,256-left,24)
  lg.setColor(1,1,1)
  g.battle:icon({id=id(s)},40,160+y,0)
  put(g,g.battle:msg(234,189,g.text:get(70,id(s))),96,173+y,light)
  if s.map and s.map.place then put(g,TownMap.name(g,s.map.place),72,201+y,light) end
end

function Area.draw(g,s,a,upper)
  if upper then return panel(g,s,a) end
  local lg=love.graphics
  local put=require("src.core.game5.menu.DexDetail").put
  for _,place in ipairs(TownMap.places(g.cart)) do
    if place.secret and not TownMap.hidden(g.player,place) then
      TownMap.sprite(g,place.type==4 and 14 or 16,tick(g),place.x,place.y)
    end
  end
  if now(s).known then
    routes(g,s,a)
    if s.home then TownMap.sprite(g,6,tick(g),s.home.x,s.home.y) end
    local map=s.map
    if map then
      if map.place then
        TownMap.sprite(g,5,floor((g.time-map.since)*60),map.place.x,map.place.y)
      end
      if not map.touch then TownMap.sprite(g,4,0,map.cx,map.cy) end
    end
  else
    lg.setColor(1,1,1,0.75)
    plate(g,s,a,0,0,128,96)
    lg.setColor(1,1,1)
    put(g,g.text:get(234,128),128,81,light,"center")
  end
  if s.area.seasonal then
    local since=s.turned and floor((g.time-s.turned.at)*60) or 99
    local by=since<16 and s.turned.by
    plate(g,s,a,1,0,128,96)
    plate(g,s,a,by==-1 and 5 or 4,by==-1 and since or 0,128,96)
    plate(g,s,a,by==1 and 3 or 2,by==1 and since or 0,128,96)
    put(g,g.text:get(234,189+s.season),76,1,light,"center")
  end
end

function Area.footer(g,s,a)
  if not s.map then return end
  love.graphics.draw(a.footer)
  a.cell(common,20,21,1,19,232,168)
  return true
end

return Area
