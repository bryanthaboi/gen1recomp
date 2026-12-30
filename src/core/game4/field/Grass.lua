-- Field effects are fixed to tiles. A step can finish before the blades
-- settle, and the next step (or the follower) can already be in progress.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Movement = require("src.core.game4.field.Movement")
local Grass = {}
Grass.__index = Grass

local archive = "a/1/0/3"
local resources = {
  [2] = {texture=25, sequence=140}, -- tall grass
  [3] = {texture=21, sequence=146}, -- very tall grass
  -- Not grass, but drawn in the same way. See Ground.lua.
  foam = {texture=18, sequence=144},
  dust = {texture=20, sequence=145},
  bud = {texture=26, sequence=149},
}
local last = 12
local snow = 168 -- hides shadows as well, but has no blades

function Grass.new(cart,world)
  return setmetatable({cart=cart, world=world, frames={}, tiles={}}, Grass)
end

-- Each sequence has separate texture and palette indices. The very
-- tall grass switches palettes as well as textures during a shake.
function Grass:frame(kind,tick)
  if not self.frames[kind] then
    local res = resources[kind]
    local set = Nitro.textures(self.cart:member(archive,res.texture))
    local r = Binary.reader(self.cart:member(archive,res.sequence))
    local n = r.u32(0)
    assert(n>0 and 4+4*n==r.size and r.u16(4)==0, "Invalid grass animation")
    local frames,poses = {},{}
    for i=0,n-1 do
      local start = r.u16(4+i*2)
      local tex,pal = r.u8(4+2*n+i),r.u8(4+3*n+i)
      local key = tex*256+pal
      if not poses[key] then
        local texture = assert(set.textureByIndex[tex])
        poses[key] = {width=texture.width, height=texture.height,
          rgba=Nitro.pixels(set,texture,assert(set.paletteByIndex[pal]))}
      end
      frames[start] = poses[key]
    end
    for i=1,last do frames[i]=frames[i] or frames[i-1] end
    self.frames[kind] = frames
  end
  return self.frames[kind][math.min(tick,last)]
end

local function behavior(self,map,x,z)
  if x%1~=0 or z%1~=0 then return end
  local kind = (self.world:tile(map,x,z) or 0)%256
  if resources[kind] then return kind end
end

local function tile(self,map,x,z)
  local kind=behavior(self,map,x,z)
  if not kind then return end
  for _,t in ipairs(self.tiles) do
    if t.map==map and t.x==x and t.z==z then return t end
  end
  local t = {map=map,x=x,z=z,kind=kind}
  self.tiles[#self.tiles+1] = t
  return t
end

-- Start on a field update, independent of how often the scene renders.
function Grass:step(target,time)
  local t = tile(self,target.map,target.x,target.z)
  if t then t.start=time end
end

-- ApplyMovement updates actors in place, unlike free movement. Its
-- displacement is measured from the start of each individual command.
function Grass:script(map,tracks,time)
  for _,track in ipairs(tracks) do
    if track.time==0 and not track.actor.hidden and not track.jump
        and (track.dx~=0 or track.dz~=0) then
      self:step({map=map,x=track.x+track.dx,z=track.z+track.dz},time)
      if track.partner and not track.partner.hidden then
        self:step({map=map,x=track.x,z=track.z},time)
        if track.partner.large and track.pz==track.z then self:step({map=map,x=track.px,z=track.pz},time) end
      end
    end
  end
end

-- A stationary actor loaded in grass immediately gets the resting pose.
-- Moving actors occupy their destination from the start of the step.
function Grass:cover(map,actor)
  if actor.jump or actor.y then return false end
  local pos = actor.target or actor
  -- A very large Pokémon that looks to the side stands on the tile behind too.
  if actor.large and (actor.dir=="left" or actor.dir=="right") then
    local back = tile(self,pos.map or map,pos.x+(actor.dir=="left" and 1 or -1),pos.z)
    if back then back.occupied=true end
  end
  if (self.world:tile(pos.map or map,pos.x,pos.z) or 0)%256==snow then return true end
  local t = tile(self,pos.map or map,pos.x,pos.z)
  if t then
    t.occupied=true
    return true
  end
  -- The follower's shadow stays hidden for the whole step out of grass.
  local prev=actor.followFrom
  return prev and behavior(self,map,prev.x,prev.z)~=nil or false
end

function Grass:each(map,time,draw)
  for i=#self.tiles,1,-1 do
    local t = self.tiles[i]
    local tick = t.start and math.floor((time-t.start)*Movement.rate+1e-6) or last+1
    if t.map~=map or tick<0 or (tick>last and not t.occupied) then
      table.remove(self.tiles,i)
    else
      draw(t.x,t.z,self:frame(t.kind,tick))
      t.occupied=false
    end
  end
end

return Grass
