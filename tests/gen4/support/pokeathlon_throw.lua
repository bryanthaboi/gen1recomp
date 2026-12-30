-- For the tests of Lamp Jump, Ring Drop and Snow Throw: starts one of them by
-- itself, and players that look at it and move the stylus as a hand could.
-- Without a window the painter stands in for love.graphics.
local Paint=not (rawget(_G,"love") and love.window) and require("tests.gen4.support.pokeathlon_paint") or nil
local Support=require("tests.gen4.support.pokeathlon")
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Teams=require("src.core.game4.pokeathlon.Teams")
local Mon=require("src.core.game4.pokeathlon.events.RingDropMon")
local Throw={Paint=Paint,cart=Paint and Support.cart()}

if Paint then
  -- It has no 3D, so the trampoline of Lamp Jump is left out.
  local nothing=love.image.newImageData(1,1)
  rawset(love.graphics,"newMesh",function()
    local mesh=love.graphics.newImage(nothing)
    mesh.setVertices=function() end
    return mesh
  end)
end

-- stats, if given, are the five stars every one of the player's team has.
-- After Throw.finish out.result has the four scores.
function Throw.start(name,seed,stats)
  math.randomseed(seed)
  require("src.core.game4.Rng").seed(seed)
  local game,mons=Support.game(Throw.cart,seed),{}
  for i=1,3 do
    mons[i]=Teams.mon(game,game.player.party[i])
    if stats then mons[i].stats={unpack(stats)} end
  end
  local teams={Teams.player(game,mons)}
  for _,n in ipairs(Teams.choose(2,false,game.random)) do teams[#teams+1]=Teams.npc(game,n) end
  local out={game=game,course=Course.state(2,Data.course(Throw.cart,2),teams)}
  local Event=require("src.core.game4.pokeathlon.events."..name)
  out.ui=Support.Ui.open(game,function(ui) return ui:run(Event.new(ui,out.course)) end,function(r) out.result=r end)
  return out
end
function Throw.to(run,phase,limit)
  for _=1,limit or 400 do
    if run.ui.scene.phase==phase then return run.ui.scene end
    run.ui:update(1/30)
  end
  error("it never came to "..phase)
end
function Throw.finish(run,play)
  run.ticks=Support.play(run.ui,20000,function(ui,n) if play then play(ui,ui.scene,n) end end)
  return run
end
function Throw.count(run,team,name)
  local sum=0
  for i=1,3 do sum=sum+run.course.deeds[team][i][name] end
  return sum
end

-- Holds the stylus at x,y of the touch screen, or lifts it without them.
function Throw.hold(ui,x,y)
  if x then ui.touching,ui.finger=true,function() return x,y end else ui.touching,ui.finger=false,nil end
end

Throw.players={}
-- What a pull by dx pixels would score: the same rules, played ahead on a copy.
local function ahead(scene,member,dx,dy)
  local copy={ui={effect=function() end},count=function() end,mons={},lamps={},surface=scene.surface,clock=0}
  setmetatable(copy,getmetatable(scene))
  for i,v in ipairs(scene.mons) do
    local c={};for k,x in pairs(v) do c[k]=x end
    c.dent={unpack(v.dent)}
    copy.mons[i]=c
  end
  for i,l in ipairs(scene.lamps) do copy.lamps[i]={x=l.x,y=l.y,lit=l.lit} end
  copy:lines()
  local v=copy.mons[member]
  local before=v.score
  copy:launch(v,dx,dy)
  local ticks=0
  while v.jumping and ticks<150 do
    copy:jump(v,member);copy:hitLamps(v,member);copy:stretch()
    v.shownX=v.x;v.column=math.floor(math.floor(v.shownX/4096)/2)
    ticks=ticks+1
  end
  return v.score-before,ticks
end
-- Pulls whichever stands still, to the side from where it hits the most lamps.
function Throw.players.LampJump(ui,scene)
  if scene.phase~="play" then scene.plan=nil;return Throw.hold(ui) end
  local plan=scene.plan
  if not plan then
    for i,v in ipairs(scene.mons) do
      if not v.jumping and v.stun==0 then
        local x,y=math.floor(v.x/4096),math.min(190,math.floor(v.mon:middle(96-v.height*64/4096)))
        for to=0,255,15 do
          local points,ticks=ahead(scene,i,to-x,191-y)
          local worth=points/(ticks+10)
          if points>0 and (not plan or worth>plan.worth) then plan={worth=worth,at=0,x=x,y=y,to=to} end
        end
      end
    end
    scene.plan=plan
  end
  if not plan then return Throw.hold(ui) end
  plan.at=plan.at+1
  if plan.at==1 then Throw.hold(ui,plan.x,plan.y)
  elseif plan.at==2 then Throw.hold(ui,plan.to,191)
  else Throw.hold(ui);scene.plan=nil end
end

-- Rams whoever is near by flicking at it, and changes when it is tired.
function Throw.players.RingDrop(ui,scene,n)
  if scene.phase~="play" then return Throw.hold(ui) end
  local own=scene.mons[1]
  local x,y=math.floor(own.x/4096),math.floor(own.y/4096)
  if own:canSwitch() and own:now().left<35*4096 then return Throw.hold(ui,n%2==0 and 128 or nil,16) end
  local step=n%8
  if step==0 or own.switching then return Throw.hold(ui) end
  local best,near
  for i=2,4 do
    local other=scene.mons[i]
    if other:canCollide() then
      local far=((other.x-own.x)^2+(other.y-own.y)^2)^.5/4096
      if not best or far<best then best,near=far,other end
    end
  end
  if step==1 then
    scene.aim=near and best<90 and own:now().left>30*4096 and near or nil
    return Throw.hold(ui,x,y)
  end
  if step<=3 then
    local to=scene.aim
    if to then return Throw.hold(ui,math.floor(to.x/4096),math.floor(to.y/4096)) end
    -- Tired: back to its corner.
    local tired=own:now().left<35*4096
    return Throw.hold(ui,math.floor(x+((tired and 60 or 128)-x)/2),math.floor(y+((tired and 70 or 100)-y)/2))
  end
  if step<=5 and not scene.aim then if ui.finger then return end;return Throw.hold(ui) end
  Throw.hold(ui)
end

-- Three taps and a throw at whoever stands across, one after another.
function Throw.players.SnowThrow(ui,scene,n)
  if scene.phase~="play" then return Throw.hold(ui) end
  local who=math.floor(n/12)%3
  local step=n%12
  local x,y=({26,75,122})[who+1],112
  if step<6 then
    if step%2==0 then return Throw.hold(ui,x,y) end
    return Throw.hold(ui)
  end
  if step==6 then return Throw.hold(ui,x,y) end
  if step<=8 then return Throw.hold(ui,x,40) end
  Throw.hold(ui)
end
Throw.idle=function(ui) Throw.hold(ui) end

return Throw
