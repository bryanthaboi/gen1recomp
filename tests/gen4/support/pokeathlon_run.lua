-- Hands for Pennant Capture, Relay Run and Disc Catch, with or without a
-- window: one event alone or as part of a course.
local Support=require("tests.gen4.support.pokeathlon")
local Course=require("src.core.game4.pokeathlon.Course")
local Teams=require("src.core.game4.pokeathlon.Teams")
local Fixed=require("src.core.game4.pokeathlon.events.PennantCaptureFixed")
local Run={hands={}}

-- One event with the player's first three. mons replaces their species, stats
-- the stars of all three.
function Run.start(cart,event,seed,opts)
  opts=opts or {}
  -- The party's natures come from here.
  math.randomseed(seed or 1)
  require("src.core.game4.Rng").seed(seed or 1)
  local game=opts.game or Support.game(cart,seed)
  local mons={}
  for i=1,3 do
    local record=game.player.party[i]
    if opts.mons then
      record={species=opts.mons[i],level=30}
      require("src.core.game4.battle.Roster").prepare(cart,{party={record},box={}})
    end
    mons[i]=Teams.mon(game,record)
    if opts.stats then mons[i].stats=opts.stats end
  end
  local teams={Teams.player(game,mons)}
  for i,npc in ipairs(Teams.choose(0,false,game.random)) do teams[i+1]=Teams.npc(game,npc) end
  local out={game=game,course=Course.state(0,{event.number,event.number,event.number},teams,false)}
  out.ui=Support.Ui.open(game,function(ui) out.scene=event.new(ui,out.course);return ui:run(out.scene) end,
    function(r) out.result=r end)
  return out
end

-- Puts the finger on the touch screen or takes it away.
function Run.finger(ui,x,y)
  if not x then ui.touching=false;return end
  ui.touching=true
  ui.finger=function() return math.max(0,math.min(255,math.floor(x))),math.max(0,math.min(191,math.floor(y))) end
end

-- One flick from x,y by dx,dy, in three ticks.
local function flick(ui,hand,x,y,dx,dy)
  hand.plan={{x,y},{x+dx,y+dy},{}}
end
-- The same with the arrows and A: goes there, says whether it has arrived.
local function steer(ui,hand,x,y,press)
  local pen=ui.scene.stylus
  local dx,dy=x-pen.x,y-pen.y
  hand.keys={right=dx>3,left=dx<-3,down=dy>3,up=dy<-3,z=press}
  ui.down=function(_,key) return hand.keys[key] or false end
  return math.abs(dx)<=6 and math.abs(dy)<=6
end
local function put(ui,hand,x,y)
  if not hand.pad then Run.finger(ui,x,y)
  elseif x then steer(ui,hand,x,y,true)
  else hand.keys={} end
end
local function follow(ui,hand)
  local at=hand.plan and hand.plan[1]
  if not at then hand.plan=nil;return false end
  if hand.pad and at[1] then
    -- Up to the first place without touching the screen.
    local there=steer(ui,hand,at[1],at[2],hand.pressed)
    if there and not hand.pressed then
      hand.pressed=true
      hand.keys={z=true}
    end
    if not there then return true end
  else hand.pressed=false;put(ui,hand,at[1],at[2]) end
  table.remove(hand.plan,1)
  return true
end

-- Runs from pennant to pennant and home with four or when time runs out.
Run.hands[1]=function(ui,scene,hand)
  if follow(ui,hand) then return end
  local team=scene.teams[1]
  if team.swapping or team.down or team.freeze>0 or team.depositing then return end
  local x,y=team.place.x/4096,team.place.y/4096
  local tx,ty
  if team.pennants>=(hand.load or 4) or scene.left<200 and team.pennants>0 then
    tx,ty=256,y<380 and math.abs(x-256)>40 and 384 or 416
  else
    local best=1e9
    for _,v in ipairs(scene.pennants) do
      local s=scene.spots[v.spot]
      local d=(s.x-x)^2+(s.y-y)^2
      if v.active and d<best then best,tx,ty=d,s.x,s.y end
    end
  end
  local dx,dy=tx-x,ty-y
  local far=math.max(1,math.sqrt(dx*dx+dy*dy))
  local fast=math.min(9,1+far/6)
  local stats=team.stats[team.member]
  local px,py=dx/far*fast-team.speed.x/4096,dy/far*fast-team.speed.y/4096
  if team.wall then px,py=px+scene.ui.random(-6,6),py+scene.ui.random(-6,6) end
  local k=8/(stats.accel*stats.scale)
  flick(ui,hand,128,90,px*k,py*k)
