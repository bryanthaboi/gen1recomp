-- The Unova map, overlay 72. a/0/8/6 member 0 holds 61 places of 54
-- bytes and a/0/8/5 the pictures.
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Binary=require("src.import.gen5.Binary")
local Buttons=require("src.core.game5.menu.Buttons")
local TownMap={art="a/0/8/5",data="a/0/8/6",quiet=true}
local floor,min,max=math.floor,math.min,math.max
local common="a/0/8/3"
local missing="Missing or damaged Town Map data. Please re-import the game."
local none,cx,cy=65535,128,96
local cache=setmetatable({},{__mode="k"})

function TownMap.places(cart)
  if cache[cart] then return cache[cart] end
  local r=Binary.reader(cart:member(TownMap.data,0))
  assert(r.size==3294,"Invalid Town Map places")
  local list={}
  for i=0,60 do
    local v={}
    for k=0,26 do v[k]=r.u16(54*i+2*k) end
    local place={zone=v[0],x=v[2],y=v[3],snapX=v[4],snapY=v[5],
      fromX=v[6],fromY=v[7],toX=v[8],toY=v[9],radius=v[10],type=v[11],fly=v[12]==1,
      flag=v[15]~=none and v[15] or nil,secret=v[16]~=none and v[16] or nil,text=v[17],notes={},index=i+1,
      mark={sequence=v[24],x=(v[25]+32768)%65536-32768,y=v[26]}}
    for k=18,23 do place.notes[k-17]=v[k]~=none and v[k] or nil end
    list[i+1]=place
  end
  cache[cart]=list
  return list
end

-- Overlay 72 +0x12cc. The two places with a condition instead of a flag
-- are Liberty Garden and Unity Tower, overlay 10 0x02166cd0.
function TownMap.known(p,place)
  local visited=p.services and p.services.visited
  return place.flag~=nil and (p.flags[place.flag]==true or visited~=nil and visited[place.zone]==true)
end

function TownMap.hidden(p,place)
  if not place.secret then return false end
  if place.secret==61440 then
    return not require("src.core.game5.script.Giveaways").ticket(p,"liberty")
  end
  return not TownMap.known(p,place)
end

function TownMap.landing(p,place)
  return place.fly and TownMap.known(p,place) and not TownMap.hidden(p,place)
end

-- Overlay 10 0x02166c7c. The header names the outdoor zone of a room, and
-- 0x02171f2c moves two of them.
local moved={[264]=136,[241]=240}
function TownMap.current(g)
  local zone=g.field:zone(g.player.map)
  if not zone then return end
  local id=zone.parent
  if id==0x1a6 and g.player.services and g.player.services.escape then
    id=g.field:zone(g.field:mapName(g.player.services.escape.zone)).parent
  end
  id=moved[id] or id
  for _,place in ipairs(TownMap.places(g.cart)) do
    if place.zone==id then return place end
  end
end

function TownMap.name(g,place)
  return g.text:get(89,g.field:zone(g.field:mapName(place.zone)).place)
end

-- A point of the map on the lower screen, overlay 72 +0x1770.
local function at(s,x,y)
  return cx+(x-cx)*s.zoom-s.x,cy+(y-cy)*s.zoom-s.y
end

-- Overlay 72 +0x14f0 and ARM9 0x02051f34: a band along a line.
local function under(s,p)
  for _,place in ipairs(s.places) do
    if not TownMap.hidden(p,place) then
      local ax,ay=at(s,place.fromX,place.fromY)
      local bx,by=at(s,place.toX,place.toY)
      local dx,dy=bx-ax,by-ay
      local size=dx*dx+dy*dy
      local t=size>0 and ((s.cx-ax)*dx+(s.cy-ay)*dy)/size or -1
      local ex,ey=s.cx-ax-dx*t,s.cy-ay-dy*t
      local radius=place.radius*s.zoom
      if t>=0 and t<=1 and ex*ex+ey*ey<=radius*radius then return place end
    end
  end
end

TownMap.under=under

local function select(g,s,place)
  if s.place==place then return end
  s.place,s.since=place,g.time
  if place then g.audio:effect(0x548) end
end

local function pan(s,dx,dy)
  local k=(s.zoom-1)
  s.x=max(-128*k,min(128*k,s.x+dx))
  s.y=max(-96*k,min(72*k,s.y+dy))
end

