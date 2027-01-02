-- English Black. Outdoor coordinates are continuous across the 32-tile map
-- blocks. Interiors each start at (0,0). One grid supplies both the scene
-- and collision, including the trashed version of the player's room.
local Maps = require("src.core.game5.field.Maps")
local Rails = require("src.core.game5.field.Rails")
local Elevation = require("src.core.game5.field.Elevation")
local Tilt = require("src.core.ds.Tilt")
local VoidFill = require("src.core.ds.VoidFill")
local Binary = require("src.import.gen5.Binary")
local CasteliaGates = require("src.core.game5.field.CasteliaGates")
local BlackCity = require("src.core.game5.field.BlackCity")
local Field = {}
Field.__index = Field
local floor = math.floor

local function lifts()
  return require("src.core.game5.field.Lifts")
end

local function iceGym()
  return require("src.core.game5.field.IceGym")
end

local function dragons()
  return require("src.core.game5.field.Dragons")
end

local function league()
  return require("src.core.game5.field.League")
end

local function warpResources(zone)
  if zone==97 or zone==98 then return lifts() end
  if zone==108 then return require("src.core.game5.field.CannonView") end
  if zone==114 then return iceGym() end
  if zone==121 then return dragons() end
  if zone==137 then return league() end
end

-- Staged actor positions override the default zone coordinates during
-- conversations. Keep the script and texture from the same actor record.
local function actors(z, map, stage)
  local list = {}
  local function put(id, kind, dir, x, y)
    local obj = z.actors[id]
    list[#list+1] = {id=id,script=obj.script,kind=kind,texture=obj.texture,dir=dir,
      x=x or obj.x, y=y or obj.y, lift=kind=="gift" and 8 or 0}
  end
  if map=="bedroom" and stage==0 then
    put(2, "gift", "down")
    put(0, "cheren", "down", 6, 6)
    put(1, "bianca", "down", 4, 6)
  elseif map=="home" then
    if stage==2 then put(0, "mom", "left",4,2)
    else put(0, "mom", stage==1 and "left" or "down") end
    if stage==1 then
      put(1, "bianca", "right")
      put(2, "cheren", "right")
    end
  elseif map=="bianca" then
    put(0, "dad", "left")
    put(1, "local", "right")
    if stage<3 then put(2, "bianca", "right") end
  elseif map=="lab" then
    if stage<4 then put(0, "juniper", "down") end
    if stage==3 then
      put(1, "bianca", "up")
      put(2, "cheren", "up")
    elseif stage==4 then
      put(1, "bianca", "down",2,7)
      put(2, "cheren", "down",5,7)
    end
  elseif map=="town" then
    put(0, "local", "up")
    put(1, "local", "right")
    put(2, "local", "left")
    if stage==2 or stage==3 then
      put(4, "cheren", "down")
      if stage==3 then put(3, "bianca", "down") end
    elseif stage=="townMap" then
      put(5, "mom", "up")
      put(3, "bianca", "down", 777, 740)
      list[#list].hidden = true
      put(4, "cheren", "down", 777, 740)
      list[#list].hidden = true
    elseif stage==4 then
      put(3, "bianca", "down", 789, 736)
      put(4, "cheren", "down", 787, 736)
    end
  elseif map=="route" then
    put(0, "local", "left")
    put(1, "local", "right")
    if stage==4 then
      put(2, "juniper", "down")
      put(3, "cheren", "right", 787, 732)
      put(4, "bianca", "left", 789, 732)
    end
  end
  return list
end

function Field.new(cart)
  local self = setmetatable({cart=cart, blocks={}, zones={}}, Field)
  Maps.init(self,cart)
  return self
end

function Field:mapName(id)
  return self.byZone[id]
end

function Field:isRailMap(map)
  return not Rails.isMixed(map) and map~="zone:121" and self:supportsRail(map)
end

function Field:supportsRail(map)
  return map=="zone:121" or map=="zone:137" or Rails.supports(self.ids[map])
end

function Field:railData(map)
  if map=="zone:121" then return dragons().load(self) end
  if map=="zone:137" then return league().load(self) end
  return Rails.data(self,map)
end

-- Failed lookups are cached so a broken exit cannot repeatedly parse a
-- corrupt member on every frame. Never create an entry for an unknown ID.
function Field:zone(map)
  local id = self.ids[map]
  if not id then return end
  if self.zones[map]==nil then
    local ok,z = pcall(Maps.zone,self,id)
    self.zones[map] = ok and z or false
    if not ok then self.lastError=z end
  end
  return self.zones[map] or nil
end

function Field:block(id)
  if not id or id<0 then return end
  if self.blocks[id] then return self.blocks[id] end
  if id>=self.cart:archive("a/0/0/8").count then return end
  if self.blocks[id]==nil then
    local ok,b = pcall(Maps.block,self.cart,id)
    self.blocks[id] = ok and b or false
    if not ok then self.lastError=b end
  end
  return self.blocks[id] or nil
end

function Field.start()
  return "bedroom",5,6,"down"
end

function Field:cell(p,cx,cy)
  local z = self:zone(p.map)
  if not z then return end
  local index,owner = Maps.cell(z,cx,cy,p.season,p)
  if not index then return end
  if p.map=="bedroom" and self.messy then index=633 end
  if BlackCity.uses(index) then index=BlackCity.block(self,p,z.id,index) end
  return index,owner
end

-- Blocks 104, 106 and 204 fill the map of Unova between its places.
local fillers={[104]="trees",[106]="water",[204]="trees"}
function Field:surroundings(p,season)
  local z=self:zone(p.map)
  local m=z and not z.indoor and z.matrix
  if not (m and m.owners) then return end
  if not m.void then
    m.void=VoidFill.new(fillers,m.width,m.height,function(x,y) return Maps.cell(z,x,y,season,p) end)
  end
  return m.void:beside(0,0) and m.void or nil
end

function Field:room(p)
  local z = self:zone(p.map)
  if z and not z.matrix.owners and z.matrix.width==1 and z.matrix.height==1 then
    return (self:cell(p,0,0))
  end
end

-- A single room may have a 64-tile collision grid (block 120).
-- Its mesh still occupies just one matrix cell, even past tile 31.
function Field:gridCell(p,x,y)
  local index,owner=self:cell(p,floor(x/32),floor(y/32))
  if index then return index,owner end
  if x<0 or y<0 or x>=64 or y>=64 then return end
  local room=self:room(p)
  local block=room and self:block(room)
  if block and block.grid and x<block.width and y<block.height then
    return room,self.ids[p.map]
  end
end

-- Zone byte 0x1d selects a camera in a/0/6/0 and word 0x20 an area in
-- a/1/0/8 that the target stays in, both in world units.
-- The eye sits on the preset's arm from the player, while the look
-- target is moved by the preset's offset (overlay 21, 0x0218e540).
-- Express the result as a camera aimed at the ground so taps and the
-- mesh share a single projection.
local function s32(r,at)
  local v=r.u32(at)
  return (v>=0x80000000 and v-0x100000000 or v)/4096
end
function Field:lens(id)
  self.lenses=self.lenses or {}
  local lens=self.lenses[id]
  if lens then return lens end
  self.presets=self.presets or Binary.reader(self.cart:member("a/0/6/0",0))
  local r,at=self.presets,id*44
  local pitch=floor(r.u16(at+4)/16)*math.pi/2048
  local up,back=s32(r,at+36),s32(r,at+40)
  local rise,run=r.u32(at)*math.sin(pitch)-up,r.u32(at)*math.cos(pitch)-back
  local distance=math.sqrt(rise^2+run^2)
  local sine,cosine=rise/distance,run/distance
  local ground=distance+up/sine
  local focal=96/math.tan(floor(r.u16(at+18)/16)*math.pi/2048)
  -- A camera that follows nobody has its place in the offset instead.
  lens={sine=sine,cosine=cosine,ground=ground,shift=(back-up*cosine/sine)/16,scale=focal/ground,
    focal=focal,length=r.u32(at),pitch=r.u16(at+4),yaw=r.u16(at+6),side=s32(r,at+32),up=up,back=back,
    follows=r.u32(at+28)~=0}
  self.lenses[id]=lens
  return lens
end

-- Members 0 to 254 and 256 on hold one rectangle: left, right, top, bottom.
local function reach(self,z)
  if z.reach==nil then
    local id=self.headers.u16(z.id*48+0x20)
    z.reach=false
    if id~=0xffff then
      local r=Binary.reader(self.cart:member("a/1/0/8",id))
      if r.u32(0)==1 then
        z.reach={}
        for i=1,4 do
          local v=r.u32(8+4*i)
          z.reach[i]=(v>=0x80000000 and v-0x100000000 or v)
        end
      end
    end
  end
  return z.reach
end

local function limit(t,lo,hi)
  return (math.max(lo,math.min(hi,t*16+8))-8)/16
end

function Field:preset(p)
  return self:lens(floor(self.headers.u8(self.ids[p.map]*48+0x1d)/2))
end

function Field:confine(p,x,y)
  local box=reach(self,self:zone(p.map))
  if box then return limit(x,box[1],box[2]),limit(y,box[3],box[4]) end
  return x,y
end

function Field:camera(p,x,y)
  if self.gateCamera and self.gateCamera.map==p.map then
    return self.gateCamera:project(x,y,self.zoom)
  end
  local a = self:pose(p)
  if a and a.pan then
    x,y = a.pan.fromX or x,a.pan.fromY or y
    x,y = x+(a.pan.x-x)*a.pan.t,y+(a.pan.y-y)*a.pan.t
  end
  x,y=self:confine(p,x,y)
  local lens=self:preset(p)
  local scale,sine,cosine,inv=lens.scale*(self.zoom or 1),lens.sine,lens.cosine,1/lens.ground
  local ground
  sine,cosine,inv,ground=Tilt.ground(sine,cosine,inv,scale,self.tilt or 0,self.extent)
  return x,y+lens.shift,scale,sine,cosine,inv,ground
end

-- Match the actor projection in the scene shader for touch controls.
function Field:playerPoint(p)
  local tx,ty=p.x,p.y
  if p.map=="zone:121" and p.rail~=nil then
    -- The Gym's camera keeps the grid orientation on raised paths.
    local wx,_,wz=dragons().world(self,p,p.x,p.y,p.rail)
    if not wx then return end
    tx,ty=wx-0.5,wz-0.5
  elseif p.rail or Rails.isMixed(p.map) then
    return require("src.core.game5.field.RailCamera").playerPoint(self,p)
  end
  local x,y,scale,s,c,inv = self:camera(p,tx,ty)
  local z = (ty-y)*16
  local size = scale/(1-(2*s+z*c)*inv)
  return 128+size*(tx-x)*16,96+size*(z*s-2*c-10)
end

-- Zone 7's three curtain actors mark the left end of each seven-tile
-- gap. Script 14 advances the puzzle variable only on the correct switch.
function Field:curtains(p)
  if p.map~="zone:7" then return end
  local progress=p.vars and p.vars[0x4082] or 0
  local z=self:zone(p.map)
  local gates={}
  for id=4,6 do
    local actor=z.actors[id]
    if actor and actor.model==185 and progress<id-2 then gates[#gates+1]=actor end
  end
  return gates
end

local Records=require("src.core.game5.activities.MusicalRecords")
local function visible(p,a)
  if p.map=="zone:7" and a.model==185 then return false end
  if CasteliaGates.hidden(p,a) then return false end
  if not Records.present(p,a) then return false end
  return a.flag==0 or not (p.flags and p.flags[a.flag])
end

local Idle=require("src.core.game5.field.Idle")
local function people(self,p)
  local z = self:zone(p.map)
  if not z then return {} end
  local stage = p.stage or 0
  if p.map=="town" and stage==4 and not p.townMap then stage="townMap"
  elseif p.map=="lab" and stage==4 and p.townMap then stage=5 end
  -- After the first clear the homecoming scripts use the zone actors,
  -- including their live hide flags and positions, even at stage 5.
  if not p.postgame and p.map:sub(1,5)~="zone:"
    and (stage=="townMap" or stage<5 or stage==5 and p.map~="route") then
    if not z.stages[stage] then z.stages[stage] = actors(z,p.map,stage) end
    return z.stages[stage]
  end
  local changes=p.services and p.services.objects[p.map]
  local removed=p.services and p.services.removed
  removed=removed and removed.map==p.map and removed.ids
  local mine=p.map=="zone:97" and lifts()
  local stadium=z.id>=79 and z.id<=87 and require("src.core.game5.script.Stadium")
  local list = {}
  for _,a in ipairs(z.list) do
    if stadium then a=stadium.applyActor(self,p,z,a) end
    local show = visible(p,a) and not (removed and removed[a.id]) and (not mine or mine.visible(self,p,a))
    if p.map=="route" and stage==5 then
      if a.id==2 then show=false end
      if a.id==3 or a.id==4 then show=show and p.vars and p.vars[0x407c]==1 end
      if a.id<2 then a.kind="local" end
    end
    local obj=changes and changes[a.id]
    if show and obj and not obj.cut and not obj.sunk then
      local copy={}
      for k,v in pairs(a) do copy[k]=v end
      copy.x,copy.y,copy.dir=obj.x,obj.y,obj.dir or a.dir
      list[#list+1]=Idle.at(self,p,copy)
    elseif show and not obj then list[#list+1]=Idle.at(self,p,a) end
  end
  if z.id>=195 and z.id<=197 then
    require("src.core.game5.field.Stones").append(p,list)
  elseif z.id==76 then require("src.core.game5.script.SubwayStop").append(self,p,list)
  elseif z.id==294 or z.id==295 then require("src.core.game5.script.Entralink").append(self,p,z.id,list)
  elseif z.id>=280 and z.id<=288 then require("src.core.game5.script.DreamForest").append(self,p,z.id,list)
  else BlackCity.append(self,p,z.id,list) end
  return list
end

function Field:actors(p)
  local list=people(self,p)
  local extras=self.extras and self.extras[p.map]
  local traits=self.traits and self.traits[p.map]
  if not extras and not traits then return list end
  local all={}
  for i,a in ipairs(list) do
    local trait=traits and traits[a.id]
    if trait then
      a=setmetatable({passable=trait.passable},{__index=a})
      if trait.model then a.model,a.texture,a.look=trait.model,self.models[trait.model],trait.look end
    end
    all[i]=a
  end
  for _,a in ipairs(extras or {}) do all[#all+1]=a end
  return all
end

local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}
Field.stride=16/60
function Field:striding(p,id,time)
  local step=self.strides and self.strides[p.map] and self.strides[p.map][id]
  local t=step and (time-step.since)/Field.stride
  return t and t>=0 and t<1 and t or nil,step
end

function Field:cast(p,time)
  local list=self:actors(p)
  if not (self.strides and self.strides[p.map]) then return list end
  local out={}
  for i,a in ipairs(list) do
    local t,step=self:striding(p,a.id,time)
    if t then
      local d=offsets[step.dir]
      a=setmetatable({x=a.x-d[1]*(1-t),y=a.y-d[2]*(1-t),frame=t<0.5 and 1+(a.x+a.y)%2 or 0},{__index=a})
    end
    out[i]=a
  end
  return out
end

function Field:covers(a,x,y)
  local solid=self.solids and self.solids[a.model]
  if not solid then return a.x==x and a.y==y end
  return x>=a.x and x<a.x+solid.width and y<=a.y and y>a.y-solid.depth
end

function Field:filled(p,x,y)
  local z=self:zone(p.map)
  for id,change in pairs(p.services and p.services.objects[p.map] or {}) do
    local actor=change.sunk and z.actors[id]
    if actor and self:covers({model=actor.model,x=change.x,y=change.y},x,y) then return true end
  end
  return false
end

function Field:objectAt(p,x,y,rail)
  if p.map=="zone:121" and p.rail~=false then return dragons().objectAt(self,p,x,y) end
  local z = self:zone(p.map)
  if not z then return end
  if z.id==97 or z.id==98 then
    local sign=lifts().sign(self,p,x,y)
    if sign then return sign end
  end
  rail=rail or p.rail or nil
  local moved=p.services and p.services.signs and p.services.signs[p.map]
  for _,a in ipairs(self:actors(p)) do
    -- The library shelf is the moving model for the four book signs.
    if not a.hidden and rail==a.rail and self:covers(a,x,y)
      and not (z.id==18 and a.id==3 and a.model==185) then return a end
  end
  -- The mine reuses the same panel coordinates on different floors.
  if z.id==97 then return end
  for _,sign in ipairs(z.signs) do
    local pos=moved and moved[sign.id] or sign
    if sign.rail==rail and pos.x==x and pos.y==y then
      if pos==sign then return sign end
      return {id=sign.id,kind=sign.kind,type=sign.type,script=sign.script,
        facing=sign.facing,x=x,y=y,height=pos.height}
    end
  end
end

local function contains(rect,x,y)
  return x>=rect.x and x<rect.x+rect.width and y>=rect.y and y<rect.y+rect.height
end

function Field:triggerAt(p,x,y,running)
  local z = self:zone(p.map)
  if not z then return end
  for _,trigger in ipairs(z.triggers) do
    if trigger.rail==p.rail and contains(trigger,x,y) and (p.vars and p.vars[trigger.var] or 0)==trigger.value then
      if z.id<160 or z.id>164 or self:attribute(p,x,y)~=124
        or require("src.core.game5.field.RelicCastle").active(p,trigger,x,y,running) then
        return trigger
      end
    end
  end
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

local function coordinate(n)
  return type(n)=="number" and n>=0 and n<=65535 and n%1==0
end

-- nil selects the ground, true the upper grid, false an invalid transition.
-- A player underneath can cross the log but cannot climb its side.
local function layer(self,block,p,x,y)
  if p.map=="zone:208" then return require("src.core.game5.field.Dragonspiral").layer(block,p,x,y) end
  if p.map~="zone:155" then return Elevation.layer(self,p,x,y) end
  local pos=x%32+y%32*32
  local log=block.logs and block.logs[pos]
  local deck=block.decks
  local dx,dy=x-(p.x or x),y-(p.y or y)
  if dx==0 and dy==0 then
    if p.upper~=nil then return p.upper==true and (log~=nil or deck~=nil and deck[pos]==true) end
    return
  end
  if math.abs(dx)+math.abs(dy)~=1 then return end
  local d=dx+dy*32
  local from=pos-d
  -- Deck entries are false on the dry banks and true over the water.
  -- Stay on a span until reaching a bank, including lateral steps.
  if deck and (p.upper and deck[from] or deck[from]==false) then
    if deck[pos] then return true end
    if p.upper and deck[pos]==nil then return false end
    return
  end
  local prev=block.logs and block.logs[from]
  if p.upper or prev and block.r.u32(block.grid+from*8)==prev.height then
    if not prev or math.abs(d)~=prev.stride then return false end
    if log==prev then return true end
    if from~=prev.first and from~=prev.last then return false end
  end
  if log then
    if pos==log.first and d==log.stride or pos==log.last and d==-log.stride then return true end
    if block.r.u32(block.grid+pos*8)==log.height then return false end
  end
end

local function tileOffset(block,x,y,upper)
  return (upper and block.upper or block.grid)+(x%block.width+y%block.height*block.width)*8
end

local function terrain(block,x,y,upper)
  if not block or not block.grid then return "wall" end
  local pos = tileOffset(block,x,y,upper)
  local attr,flags = block.r.u16(pos+4),block.r.u16(pos+6)
  if flags%2==1 or attr>=61 and attr<=68 then return "wall" end
  return (attr==4 or attr==6) and "grass" or "floor"
end

local function gridAttributes(self,p,x,y)
  if not coordinate(x) or not coordinate(y) then return end
  local index,owner=self:gridCell(p,x,y)
  if self:mapName(owner)~=p.map then return end
  local b=self:block(index)
  if b and b.grid then
    local upper=layer(self,b,p,x,y)
    if upper~=false then
      local at=tileOffset(b,x,y,upper)
      return b.r.u16(at+4),b.r.u16(at+6)
    end
  end
end

-- The terrain and flags of one tile: 1 blocks, 2 is water and 4 has
-- wild Pokémon.
function Field:surface(p,x,y)
  return gridAttributes(self,p,x,y)
end

-- Overlay 21 0x021ab5ac surfs by the water flag. 64 is a waterfall.
function Field:water(p,x,y)
  local attr,flags=gridAttributes(self,p,x,y)
  return flags~=nil and flags%4==2 and attr~=64
end

function Field:walkable(p,x,y)
  local attr,flags=gridAttributes(self,p,x,y)
  return flags~=nil and flags%2==0 and not (attr>=61 and attr<=68)
end

function Field:attribute(p,x,y)
  if p.map=="zone:121" then return (dragons().attribute(self,p,x,y)) end
  if p.map=="zone:137" and p.rail~=nil then return league().attribute(self,p,x,y) end
  if p.rail then return Rails.attribute(self,p,x,y) end
  return (gridAttributes(self,p,x,y))
end

-- Ordinary land encounters use the active grid's permission bit, not
-- the grass animation. Water has its own tables (field +0x2248c).
function Field:encounterMethod(p)
  if p.rail~=nil then return end
  local attr,flags=gridAttributes(self,p,p.x,p.y)
  if p.map=="zone:424" and attr==61 and p.services and p.services.surf==p.map then return 4,false end
  if not flags or floor(flags/4)%2==0 or flags%2==1 then return end
  if flags%4==2 then return 4,false end
  local dark=attr==6 or attr==34 or attr==7 or attr==9
  return dark and 2 or 1,attr==10
end

function Field:step(p,dir)
  if p.map=="zone:121" then return dragons().step(self,p,dir) end
  if p.map=="zone:137" then return league().step(self,p,dir) end
  if p.map=="zone:214" then return require("src.core.game5.field.VictoryRoad").step(self,p,dir) end
  if p.rail~=nil then return Rails.step(self,p,dir) end
  local x,y=Rails.adjacent(p.x,p.y,dir)
  if not x then return "wall" end
  local kind,err,upper=self:tile(p,x,y)
  if p.map=="zone:114" and kind=="wall" and not err then
    return iceGym().step(self,p,dir,x,y)
  end
  if Rails.isMixed(p.map) and kind=="wall" and not err and self:attribute(p,p.x,p.y)==163 then
    local _,flags=gridAttributes(self,p,x,y)
    if flags and flags%2==1 then return Rails.fromGrid(self,p,dir) end
  end
  return kind,x,y,nil,err,upper
end

-- The destination's direction faces away from the door. Test the landing
-- directly against the grid to avoid following circular pairs of warps.
function Field:warp(p,zone,anchor)
  local resources=warpResources(zone)
  if resources then
    local ok,err=resources.available(self)
    if not ok then return nil,err end
  end
  local map = self:mapName(zone)
  local z = map and self:zone(map)
  local target = z and z.warps[anchor]
  if not target then return nil,"Missing Black warp destination" end
  local dir,w,h = target.dir,target.width,target.height
  if w==0 or h==0 or not dir and target.rail then return nil,"Invalid Black warp anchor" end
  if zone==137 and target.rail then return league().landing(self,p,target) end
  if target.rail then return Rails.landing(self,p,map,target) end
  local ax,ay = target.x+floor(w/2),target.y+floor(h/2)
  local x,y = ax,ay
  if dir=="up" then y=target.y-1
  elseif dir=="down" then y=target.y+h
  elseif dir=="left" then x=target.x-1
  elseif dir=="right" then x=target.x+w end
  local landing = setmetatable({map=map,x=x,y=y,rail=false},{__index=p})
  local index,owner = self:gridCell(landing,x,y)
  -- The side doors of zone 16 open onto alleys one tile wide.
  if owner==zone and terrain(self:block(index),x,y)=="wall" then
    x,y=ax,ay
    landing.x,landing.y=x,y
    index,owner=self:gridCell(landing,x,y)
  end
  if owner~=zone or terrain(self:block(index),x,y)=="wall" then return nil,"Blocked Black warp landing" end
  landing=require("src.core.game5.script.Opening").landing(self,landing,z)
  local obj = self:objectAt(landing,x,y)
  if obj and (obj.kind~="sign" or obj.type==1) then return nil,"Occupied Black warp landing" end
  return {map=map,x=x,y=y,dir=dir or p.dir}
end

-- A one-tile alley leaves the player on the door square itself.
function Field:onAnchor(p)
  local z=self:zone(p.map)
  for i=0,z.warpCount-1 do
    local w=z.warps[i]
    if not w.rail and contains(w,p.x,p.y) then
      local x,y=w.x-1,w.y
      if w.dir=="right" then x=w.x+w.width
      elseif w.dir=="up" then x,y=w.x,w.y-1
      elseif w.dir=="down" then x,y=w.x,w.y+w.height end
      local index=self:gridCell(p,x,y)
      return not w.dir or not index or terrain(self:block(index),x,y)=="wall"
    end
  end
  return false
end

function Field:tile(p,x,y,rail)
  if p.map=="zone:121" then
    if not coordinate(x) or not coordinate(y) then return "wall" end
    return dragons().tile(self,p,x,y,rail)
  end
  if p.map=="zone:137" and (p.rail~=nil or rail~=nil) then return league().tile(self,p,x,y,rail) end
  if p.rail~=nil then return Rails.tile(self,p,x,y,rail or p.rail) end
  if not coordinate(x) or not coordinate(y) then return "wall" end
  local index,owner = self:gridCell(p,x,y)
  local block = self:block(index)
  if not block or not block.grid then return "wall" end
  local map = self:mapName(owner)
  local z = self:zone(map)
  if not z then return "wall" end
  local upper=layer(self,block,p,x,y)
  if upper==false then return "wall" end
  local kind = terrain(block,x,y,upper)
  -- The resident-built groves use 33 for tall grass and 61 for ponds.
  if z.id==BlackCity.whiteZone then
    local attr=block.r.u16(tileOffset(block,x,y,upper)+4)
    if kind=="floor" and attr==33 then kind="grass"
    elseif attr==61 and p.services and p.services.surf==map then kind="floor" end
  end
  if z.id==97 then kind=lifts().tile(self,p,x,y) end
  if map~=p.map then
    local from=self:zone(p.map)
    if not from or z.matrix~=from.matrix then return "wall" end
    local surf=false
    if kind=="wall" then
      local s=p.services
      if not s or s.surf~=p.map or s.dive or p.upper or upper
          or not p.x or not p.y or math.abs(x-p.x)+math.abs(y-p.y)~=1 then
        return "wall"
      end
      if not self:water(p,p.x,p.y) then return "wall" end
      local pos=tileOffset(block,x,y,upper)
      local attr,flags=block.r.u16(pos+4),block.r.u16(pos+6)
      if flags%4~=2 or attr==64 then return "wall" end
      surf=true
    end
    local dest = setmetatable({map=map,x=x,y=y},{__index=p})
    if self:objectAt(dest,x,y) then return "wall" end
    local dir = floor(p.x/32)~=floor(x/32) and (x>p.x and "right" or "left")
      or (y>p.y and "down" or "up")
    return {map=map,x=x,y=y,dir=dir,upper=upper,seamless=true,surf=surf or nil}
  end
  -- Nuvema's group event begins three steps before the matrix seam.
  if map=="town" and p.stage==4 and p.townMap and y==739 and x>=786 and x<=791 then
    return {map="route",x=788,y=732,dir="right"}
  end
  if map==CasteliaGates.map then
    if CasteliaGates.blocked(self,p,x,y) then return "wall" end
    -- Only a step has an approach direction. Tile probes and saves also
    -- query the doorway itself without moving through it.
    if p.x and p.y and math.abs(x-p.x)+math.abs(y-p.y)==1
      and (CasteliaGates.wallAt(self,x,y) or CasteliaGates.wallAt(self,p.x,p.y))
      and not CasteliaGates.canCross(self,p,p.x,p.y,x,y) then return "wall" end
  end
  local curtains=self:curtains(p)
  if curtains then
    for _,a in ipairs(curtains) do
      if y==a.y and x>=a.x and x<a.x+7 then return "wall" end
    end
  end
  local obj = self:objectAt(p,x,y)
  if obj and obj.passable then obj=nil end
  -- Someone on a bridge leaves the way beneath it open, and the reverse.
  if obj and obj.altitude and p.x and p.y and math.abs(x-p.x)+math.abs(y-p.y)==1
    and (Elevation.standing(self,p,obj)~=nil)~=(upper==true) then obj=nil end
  if obj and obj.kind~="sign" then return obj.kind end
  local placed=p.services and p.services.warps and p.services.warps[map]
  for i=0,z.warpCount-1 do
    local warp = z.warps[i]
    if z.id==194 then warp=require("src.core.game5.script.Opening").warp(p,z,i) end
    local pos=placed and placed[i]
    if pos then warp=setmetatable({x=pos.x,y=pos.y},{__index=z.warps[i]}) end
    -- The stadium lobbies reuse a field return anchor as the square
    -- for a transfer script. Other sentinel destinations stay blocked.
    local arrivalOnly=warp.zone==65535 and (z.id==79 and i==1 or z.id==84 and i==2)
    if not arrivalOnly and not warp.rail and contains(warp,x,y) and not BlackCity.shut(self,p,z.id,i) then
      -- The staircase can also be approached from behind the shelf.
      if z.id==18 and warp.zone==19 and (p.vars and p.vars[0x408a] or 0)<7 then return "wall" end
      local target,err=self:warp(p,warp.zone,warp.anchor)
      if err then
        local resources=warpResources(warp.zone)
        if err==Rails.missing or resources and err==resources.missing then return "wall",err end
      end
      return target or "wall"
    end
  end
  if obj and (obj.type==1 or kind=="wall") then return "sign" end
  if kind=="wall" and p.services then
    local attr=self:attribute(p,x,y)
    if p.services.surf==map and self:water(p,x,y) then return "floor" end
    if attr==29 and self:filled(p,x,y) then return "floor" end
  end
  if kind~="wall" and Elevation.steep(self,p,x,y) then return "wall" end
  return kind,nil,upper
end

-- A ledge is still a wall for interactions, scripts and save validation.
-- Only a walking step from its high side can reach the lower tile.
function Field:ledge(p,x,y)
  if p.upper or p.rail then return end
  local dx,dy=x-p.x,y-p.y
  if math.abs(dx)+math.abs(dy)~=1 then return end
  local attr=dx==1 and 114 or dx==-1 and 115 or dy==-1 and 116 or 117
  if not attr or self:attribute(p,x,y)~=attr then return end
  if self:tile(p,x,y)~="wall" or self:objectAt(p,x,y) then return end
  local lx,ly=x+dx,y+dy
  local kind=self:tile(p,lx,ly)
  if (kind=="floor" or kind=="grass") and not self:objectAt(p,lx,ly) then
    return kind,lx,ly
  end
end

function Field:view()
  if not self.scene then self.scene = require("src.core.game5.field.Scene").new(self) end
  return self.scene
end

function Field:draw(p,time,offsetX,offsetY,stepDuration,motion)
  self.arrival = nil
  self:view():draw(p,time,offsetX or 0,offsetY or 0,stepDuration,motion)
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
  if time<0 or time>=2.5 then return end
  local z = self:zone(p.map)
  if not z or z.indoor then return end
  if not self.names then
    self.text = require("src.core.game5.Text").new(self.cart)
    self.names = {}
  end
  local name = self.names[z.place]
  if not name then
    -- Both timing and glyph placement count characters, including é.
    name = {}
    for ch in self.text:get(89,z.place):gmatch("[^\128-\191][\128-\191]*") do
      name[#name+1] = ch
    end
    self.names[z.place] = name
  end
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
  for i,ch in ipairs(name) do
    local t = frame-24-i*3
    if t<0 then break end
    local distance = 256-target
    local x = t>=floor(distance/10) and target or 256-20*t+100*t*t/distance
    if ch~=" " then font:draw(ch,x,9,style) end
    target = target+font:width(ch)+1
  end
end

return Field