end

-- Runs round the obstacles ahead and changes whoever is tired.
Run.hands[6]=function(ui,scene,hand)
  if follow(ui,hand) then return end
  local team=scene.teams[1]
  local v=team.members[team.member]
  if team.swapping or team.stun>0 or v.state==2 then return end
  if v.energy<=(hand.rest or 45) and team.members[team.member%3+1].energy>60 then
    if hand.pad then ui:keypressed("x");hand.plan={{},{},{},{},{},{}};return end
    hand.plan=hand.back and {{80,90},{40,90},{}} or {{20,20},{}}
    return
  end
  local x,y=team.place.x/4096,team.place.y/4096
  local best,want=-1e9,y
  for aim=40,168,8 do
    local score=-math.abs(aim-y)/4
    for _,o in ipairs(scene.obstacles) do
      local ahead=(o.x-x)%1024
      if ahead<200 and math.abs(aim-4-o.y)<o.size/2+14 then score=score-(o.kind==3 and 30 or 100)*(1-ahead/400) end
    end
    if score>best then best,want=score,aim end
  end
  local dy=math.max(-6,math.min(6,(want-y)/5))
  local k=8/(v.accel*v.weight)
  local px,py=9-team.speed.x/4096,dy
  flick(ui,hand,80,hand.pad and y or 90,math.max(4,px*k),py*k)
end

-- Pulls the nearest one below the next disc and taps it when the disc is there.
Run.hands[4]=function(ui,scene,hand)
  if follow(ui,hand) then return end
  local team=scene.teams[1]
  local best,who,tx,ty=1e9,nil,nil,nil
  for _,disc in ipairs(scene.discs) do
    if disc.state=="fly" then
      for i,v in ipairs(team.mons) do
        if v.state=="field" and v.jump>0 then
          -- As far down as it can still get to in time.
          local x,y=v.place.x/4096,v.place.y/4096
          for row=hand.row or 164,40,-12 do
            local at=288+row
            local when=(at-disc.progress)/disc.speed-4
            local wave=math.floor(math.sin(math.rad(2*at))*4)
            local dx=math.max(20,math.min(236,128+38*at*(disc.path-7)/1000+wave))
            local cy=Fixed.toCentre(v.sprite,row)
            local far=math.sqrt((dx-x)^2+(cy-y)^2)
            if when>=0 and far/(v.speed/4096)<=when then
              if when+i/8<best then best,who,tx,ty=when+i/8,v,dx,cy end
              break
            end
          end
        end
      end
    end
  end
  if not who then put(ui,hand);return end
  local x,y=math.floor(who.place.x/4096),math.floor(who.place.y/4096)
  if math.abs(tx-x)<=9 and math.abs(ty-y)<=9 then
    if best<5 then hand.plan={{x,y},{}};hand.on=nil;put(ui,hand) else put(ui,hand);hand.on=nil end
    return
  end
  if hand.on~=who then hand.on=who;put(ui,hand);hand.plan={{x,y}} else put(ui,hand,tx,ty) end
end

-- Plays whatever event is on; each(ui) before every tick.
function Run.each(event,opts)
  local hand=opts or {}
  return function(ui)
    local scene=ui.scene
    if scene and scene.phase=="race" then Run.hands[event](ui,scene,hand) else Run.finger(ui);hand.plan,hand.keys,hand.pressed=nil,{},false end
  end
end
-- Plays a whole course: these events, and everything else as Support does.
function Run.course(opts)
  local hands={}
  return function(ui,n)
    local scene=ui.scene
    local event=scene.hud and scene.stylus and scene.hud.event
    if not event then Run.finger(ui);return Support.autoplay(ui,n) end
    hands[event]=hands[event] or Run.each(event,opts)
    hands[event](ui)
  end
end
function Run.total(course,name,team)
  local n=0
  for m=1,3 do n=n+course.deeds[team or 1][m][name] end
  return n
end
Run.Fixed=Fixed

return Run