-- Overlay 72 +0xb44. The cursor moves three units a tick and always
-- leans to a place within twelve units.
local function step(g,s,held)
  if s.change then
    local c=s.change
    c.tick=c.tick+1
    local t=c.tick/10
    s.zoom=c.from+(c.to-c.from)*t
    s.x,s.y=c.x*(1-t)+c.toX*t,c.y*(1-t)+c.toY*t
    if t>=1 then s.change=nil end
    return
  end
  local dx=(held.right and 1 or 0)-(held.left and 1 or 0)
  local dy=(held.down and 1 or 0)-(held.up and 1 or 0)
  if dx~=0 or dy~=0 then s.touch=nil end
  local mx,my=0,0
  if s.zoom==2 then
    if s.cy<16 and held.up then my=-4 elseif s.cy>136 and s.cy<=168 and held.down then my=4 end
    if s.cx<16 and held.left then mx=-4 elseif s.cx>240 and held.right then mx=4 end
    if mx~=0 or my~=0 then pan(s,mx,my) end
  end
  if s.touch then return end
  local vx,vy=0,0
  if dx~=0 or dy~=0 then
    local n=math.sqrt(dx*dx+dy*dy)
    vx,vy=3*dx/n,3*dy/n
  end
  if mx==0 and my==0 then
    local best,px,py=144*s.zoom,0,0
    for _,place in ipairs(s.places) do
      if not TownMap.hidden(g.player,place) then
        local x,y=at(s,place.snapX,place.snapY)
        local d=(x-s.cx)^2+(y-s.cy)^2
        if d<best then best,px,py=d,x-s.cx,y-s.cy end
      end
    end
    local n=max(1,math.sqrt(px*px+py*py))
    vx,vy=vx+px/n,vy+py/n
  end
  local function whole(v)
    if v==0 then return 0 end
    return v>0 and max(1,floor(v)) or min(-1,math.ceil(v))
  end
  s.cx=max(0,min(248,s.cx+whole(vx)))
  s.cy=max(8,min(168,s.cy+whole(vy)))
  select(g,s,under(s,g.player))
end

TownMap.step=step

function TownMap.update(g,dt,held)
  local s=g.service
  s.clock=s.clock+dt
  while s.clock>=1/60 do
    s.clock=s.clock-1/60
    step(g,s,held)
  end
end

local function zoom(g,s)
  if s.change then return end
  local out=s.zoom==2
  s.change={tick=0,from=s.zoom,to=out and 1 or 2,x=s.x,y=s.y,
    toX=out and 0 or s.cx-cx,toY=out and 0 or max(-96,min(72,s.cy-cy))}
  s.pressed=g.time
  s.place=nil
  g.audio:effect(out and 0x649 or 0x648)
end

local function choose(g,s)
  if s.mode=="fly" and s.place and TownMap.landing(g.player,s.place) then
    g.audio:effect(0x54c)
    g:resume(s.place)
    return true
  end
end

function TownMap.press(g,key)
  local s=g.service
  if s.reading then s.reading=nil return end
  if key=="b" or key=="start" then
    g.audio:effect(0x551)
    return g:resume()
  elseif key=="select" then return zoom(g,s)
  elseif key=="a" and not s.change and not choose(g,s) and s.place and not g.dualScreen then
    s.reading=true
  end
end

function TownMap.tap(g,x,y)
  local s=g.service
  if s.reading then s.reading=nil return end
  if y>=168 then
    if x>=200 then return TownMap.press(g,"b") end
    if x>=168 then return zoom(g,s) end
    return
  end
  if s.change then return end
  s.dragX,s.dragY=x,y
  s.touch,s.cx,s.cy=true,max(0,min(248,x)),max(8,min(168,y))
  local place=under(s,g.player)
  if place and place==s.place then return TownMap.press(g,"a") end
  select(g,s,place)
end

-- Overlay 72 pans the larger map with the stylus.
function TownMap.drag(g,x,y)
  local s=g.service
  if not s.touch or s.change or s.zoom~=2 or y>=168 then return end
  if s.dragX then
    pan(s,s.dragX-x,s.dragY-y)
    select(g,s,nil)
  end
  s.dragX,s.dragY=x,y
end

local function load(g)
  local cart,path=g.cart,TownMap.art
  local a={cells={},bank=assert(Animation.nanr(cart:member(path,19))),
    ground=Art.screen(cart,path,7,16,0,{wide=true}),
    roads=Art.screen(cart,path,5,17,0,{wide=true}),
    page=Art.screen(cart,path,6,15,1,{opaque=true}),
    footer=Art.screen(cart,common,28,29,27),keys={}}
  for _,i in ipairs({0,1}) do a.keys[i]=Art.cell(cart,common,20,21,i,19) end
  function a.sprite(sequence,tick,x,y)
    local frame=Animation.frame(a.bank,sequence,tick)
    local id=frame.index
    a.cells[id]=a.cells[id] or Art.cell(cart,path,8,12,id,2,nil,4)
    a.cells[id](floor(x+(frame.translate_x)),floor(y+(frame.translate_y)))
  end
  g.townMapArt=a
  return a
end

