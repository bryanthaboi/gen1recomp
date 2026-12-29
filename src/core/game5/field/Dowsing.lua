-- The Dowsing Machine, overlay 33. It stays on the lower screen while the
-- player walks and points at the nearest hidden item.
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Clock=require("src.core.game5.Clock")
local Dowsing={item=471}
local floor=math.floor
local path,common="a/1/9/5","a/0/8/3"
local missing="Missing or damaged Dowsing Machine data. Please re-import Black."
local near,out=8,9

-- 0x021f0dc8: the clips of both rods and the arrow, and the arrow's place.
local signs={[0]={0,0,0,88},{1,1,1,104},{3,3,3,64},{2,2,2,64},{5,5,5,88},{7,7,7,104},{4,4,4,88},
  {6,6,6,104},{4,5,0,152},{5,4,0,88}}

function Dowsing.toggle(g)
  if g.dowsing then g.dowsing=nil return true end
  if not require("src.core.game5.field.Moves").open(g) then return false end
  if not pcall(g.cart.archive,g.cart,path) then g:say(missing) return true end
  g.dowsing={sign=out,since=g.time,wait=0}
  return true
end

-- Member 13 covers 32 by 24 tiles around the player.
local function items(g,s)
  local p,field=g.player,g.field
  if s.map==p.map and s.x==p.x and s.y==p.y then return s.items end
  s.map,s.x,s.y,s.items=p.map,p.x,p.y,{}
  if p.rail~=nil then return s.items end
  local seen={}
  for y=p.y-11,p.y+12 do
    for x=p.x-15,p.x+16 do
      local _,owner=field:gridCell(p,x,y)
      if owner and not seen[owner] then
        seen[owner]=true
        local zone=field:zone(field:mapName(owner))
        for _,sign in ipairs(zone and zone.signs or {}) do
          local dx,dy=sign.x-p.x,sign.y-p.y
          if sign.script>=8000 and sign.script<=8176 and dx>=-15 and dx<=16 and dy>=-11 and dy<=12 then
            local flag=require("src.core.game5.script.Rewards").hiddenFlag(g.cart,sign.script)
            s.items[#s.items+1]={flag=flag,far=dx*dx+dy*dy,sign=s.zones:byte(dx+16+(dy+11)*32)}
          end
        end
      end
    end
  end
  return s.items
end

function Dowsing.find(g,s)
  s.zones=s.zones or g.cart:member(path,13)
  local best
  for _,item in ipairs(items(g,s)) do
    if item.sign~=out and not g.player.flags[item.flag] and (not best or item.far<best.far) then best=item end
  end
  return best and best.sign or out,best and best.flag
end

-- Once a field tick. Track pitch uses 64 units per semitone.
function Dowsing.update(g)
  local s=g.dowsing
  if not s or g.mode~="field" then return end
  local sign,flag=Dowsing.find(g,s)
  if sign==near then
    if s.sign~=near or s.wait==0 and not g.audio:effectPlaying(0x760) then
      g.audio:effect(0x760,2^(0x180/768))
      s.wait=6
    elseif s.wait>0 and not g.audio:effectPlaying(0x760) then s.wait=s.wait-1 end
  elseif sign~=out and (sign~=s.sign or flag~=s.flag) then g.audio:effect(0x760) end
  if sign~=s.sign then
    g.audio:effect(0x762)
    s.since=g.time
  end
  s.sign,s.flag=sign,flag
end

function Dowsing.close(g)
  g.audio:effect(0x556)
  g.dowsing=nil
end

function Dowsing.tap(g,x,y)
  if x>=232 and y>=168 then Dowsing.close(g) end
end

-- 0x021f0dbc: tiles, cells and clips of the rods, the arrow and the ring.
local kinds={rod={3,4,8},arrow={11,5,9},ring={12,6,10}}

local function art(g)
  if g.dowsingArt then return g.dowsingArt end
  local a={panel=Art.screen(g.cart,path,2,7,0,{opaque=true}),footer=Art.screen(g.cart,common,28,29,27),
    back=Art.cell(g.cart,common,20,21,0,19)}
  for name,row in pairs(kinds) do
    a[name]={cells={},bank=assert(Animation.nanr(g.cart:member(path,row[3])))}
  end
  g.dowsingArt=a
  return a
end

local function clip(g,name,sequence,tick,x,y)
  local kind,row=art(g)[name],kinds[name]
  local frame=Animation.frame(kind.bank,sequence,tick)
  local id=frame.index
  kind.cells[id]=kind.cells[id] or Art.cell(g.cart,path,row[1],row[2],id,1,nil,1)
  local lg=love.graphics
  lg.push()
  lg.translate(x+frame.translate_x,y+frame.translate_y)
  lg.rotate(frame.rotation*math.pi/32768)
  lg.scale(frame.scale_x/4096,frame.scale_y/4096)
  kind.cells[id](0,0)
  lg.pop()
end

function Dowsing.draw(g)
  local s,a=g.dowsing,art(g)
  local sign,tick=signs[s.sign],floor((g.time-s.since)*60+1e-6)
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.panel)
  -- 0x021f00f4: the hands blend at 1/16 over 7/16 of the panel.
  for pass=1,2 do
    if pass==1 then
      love.graphics.setColor(0,0,0,9/16)
    else
      love.graphics.setBlendMode("add")
      love.graphics.setColor(1,1,1,1/16)
    end
    if s.sign~=near and s.sign~=out then clip(g,"arrow",sign[3],tick,128,sign[4]) end
    if s.sign==near then clip(g,"ring",0,tick,128,96) end
    clip(g,"rod",sign[1],tick,80,96)
    clip(g,"rod",sign[2],tick,176,96)
  end
  love.graphics.setBlendMode("alpha")
  love.graphics.setColor(1,1,1)
  -- It darkens during an event.
  if g.script then
    love.graphics.setColor(0,0,0,0.5)
    love.graphics.rectangle("fill",0,0,256,192)
    love.graphics.setColor(1,1,1)
  end
  love.graphics.draw(a.footer)
  a.back(232,168)
  Clock.draw(g.cart,g.player)
end

-- One screen has no room for it, so it sits in a corner.
local corner={x=160,y=120,scale=0.375}

function Dowsing.inset(g)
  love.graphics.push()
  love.graphics.translate(corner.x,corner.y)
  love.graphics.scale(corner.scale,corner.scale)
  Dowsing.draw(g)
  love.graphics.pop()
end

function Dowsing.touch(g,x,y)
  x,y=(x-corner.x)/corner.scale,(y-corner.y)/corner.scale
  if x<0 or y<0 or x>=256 or y>=192 then return false end
  if y>=144 and x>=208 then Dowsing.close(g) end
  return true
end

return Dowsing
