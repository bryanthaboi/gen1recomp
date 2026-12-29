-- The Bicycle, and the Pokémon under the player on water. Overlay 21
-- 0x021d890c lists the player's forms: 1 cycles, 2 surfs and 3 dives.
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Ride={item=450,archive="a/0/7/5"}
local floor=math.floor
local order={up=0,down=1,left=2,right=3}

local function zone(g) return g.field.zone and g.field:zone(g.player.map) end

function Ride.floating(p)
  local s=p.services
  return s~=nil and (s.surf==p.map or s.dive~=nil)
end

-- Overlay 21 0x021ab4b8. The player can't get on or off on these tiles.
local fixed={[8]=true,[9]=true,[15]=true,[0xbe]=true,[0xbf]=true}

-- Overlay 10 +0xf3a4 checks the zone and the tile.
function Ride.usable(g)
  local p,z=g.player,zone(g)
  if not z or Ride.floating(p) then return false end
  if fixed[g.field:attribute(p,p.x,p.y)] then return false end
  return p.cycling==true or z.cycling
end

-- Overlay 21 0x02188bf8.
function Ride.toggle(g)
  local p=g.player
  if not Ride.usable(g) then return false end
  if p.cycling then p.cycling=nil
  else
    p.cycling=true
    g.audio:effect(0x55f)
    require("src.core.game5.script.Postgame").record(p,3,1)
  end
  Ride.tune(g)
  return true
end

function Ride.tune(g)
  g:music(require("src.core.game5.Story").fieldMusic(g))
end

-- ARM9 0x02029eb0.
function Ride.music(p,z)
  if not z or not z.rideMusic then return end
  if p.cycling then return 0x3f4 end
  if p.services and p.services.surf==p.map then return 0x3f5 end
end

-- Overlay 21 0x02188406 puts the Bicycle away on arrival.
function Ride.arrive(g)
  local z=zone(g)
  if g.player.cycling and (not z or not z.cycling) then g.player.cycling=nil end
end

-- Overlay 21 0x021acdc4 moves the Pokémon up and down by quarter units
-- each tick. The wake trails 64 units at most and catches up by four.
function Ride.update(g,dt)
  local p,field=g.player,g.field
  if g.motion then field.pedaled=g.time end
  if not Ride.floating(p) then field.float=nil return end
  local f=field.float
  local motion=g.motion
  local t=motion and 1-motion.elapsed/motion.duration or 0
  local x=(p.x+(motion and motion.x or 0)*t)*16
  local y=(p.y+(motion and motion.y or 0)*t)*16
  if not f or f.map~=p.map or f.dir~=p.dir then
    f={map=p.map,dir=p.dir,x=x,y=y,bob=f and f.bob or 1,step=f and f.step or 0.25,time=0,lag=0}
    field.float=f
  end
  f.time=f.time+dt
  while f.time>=1/30 do
    f.time=f.time-1/30
    f.bob=f.bob+f.step
    if f.bob>=4 then f.bob,f.step=4,-0.25 elseif f.bob<=1 then f.bob,f.step=1,0.25 end
    if not motion then f.lag=math.max(0,f.lag-4) end
  end
  f.lag=math.min(64,f.lag+math.abs(x-f.x)+math.abs(y-f.y))
  f.x,f.y=x,y
end

-- Overlay 21 0x021d9198, 0x021d91b0 and 0x021d91c8.
local body={up=math.pi,down=0,left=-math.pi/2,right=math.pi/2}
local wake={up={0,0,14},down={math.pi,0,-14},left={math.pi/2,14,0},right={-math.pi/2,-14,0}}

function Ride.draw(scene,p,time,meshes,animate,draw)
  local f=scene.field.float
  if not f or not Ride.floating(p) then return end
  if not scene.mount then
    local cart=scene.cart
    local function load(id,joints)
      local bytes=cart:member(Ride.archive,id)
      return meshes(bytes,Nitro.textures(bytes),nil,joints)
    end
    scene.mount={load(0x31),load(0x36,Joints.new(cart:member(Ride.archive,0x6b)))}
    scene.mount.uv=Materials.textureAnimation(cart:member(Ride.archive,0x85))
  end
  local mount=scene.mount
  draw(mount[1],0,f.bob-1,0,body[p.dir],1)
  local size=f.lag/64
  if size<0.01 then return end
  local frame=floor(30*time)
  animate(mount[2],frame)
  for _,part in ipairs(mount[2]) do
    if mount.uv.tracks[part.material] then
      local m=mount.uv:sample(frame%mount.uv.frames,part.material)
      part.scroll={m.offsetU,m.offsetV}
    end
  end
  local at=wake[p.dir]
  draw(mount[2],at[2],f.bob-5,at[3],at[1],size)
end

-- Texture sheet, frame, lift and depth of the player, or nil on foot.
function Ride.sprite(field,p,dir,time,moving,frame)
  local girl=p.gender=="girl"
  if Ride.floating(p) then
    return girl and 11 or 8,order[dir],field.float and field.float.bob+1 or 2,5
  end
  if p.cycling then
    local rolling=moving or field.pedaled and time-field.pedaled<0.1
    return girl and 10 or 7,rolling and order[dir]*3+frame or 12+order[dir],0,0
  end
end

return Ride