function TownMap.sprite(g,...) return (g.townMapArt or load(g)).sprite(...) end

-- Overlay 72 +0x139c: the picture of each kind of place, and the one
-- while the cursor is over it.
local looks={[0]={1,2},{},{nil,3},{13,3},{14,15},{16,18}}
local function mark(p,place,over)
  if TownMap.hidden(p,place) then return end
  local known=TownMap.known(p,place)
  if not known and place.type~=4 and place.type~=5 then return end
  if place.type==5 and known and not over then return 17 end
  return looks[place.type][over and 2 or 1]
end

local ink={color={9/31,9/31,9/31},shadow={20/31,20/31,20/31}}
local title={color=ink.color,shadow=ink.shadow,align="center"}
local white={color={1,1,1},shadow={0.33,0.33,0.33}}

function TownMap.upper(g)
  local lg,s=love.graphics,g.service
  local a=g.townMapArt or load(g)
  lg.setColor(1,1,1)
  lg.draw(a.page)
  local place=s.place
  if not place then return end
  g.font:draw(TownMap.name(g,place),128,48,title)
  g.font:draw(g.text:get(185,place.text),28,80,{color=ink.color,shadow=ink.shadow,spacing=16})
  if place.flag and not TownMap.known(g.player,place) then return end
  for i=1,6 do
    if place.notes[i] then
      g.font:draw(g.text:get(185,place.notes[i]),i<4 and 16 or 136,128+16*((i-1)%3),ink)
    end
  end
end

function TownMap.draw(g)
  local lg,s=love.graphics,g.service
  if s.reading then return TownMap.upper(g) end
  local a=g.townMapArt or load(g)
  local tick=floor(g.time*60)
  lg.setColor(1,1,1)
  lg.push()
  lg.translate(cx-s.x,cy-s.y)
  lg.scale(s.zoom)
  lg.draw(a.ground,-cx,-cy)
  lg.draw(a.roads,-cx,-cy)
  lg.pop()
  for i=#s.places,1,-1 do
    local place=s.places[i]
    local look=mark(g.player,place,place==s.place)
    if look then a.sprite(look,tick,at(s,place.x,place.y)) end
  end
  if s.home then a.sprite(6,tick,at(s,s.home.x,s.home.y)) end
  if s.place then
    local since=floor((g.time-s.since)*60)
    a.sprite(5,since,at(s,s.place.snapX,s.place.snapY))
    a.sprite(0,since,cx,cy)
    if since>=6 then g.font:draw(TownMap.name(g,s.place),16,6,ink) end
  end
  lg.draw(a.footer,0,0)
  local flash=s.pressed and g.time-s.pressed<8/60
  a.sprite((s.change and s.change.to==1 or not s.change and s.zoom==2) and (flash and 10 or 8) or flash and 9 or 7,
    0,168,168)
  a.keys[0](192,168)
  a.keys[1](224,168)
  if s.mode=="fly" then g.font:draw(g.text:get(185,0),16,174,white) end
  if not s.touch then a.sprite(4,0,s.cx,s.cy) end
end

function TownMap.release() end

-- Draws the whole map, 256 by 192, for callers outside this screen.
function TownMap.picture(g,x,y,scale)
  local lg=love.graphics
  local a=g.townMapArt or load(g)
  scale=scale or 1
  lg.draw(a.ground,x or 0,y or 0,0,scale,scale)
  lg.draw(a.roads,x or 0,y or 0,0,scale,scale)
end

-- One row for each place that isn't hidden. x and y are on the picture.
function TownMap.rows(g)
  local list,home={},TownMap.current(g)
  for _,place in ipairs(TownMap.places(g.cart)) do
    if not TownMap.hidden(g.player,place) then
      local tall,wide=place.fromX==place.toX,place.fromY==place.toY
      list[#list+1]={zone=place.zone,map=g.field:mapName(place.zone),name=TownMap.name(g,place),
        x=place.snapX,y=place.snapY,
        width=math.abs(place.toX-place.fromX)+(wide and 0 or 2*place.radius),
        height=math.abs(place.toY-place.fromY)+(tall and 0 or 2*place.radius),visited=TownMap.known(g.player,place),
        fly=TownMap.landing(g.player,place),current=place==home}
    end
  end
  return list
end

-- Opens the map to look at, or to pick a place to fly to.
function TownMap.open(g,mode)
  local ok,home=pcall(TownMap.current,g)
  if not ok then return g:say(missing) end
  local s={mode=mode or "look",places=TownMap.places(g.cart),home=home,
    zoom=1,x=0,y=0,cx=home and home.snapX or 128,cy=home and home.snapY or 96,
    clock=0,since=g.time}
  s.place=under(s,g.player)
  return require("src.core.game5.menu.Services").open(g,TownMap,s)
end

return TownMap
