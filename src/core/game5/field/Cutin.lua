-- Overlay 21 +0x39f7c plays a field cut-in: two models and a particle
-- bank over a still of the map. Records are in a/1/1/7, models in a/1/1/5.
local Binary=require("src.import.gen5.Binary")
local Model=require("src.core.game4.title.Model")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Particles=require("src.core.game4.battle.Particles")
local Scenes=require("src.core.game5.Scenes")
local Scene3D=require("src.core.game5.field.Scene3D")
local rate=30
local Cutin={missing="Missing or damaged cut-in data. Please re-import Black."}

-- Overlay 21 0x021da720 lists the sounds of each record. The presented and
-- the kept badge share one list.
local badge={{1930,1},{2010,3},{1509,159},{2011,208},{1941,272},{1402,316}}
local cues={[11]={{1650,24}},[12]={{2028,1}},[13]={{1402,10},{2015,38},{1927,91}},
  [14]={{1522,1},{1998,22},{2015,46},{1895,117}},[15]={{1998,9},{1998,15},{1930,30},{1522,49}},
  [16]={{2006,1},{1941,38}},[17]={{1650,24}},[18]={{1650,24}},[19]={{2028,1}},[20]={{1990,1}},
  [23]={{1998,2},{1943,12},{1976,21}},[24]={{1423,10},{1423,27},{1423,41},{1449,52},{1941,75}},
  [25]={{1975,16},{1976,32}}}
Cutin.cues=cues
for id=2,10 do if id~=3 then cues[id]=badge end end
for id=42,49 do cues[id]=badge end

local function visibility(bytes,count)
  local r=Binary.reader(bytes)
  local block=r.u32(16)
  assert(r.sub(0,4)=="BVA0" and r.sub(block,4)=="VIS0","invalid visibility track")
  local dict=block+8
  local at=block+r.u32(dict+r.u16(dict+6)+4)
  local frames=r.u16(at+4)
  assert(r.u16(at+6)==count,"unexpected visibility track")
  return r.sub(at+12,math.ceil(frames*count/8)),frames
end

local function object(file,id,tracks)
  local obj={model=Model.new(file(id)),meshes={}}
  for _,n in ipairs(tracks) do
    if n~=0xffff then
      local bytes=file(n)
      local kind=bytes:sub(1,4)
      if kind=="BCA0" then obj.joints=Joints.new(bytes)
      elseif kind=="BMA0" then obj.color=Materials.colorAnimation(bytes)
      elseif kind=="BTA0" then obj.uv=Materials.textureAnimation(bytes)
      elseif kind=="BTP0" then obj.pattern=Materials.texturePattern(bytes)
      else obj.visibility,obj.frames=visibility(bytes,obj.model.count) end
    end
  end
  if obj.joints then
    assert(obj.joints.count==obj.model.count and (obj.frames or obj.joints.frames)==obj.joints.frames,
      "unexpected cut-in joints")
    obj.frames=obj.joints.frames
  end
  assert(obj.frames,"cut-in without a length")
  return obj
end

