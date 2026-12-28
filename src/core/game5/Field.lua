-- English Black. Outdoor coordinates are continuous across the 32-tile map
-- blocks. Interiors each start at (0,0). One grid supplies both the scene
-- and collision, including the trashed version of the player's room.
local Binary = require("src.import.gen5.Binary")
local Field = {}
Field.__index = Field

local zones = {bedroom=391, home=390, bianca=392, lab=396, town=389, route=317}
local rooms = {bedroom=505, home=504, bianca=502, lab=506}
local outdoor = {[23]=0, [22]=3, [21]=4}
local floor = math.floor

local function block(cart, index)
  local r = Binary.reader(cart:member("a/0/0/8", index))
  assert(r.sub(0,2) == "WB" and r.u16(2) == 3, "Invalid Black map block")
  local grid = r.u32(8)
  assert(r.u16(grid) == 32 and r.u16(grid+2) == 32, "Invalid Black tile grid")
  r.bounds(grid+4, 32*32*8)
  return {r=r, index=index, grid=grid+4}
end

-- Zone events have four byte-sized counts, followed by background events,
-- actors, warps and triggers. Warp coordinates are in sixteenths of a tile.
local function events(cart, zone)
  local r = Binary.reader(cart:member("a/1/2/5", zone))
  local data = {signs={}, actors={}, warps={}}
  local at = 8
  for _=1,r.u8(4) do
    data.signs[#data.signs+1] = {x=r.u32(at+8), y=r.u32(at+12)}
    at = at+20
  end
  for _=1,r.u8(5) do
    data.actors[r.u16(at)] = {x=r.u16(at+28), y=r.u16(at+30)}
    at = at+36
  end
  for i=0,r.u8(6)-1 do
    data.warps[i] = {zone=r.u16(at), anchor=r.u16(at+2), x=floor(r.u16(at+8)/16),
      y=floor(r.u16(at+12)/16), width=r.u16(at+14), height=r.u16(at+16)}
    at = at+20
  end
  return data
end

-- Staged actor positions override the default zone coordinates during
-- conversations. The sprite numbers here are texture members, not event IDs.
local function actors(z, map, stage)
  local list = {}
  local function put(id, kind, texture, dir, x, y)
    local obj = z.actors[id]
    list[#list+1] = {kind=kind, texture=texture, dir=dir,
      x=x or obj.x, y=y or obj.y, lift=kind=="gift" and 8 or 0}
  end
  if map=="bedroom" and stage==0 then
    put(2, "gift", 183, "down")
    put(0, "cheren", 12, "down", 6, 6)
    put(1, "bianca", 135, "down", 4, 6)
  elseif map=="home" then
    if stage==2 then put(0, "mom", 144, "left",4,2)
    else put(0, "mom", 144, stage==1 and "left" or "down") end
    if stage==1 then
      put(1, "bianca", 135, "right")
      put(2, "cheren", 12, "right")
    end
  elseif map=="bianca" then
    put(0, "dad", 29, "left")
    put(1, "local", 31, "right")
    if stage<3 then put(2, "bianca", 135, "right") end
  elseif map=="lab" then
    if stage<4 then put(0, "juniper", 110, "down") end
    if stage==3 then
      put(1, "bianca", 135, "up")
      put(2, "cheren", 12, "up")
    elseif stage==4 then
      put(1, "bianca", 135, "down",2,7)
      put(2, "cheren", 12, "down",5,7)
    end
  elseif map=="town" then
    put(0, "local", 25, "up")
    put(1, "local", 27, "right")
    put(2, "local", 14, "left")
    if stage==2 or stage==3 then
      put(4, "cheren", 12, "down")
      if stage==3 then put(3, "bianca", 135, "down") end
    elseif stage=="townMap" then
      put(5, "mom", 144, "up")
      put(3, "bianca", 135, "down", 777, 740)
      list[#list].hidden = true
      put(4, "cheren", 12, "down", 777, 740)
      list[#list].hidden = true
    elseif stage==4 then
      put(3, "bianca", 135, "down", 789, 736)
      put(4, "cheren", 12, "down", 787, 736)
    end
  elseif map=="route" then
    put(0, "local", 19, "left")
    put(1, "local", 23, "right")
    if stage==4 then
      put(2, "juniper", 110, "down")
      put(3, "cheren", 12, "right", 787, 732)
      put(4, "bianca", 135, "left", 789, 732)
    end
  end
  return list
end

function Field.new(cart)
  local self = setmetatable({cart=cart, blocks={}, zones={}, byZone={}}, Field)
  for map, id in pairs(zones) do
    local z = events(cart, id)
    self.byZone[id], self.zones[map] = map, z
    z.stages = {}
    for stage=0,5 do z.stages[stage] = actors(z, map, stage) end
    if map=="town" then z.stages.townMap = actors(z,map,"townMap") end
  end
  for _,id in pairs(rooms) do self:block(id) end
  self:block(633)
  for _,id in pairs(outdoor) do self:block(id) end
  return self
end

function Field:block(id)
  if not self.blocks[id] then self.blocks[id] = block(self.cart,id) end
  return self.blocks[id]
end

function Field.start()
  return "bedroom",5,6,"down"
end

function Field:room(p)
  if p.map=="bedroom" and (p.stage>0 or self.messy) then return 633 end
  return rooms[p.map]
end

-- The six zones use camera 0 (a/0/6/0) with target boxes in a/1/0/8.
-- Box limits refer to whole world units, with tile centers at 8 mod 16.
local bounds = {
  bedroom={72,120,45,105}, home={69,155,46,136},
  bianca={69,155,46,136}, lab={70,210,48,152},
}
local function limit(t,lo,hi)
  return (math.max(lo,math.min(hi,t*16+8))-8)/16
end

-- FIELD_CAMERA_ApplyToG3d moves the target four units upward, keeping
-- the eye at its original height. Express the result as a camera aimed
-- at the ground so taps and the mesh share a single projection.
local pitch = floor(9688/16)*math.pi/2048
local focal = 96/math.tan(floor(3640/16)*math.pi/2048)
local rise,run = 237*math.sin(pitch)-4,237*math.cos(pitch)
local distance = math.sqrt(rise^2+run^2)
local sine,cosine = rise/distance,run/distance
local ground = distance+4/sine
function Field:camera(p,x,y)
  local box = bounds[p.map]
  local a = self:pose(p)
  if a and a.pan then
    x,y = a.pan.fromX or x,a.pan.fromY or y
    x,y = x+(a.pan.x-x)*a.pan.t,y+(a.pan.y-y)*a.pan.t
  end
  if box then
    x,y = limit(x,box[1],box[2]),limit(y,box[3],box[4])
  end
  return x,y-cosine/(4*sine),focal/ground*(self.zoom or 1),sine,cosine,1/ground
end

-- Match the actor projection in the scene shader for touch controls.
function Field:playerPoint(p)
  local x,y,scale,s,c,inv = self:camera(p,p.x,p.y)
  local z = (p.y-y)*16
  local size = scale/(1-(2*s+z*c)*inv)
  return 128+size*(p.x-x)*16,96+size*(z*s-2*c-10)
end

function Field:actors(p)
  if p.map=="town" and p.stage==4 and not p.townMap then return self.zones.town.stages.townMap end
  if p.map=="lab" and p.stage==4 and p.townMap then return self.zones.lab.stages[5] end
  return self.zones[p.map].stages[p.stage]
end

function Field:pose(p)
  local a = self.animation
  if a and (a.map~=p.map or a.stage~=p.stage or a.townMap~=p.townMap) then
    self:clearAnimation()
  end
  return self.animation
end

function Field:clearAnimation()
  self.animation = nil
end

function Field:animate(p,name,dt)
  local a = self:pose(p)
  if not a or a.name~=name then
    a = require("src.core.game5.field.Movement").new(self,p,name,a)
    self.animation = a
  end
  local done = a:update(p,dt)
  if done and a.release then self:clearAnimation() end
  return done
end

local function link(self, warp)
  local map = self.byZone[warp.zone]
  if not map then return "end" end
  local target = self.zones[map].warps[warp.anchor]
  local x,y = target.x, target.y
  if map=="town" then return {map=map,x=x,y=y+1,dir="down"} end
  if map=="bedroom" then return {map=map,x=x-1,y=y,dir="left"} end
  if map=="home" and warp.anchor==1 then return {map=map,x=x+1,y=y,dir="right"} end
  return {map=map,x=x+floor(target.width/2),y=y-1,dir="up"}
end

function Field:tile(p,x,y)
  local zone = self.zones[p.map]
  if not zone or x<0 or y<0 then return "wall" end
  local index = self:room(p)
  if index then
    if x>=32 or y>=32 then return "wall" end
  else
    if floor(x/32)~=24 then return "wall" end
    index = outdoor[floor(y/32)]
    if not index then return "wall" end
    -- Nuvema's group event begins three steps before the map seam.
    if p.map=="town" and p.stage==4 and p.townMap and y==739 and x>=786 and x<=791 then
      return {map="route",x=788,y=732,dir="right"}
    end
    if p.map=="town" and y<736 or p.map=="route" and y>=736 then
      if x>=786 and x<=791 then
        local north = p.map=="town"
        return {map=north and "route" or "town", x=x, y=y, dir=north and "up" or "down"}
      end
      return "wall"
    end
    if y==672 and x>=788 and x<=793 then return "end" end
  end
  for _,a in ipairs(self:actors(p)) do
    if not a.hidden and x==a.x and y==a.y then return a.kind end
  end
  for _,warp in pairs(zone.warps) do
    if x>=warp.x and x<warp.x+warp.width and y>=warp.y and y<warp.y+warp.height then
      return link(self,warp)
    end
  end
  if not rooms[p.map] then
    for _,sign in ipairs(zone.signs) do
      if x==sign.x and y==sign.y then return "sign" end
    end
  end
  local b = self.blocks[index]
  local pos = b.grid+(x%32+y%32*32)*8
  local terrain, flags = b.r.u16(pos+4), b.r.u16(pos+6)
  -- Aletheia ov021/map_attr_types.h. The western water and its long-hop
  -- banks require field moves unavailable in this part of the story.
  if flags%2==1 or terrain>=61 and terrain<=68 then return "wall" end
  return terrain==4 and "grass" or "floor"
end

function Field:draw(p,time,offsetX,offsetY,stepDuration)
  self.arrival = nil
  if not self.scene then self.scene = require("src.core.game5.field.Scene").new(self) end
  self.scene:draw(p,time,offsetX or 0,offsetY or 0,stepDuration)
end

function Field.drawArrival(g,elapsed)
  local field = g.field
  if not field.arrival then
    local season = g.season or g.player.season or (os.date("*t").month-1)%4+1
    field.arrival = require("src.core.game5.field.Arrival").new(field.cart,season)
  end
  field.arrival:draw(elapsed)
end

-- English ov021/field_place_name fills a 32x2 tile window with black.
-- Letters start three frames apart at x=256, moving at -20 pixels/frame.
-- The original constant acceleration brings each to rest at its target.
function Field:banner(p,font,time)
  if time<0 or time>=2.5 or rooms[p.map] then return end
  if not self.names then
    local text = require("src.core.game5.Text").new(self.cart)
    self.names = {town=text:get(89,4),route=text:get(89,14)}
  end
  local name = self.names[p.map]
  local frame = floor(time*60)-#name-3
  local hold = 24+#name*3+30
  if frame<0 or frame>=hold+20 then return end
  local g = love.graphics
  local alpha = math.min(1,(hold+20-frame)/20)
  g.setColor(0,0,0,0.75*math.min(alpha,frame/10))
  g.rectangle("fill",0,8,256,16)
  g.setColor(1,1,1,1)
  local style = {color={1,1,1,alpha},shadow={14/31,14/31,14/31,alpha}}
  local target = 14
  for i=1,#name do
    local t = frame-24-i*3
    if t<0 then break end
    local ch = name:sub(i,i)
    local distance = 256-target
    local x = t>=floor(distance/10) and target or 256-20*t+100*t*t/distance
    if ch~=" " then font:draw(ch,x,9,style) end
    target = target+font:width(ch)+1
  end
end

return Field
