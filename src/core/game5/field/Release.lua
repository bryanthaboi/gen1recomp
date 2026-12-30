-- Overlay 59 +0x2f8..+0x772: a Poké Ball flies to a spot, opens or takes
-- the Pokémon back, and a disguise breaks. Archive a/2/0/4 members 4 to 7
-- open the ball, members 0 to 3 close it, a/2/1/8 is the disguise.
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Forest=require("src.core.game5.field.Forest")
local Scenes=require("src.core.game5.Scenes")
local floor=math.floor
local rate=30
local Release={}

local kinds={
  open={"a/2/0/4",4,5,6,7,frames=46,ready=5,sound=0x567},
  close={"a/2/0/4",0,1,2,3,frames=101,ready=0x22,sound=0x793},
  reveal={"a/2/1/8",0,1,2,3,frames=35,ready=0xf},
}
Release.kinds=kinds
local ways={[0]="open","close"}

local function load(cart,kind)
  local def=kinds[kind]
  local archive=cart:archive(def[1])
  local model,motion=archive.member(def[2]),Joints.new(archive.member(def[3]))
  local color=Materials.colorAnimation(archive.member(def[4]))
  local pattern=Materials.texturePattern(archive.member(def[5]))
  assert(motion.frames==def.frames and color.frames==def.frames and pattern.frames==def.frames,"unexpected ball clip")
  return {model=model,set=Nitro.textures(model),motion=motion,color=color,pattern=pattern}
end

function Release.position(fx,time)
  local elapsed=math.max(0,time-fx.start)*rate+1e-6
  if fx.flight then
    local n=fx.flight
    local step=math.min(n,floor(elapsed))
    local t=step/n
    local rise=step<floor((n+1)/2) and step or n-step
    return fx.x+(fx.toX-fx.x)*t,fx.height+(fx.toHeight-fx.height)*t+fx.arc*rise/n,fx.y+(fx.toY-fx.y)*t,0
  end
  return fx.x,fx.height,fx.y,math.min(kinds[fx.kind].frames-1,floor(elapsed))
end

function Release.draw(scene,_,time,meshes,animate,draw)
  local fx=scene.field.release
  local cache=scene.releaseModels or {}
  scene.releaseModels=cache
  local clip=cache[fx.kind]
  if not clip then
    clip=load(scene.cart,fx.kind)
    clip.parts=meshes(clip.model,clip.set,nil,clip.motion,clip.color,clip.pattern)
    cache[fx.kind]=clip
  end
  local x,height,y,frame=Release.position(fx,time)
  animate(clip.parts,frame,clip.motion)
  local image=require("src.core.game5.field.Scene").image
  for _,part in ipairs(clip.parts) do
    if clip.pattern.tracks[part.material] then
      local sample=clip.pattern:sample(frame,part.material)
      part.mesh:setTexture(image(clip.set,clip.set.textures[sample.texture],clip.set.palettes[sample.palette],part.wrap))
    end
  end
  draw(clip.parts,x,height,y,0)
end

local function show(g,fx)
  fx.start=g.time
  g.field.release=fx
  return fx
end

local function untilFrame(g,frame)
  local fx=assert(g.field.release,"no ball in play")
  local left=fx.start+frame/rate-g.time
  if left>0 then Scenes.timed(g,"wipe",left) end
end

function Release.install(C)
  C[0x221]=function(s)
    local g,kind=s.g,assert(ways[s:value()],"unsupported ball flight")
    local x,height,y,arc,frames=s:value(),s:value()*8,s:value(),s:value()*8,s:value()
    local p=g.player
    local ground=Forest.height(g.field,p,p.x,p.y)
    assert(frames>0,"unsupported ball flight")
    local fx
    if kind=="open" then
      fx={x=p.x,height=ground,y=p.y,toX=x,toHeight=height,toY=y}
      g.audio:effect(0x566)
    else fx={x=x,height=height,y=y,toX=p.x,toHeight=ground,toY=p.y} end
    fx.kind,fx.arc,fx.flight=kind,arc,frames
    show(g,fx)
    untilFrame(g,frames)
    if kind=="close" then g.field.release=nil end
  end
  C[0x222]=function(s)
    local kind=assert(ways[s:value()],"unsupported ball effect")
    local x,height,y=s:value(),s:value()*8,s:value()
    s.g.audio:effect(kinds[kind].sound)
    show(s.g,{kind=kind,x=x,height=height,y=y})
  end
  C[0x224]=function(s) untilFrame(s.g,kinds[assert(ways[s:value()],"unsupported ball effect")].ready) end
  C[0x223]=function(s)
    untilFrame(s.g,kinds[assert(ways[s:value()],"unsupported ball effect")].frames)
    s.g.field.release=nil
  end
  -- Overlay 59 +0x6dc: the disguise falls away and another actor of the
  -- zone stands in its place from frame 15 on.
  C[0x23e]=function(s)
    local old,new=s:value(),s:value()
    local g=s.g
    local pose=assert(g.field:pose(g.player),"missing actors")
    local actor=assert(pose:find(old),"missing disguise")
    show(g,{kind="reveal",x=actor.x,height=Forest.height(g.field,g.player,actor.x,actor.y)+(actor.lift or 0),y=actor.y})
    untilFrame(g,kinds.reveal.ready)
    actor.hidden=true
    local spawn
    for _,a in ipairs(g.field:actors(g.player)) do if a.id==new then spawn=a end end
    Scenes.field(g,{script=s.r,commands={},spawn=assert(spawn,"missing actor "..new)})
    untilFrame(g,kinds.reveal.frames)
    g.field.release=nil
  end
end

return Release