function Cutin.load(cart,id)
  local r=Binary.reader(cart:member("a/1/1/7",id))
  local function file(n) return cart:member("a/1/1/5",n) end
  local scene={objects={},painted=true,eye={0,0,700},focal=1400,frames=1,length=1,dim=r.u16(32)~=0}
  for i=0,1 do
    local model=r.u16(8+2*i)
    if model~=0xffff then
      assert(r.u16(12+2*i)==0,"unsupported cut-in delay")
      local at=16+8*i
      local obj=object(file,model,{r.u16(at),r.u16(at+2),r.u16(at+4),r.u16(at+6)})
      scene.objects[#scene.objects+1]=obj
      scene.frames=math.max(scene.frames,obj.frames)
    end
  end
  scene.length=scene.frames
  if r.u32(0)~=0xffff then
    local set=Particles.decode(file(r.u32(0)))
    local clouds={}
    for i=0,1 do
      local e=set.emitters[i]
      if e then
        local at=r.u16(4+2*i)+(e.offset or 0)
        clouds[#clouds+1]={set=set,e=e,at=at,untilFrame=at+e.span+e.life,
          origin={x=128+e.x*4096/172,y=96+e.y*4096/172}}
        scene.length=math.max(scene.length,at+e.span+e.life)
      end
    end
    scene.particles={clouds=clouds}
  end
  return scene
end

function Cutin.free(scene)
  if scene.portrait then scene.portrait:release() end
  Scene3D.release(scene)
  local cloud=scene.particles and scene.particles.clouds[1]
  for _,tex in pairs(cloud and cloud.set.textures or {}) do
    if tex.image then tex.image:release() end
    for _,quad in pairs(tex.quads or {}) do quad:release() end
  end
end

function Cutin.release(g)
  local scene=g.field.cutin
  g.field.cutin=nil
  if scene then Cutin.free(scene) end
end

-- Overlay 21 0x021c2918 copies the front sprite into the model's texture.
local function portrait(scene,mon,art)
  local base=require("src.core.game5.field.Scene").image
  scene.image=function(set,tex,...)
    if tex~=set.textures.poke_ci then return base(set,tex,...) end
    if not scene.portrait then
      local lg=love.graphics
      scene.portrait=lg.newCanvas(tex.width,tex.height,{dpiscale=1})
      scene.portrait:setFilter("nearest","nearest")
      lg.push("all")
      lg.reset()
      lg.setCanvas(scene.portrait)
      lg.clear(0,0,0,0)
      art:sprite(mon,tex.width/2,16+96,1,0,false,true)
      lg.pop()
    end
    return scene.portrait
  end
end

-- Record 3 slides a Pokémon across the field. Its cry starts after five
-- ticks, overlay 21 0x021c2854.
local function appear(g,scene,mon)
  if not g.battle.view then g.battle.view=require("src.core.game5.battle.View").new(g.cart,g.battle) end
  portrait(scene,mon,g.battle.view.art)
  scene.started=g.time
  g.field.cutin=scene
  Scenes.timed(g,"cutin",5/rate)
  g.audio:cry(mon.id)
  Scenes.timed(g,"cutin",scene.started+scene.length/rate-g.time)
  Cutin.release(g)
end

-- The screen turns white, the scene loads and comes out of the white.
function Cutin.play(g,id,mon)
  local ok,scene=pcall(Cutin.load,g.cart,id)
  assert(ok,scene)
  if mon then return appear(g,scene,mon) end
  Scenes.cover(g,"field",16,true)
  scene.started=g.time+16/60
  g.field.cutin=scene
  Scenes.reveal(g,16,true)
  Scenes.timed(g,"cutin",16/60)
  local at=0
  for _,cue in ipairs(cues[id] or {}) do
    if cue[2]>at then Scenes.timed(g,"cutin",scene.started+cue[2]/rate-g.time) at=cue[2] end
    g.audio:effect(cue[1])
  end
  local left=scene.started+scene.length/rate-g.time
  if left>0 then Scenes.timed(g,"cutin",left) end
  Cutin.release(g)
end

function Cutin.render(scene,tick)
  local lg=love.graphics
  if scene.dim then
    lg.setColor(0,0,0,0.5)
    lg.rectangle("fill",require("src.core.ds.FieldLayer").bounds(2))
    lg.setColor(1,1,1,1)
  end
  if tick<scene.frames then
    lg.clear(false,false,true)
    assert(Scene3D.draw(scene,1,tick))
  end
  if scene.particles then
    scene.particles.frame=tick
    Particles.draw(lg,scene.particles)
  end
end

function Cutin.draw(field,time)
  local scene=field.cutin
  love.graphics.push("all")
  local ok,err=pcall(Cutin.render,scene,math.max(0,math.floor((time-scene.started)*rate+1e-6)))
  love.graphics.pop()
  if not ok then error(err,0) end
end

return Cutin
