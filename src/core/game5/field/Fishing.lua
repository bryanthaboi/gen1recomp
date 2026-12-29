-- The Super Rod, overlay 21 0x021c5c64 to 0x021c6066.
local Nitro=require("src.core.game4.Nitro")
local Materials=require("src.core.game4.title.Materials")
local Phenomena=require("src.core.game5.field.Phenomena")
local Fishing={item=447}
local floor=math.floor
local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Overlay 21 0x021ab3b0.
local waters={[61]=true,[62]=true,[63]=true,[66]=true,[67]=true}

-- The water in front of the player, or behind the shore in front.
function Fishing.spot(g)
  local p,field=g.player,g.field
  if p.rail~=nil or not field.surface or p.services and p.services.dive then return end
  local d=offsets[p.dir]
  local x,y=p.x+d[1],p.y+d[2]
  local attr=field:surface(p,x,y)
  if attr==65 or attr==68 then
    x,y=x+d[1],y+d[2]
    attr=field:surface(p,x,y)
  end
  if waters[attr] then return x,y end
end

-- Overlay 21 0x021ddc70 lists the frames of each pose. The number is how
-- many ticks a frame stays, and a loop goes back to its first frame.
local poses={
  [0]={ticks=4,0,1,2,3},
  {ticks=4,2,1,0},
  {ticks=4,loop=true,1,2},
  {ticks=4,2,1,0},
}
local rows={up=0,down=4,left=8,right=8}

function Fishing.frame(state,time)
  local pose=poses[state.pose]
  local at=floor(floor((time-state.since)*30+1e-6)/pose.ticks)
  at=pose.loop and at%#pose or math.min(at,#pose-1)
  return pose[at+1]
end

local function pose(g,index)
  g.fishing.pose,g.fishing.since=index,g.time
end

-- Waits for a number of field ticks. True means that A was pressed first.
local function wait(g,ticks,deaf)
  local f=g.fishing
  f.finish,f.deaf,f.pressed=g.time+(ticks+1)/30,deaf,nil
  g.mode="fishing"
  coroutine.yield()
  return f.pressed==true
end

function Fishing.update(g)
  if g.time+1e-6>=g.fishing.finish then g:resume() end
end

function Fishing.press(g,key)
  local f=g.fishing
  if key=="a" and not f.deaf and not f.pressed then
    f.pressed=true
    g:resume()
  end
end

local function tell(g,id)
  local ok,err=require("src.core.game5.script.Script").run(g,g.field:zone(g.player.map),id)
  if not ok and err then g:say(err) end
end

-- Runs inside an event. Returns false where there is no water.
function Fishing.use(g)
  local x,y=Fishing.spot(g)
  if not x then return false end
  local p=g.player
  local special=Phenomena.current(p)
  special=special and special.x==x and special.y==y
  local fight=require("src.core.game5.field.Wild").fish(g,special)
  local f={map=p.map,x=x,y=y,dir=p.dir}
  g.fishing,g.field.fishing=f,f
  pose(g,0)
  g.audio:effect(0x684)
  wait(g,15,true)
  f.bobber=g.time
  local message
  if not fight then
    message=wait(g,120) and 10136 or 10135
  elseif wait(g,30+math.random(0,89)) then message=10136
  else
    pose(g,2)
    f.bite=g.time
    g.audio:effect(0x678)
    local hooked=wait(g,30)
    f.bite=nil
    if not hooked then message=10137 end
  end
  f.bobber=nil
  if special and fight then Phenomena.clear(g) end
  pose(g,message and 1 or 3)
  tell(g,message or 10134)
  g.fishing,g.field.fishing=nil,nil
  if not message then
    g.steps=0
    require("src.core.game5.Story").wild(g,fight)
  end
  return true
end

-- Models 160 and 161 hold a rod.
function Fishing.sprite(scene,p,time)
  local f=scene.field.fishing
  if not f or f.map~=p.map then return end
  local sheet=scene.field.models[p.gender=="girl" and 161 or 160]
  local image=scene:sprite(sheet,p.dir,0,rows[p.dir]+Fishing.frame(f,time))
  local art=f.art or {width=64,height=64,feet=48}
  f.art=art
  art.image,art.mirror=image,p.dir=="right"
  return {id="player",picture=function() return art end,alpha=1},f
end

-- Overlay 21 0x021adedc: model 84 and clip 103. A bite plays it three
-- times as fast (0x021ae050).
function Fishing.draw(scene,p,time,meshes,draw)
  local f=scene.field.fishing
  if not f or f.map~=p.map or not f.bobber then return end
  if not scene.bobber then
    local bytes=scene.cart:member(Phenomena.archive,84)
    local set=Nitro.textures(bytes)
    local pattern=Materials.texturePattern(scene.cart:member(Phenomena.archive,103))
    scene.bobber={set=set,pattern=pattern,parts=meshes(bytes,set,nil,nil,nil,pattern)}
  end
  local tick=floor(((f.bite or time)-f.bobber)*30+1e-6)
  if f.bite then tick=tick+3*floor((time-f.bite)*30+1e-6) end
  local bobber=scene.bobber
  for _,part in ipairs(bobber.parts) do
    local sample=bobber.pattern:sample(tick%bobber.pattern.frames,part.material)
    part.mesh:setTexture(scene.image(bobber.set,bobber.set.textures[sample.texture],
      bobber.set.palettes[sample.palette or part.palette],part.wrap))
  end
  local Forest=require("src.core.game5.field.Forest")
  local height=Forest.height(scene.field,p,f.x,f.y)
  -- Overlay 21 0x021d92e0.
  local near=(f.dir=="left" or f.dir=="right") and 3 or 0
  if height==Forest.height(scene.field,p,p.x,p.y) then near=f.dir=="up" and 8 or 0 end
  draw(bobber.parts,f.x,height,f.y+near/16)
end

-- The mark above the player while something bites.
function Fishing.mark(field,p,time)
  local f=field.fishing
  if not f or not f.bite then return end
  local tick=math.min(7,floor((time-f.bite)*30)+1)
  return {x=p.x,y=p.y,icon=50,iconHeight=22+tick*(7-tick)}
end

return Fishing
