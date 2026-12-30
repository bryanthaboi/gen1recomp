-- Players for the events of the Power course, by the event's name: each looks
-- at the scene and moves the stylus as a hand could. player(ui,scene,n) runs
-- before every tick.
local Field=require("src.core.game4.pokeathlon.events.CirclePushField")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local Players={}

-- An event of a course by itself, with the first three of the party. After
-- Players.finish out.result has the four scores.
function Players.start(cart,name,seed,number)
  local Support=require("tests.gen4.support.pokeathlon")
  local Teams=require("src.core.game4.pokeathlon.Teams")
  local Course=require("src.core.game4.pokeathlon.Course")
  local Data=require("src.core.game4.pokeathlon.Data")
  -- The party's natures come from here.
  math.randomseed(seed)
  require("src.core.game4.Rng").seed(seed)
  local game,mons=Support.game(cart,seed),{}
  number=number or 1
  for i=1,3 do mons[i]=Teams.mon(game,game.player.party[i]) end
  local teams={Teams.player(game,mons)}
  for _,n in ipairs(Teams.choose(number,false,game.random)) do teams[#teams+1]=Teams.npc(game,n) end
  local out={game=game,course=Course.state(number,Data.course(cart,number),teams)}
  local Event=require("src.core.game4.pokeathlon.events."..name)
  out.ui=Support.Ui.open(game,function(ui) return ui:run(Event.new(ui,out.course)) end,function(r) out.result=r end)
  return out
end
function Players.finish(out,play,limit)
  out.ticks=require("tests.gen4.support.pokeathlon").play(out.ui,limit or 20000,function(ui,n)
    if play then play(ui,ui.scene,n) end
  end)
  return out
end

-- Holds the stylus at x,y of the touch screen, or lifts it without them.
function Players.hold(ui,x,y)
  if x then ui.touching,ui.finger=true,function() return x,y end else ui.touching,ui.finger=false,nil end
end

-- Sends one after another into a circle of its own: a touch on it, then the
-- stylus goes where it should stand, a new Pokémon every few frames.
function Players.CirclePush(ui,scene,n)
  if scene.phase~="play" or scene.scoring then return Players.hold(ui) end
  local beat=n%12
  if beat==0 then return Players.hold(ui) end
  local member=math.floor(n/12)%3
  local p=scene.pushers[member]
  if p.state=="out" then return Players.hold(ui) end
  if beat==1 then return Players.hold(ui,Fx.pixel(p.x),Fx.pixel(p.y)) end
  local circles=scene.layouts[scene.nextLayout]
  local circle=circles[member%#circles+1]
  local spread=#circles==1 and 24 or 0
  local x,y=p:centre(circle.x+(member-1)*spread,circle.y)
  Players.hold(ui,x,y)
end

-- Taps the weak spot of the top block when a blow costs least, and swipes the
-- Pokémon away once it tires. Players.aim is how often it hits the spot.
Players.aim=1
local swipes=setmetatable({},{__mode="k"})
function Players.BlockSmash(ui,scene)
  if scene.phase~="play" then return Players.hold(ui) end
  local own,stack,swipe=scene.own,scene.stack,swipes[scene]
  if not swipe and own.isTired and own:canSwitch() and not own.full then swipe=0 end
  if swipe then
    if swipe>4 then swipe=nil;Players.hold(ui) else Players.hold(ui,136,140-swipe*12);swipe=swipe+1 end
    swipes[scene]=swipe
    return
  end
  local ready=own.mode=="ready" or own.mode=="hit" and own.age>=9
  if ui.touching or stack.falling or stack.left==0 or not ready then return Players.hold(ui) end
  local top=stack.blocks[stack.left]
  if ui.random(1,100)<=Players.aim*100 then return Players.hold(ui,top.spot.x,top.spot.y) end
  Players.hold(ui,top.sprite.x+15,top.sprite.y+10)
end

-- Goes behind the ball and dashes through it at the goal of another team: a
-- long pull to a place from which the ball lies before a goal, then a tap.
local plans=setmetatable({},{__mode="k"})
function Players.GoalRoll(ui,scene)
  local field=scene.field
  if scene.phase~="play" then return Players.hold(ui) end
  local plan=plans[scene] or {at=0}
  plans[scene]=plan
  if ui.touching and plan.at==0 then return Players.hold(ui) end
  if plan.at==0 then
    local best
    for b,ball in ipairs(field.balls) do
      local bx,by=Fx.pixel(ball.x),Fx.pixel(ball.y)
      if ball.kind and (ball.state=="rolling" or ball.state=="kicked") then
        for i=0,2 do
          local p=field.runners[i]
          local x,y=p:circle();x,y=Fx.pixel(x),Fx.pixel(y)
          if p.mode=="walk" and not p.motion then
            for goal=1,3 do
              local gx,gy=goal%2==1 and 236 or 20,goal>1 and 180 or 28
              local dx,dy=gx-bx,gy-by
              local far=math.max(1,math.sqrt(dx*dx+dy*dy))
              dx,dy=dx/far,dy/far
              -- Where it has to stand, and how far that is.
              local sx,sy=bx-dx*(p.radius+18),by-dy*(p.radius+18)
              local way=math.sqrt((sx-x)^2+(sy-y)^2)
              local ahead=((bx-x)*dx+(by-y)*dy)/math.max(1,math.sqrt((bx-x)^2+(by-y)^2))
              local cost=far+way*2-(ahead>.9 and 200 or 0)
              if not best or cost<best.cost then
                best={cost=cost,p=p,ball=ball,dx=dx,dy=dy,sx=sx,sy=sy,dash=ahead>.9,x=Fx.pixel(p.x),y=Fx.pixel(p.y),
                  off=y-Fx.pixel(p.y)}
              end
            end
          end
        end
      end
    end
    if not best then return Players.hold(ui) end
    plan=best;plan.at=1;plans[scene]=plan
    return Players.hold(ui,plan.x,plan.y)
  end
  plan.at=plan.at+1
  local bx,by=Fx.pixel(plan.ball.x),Fx.pixel(plan.ball.y)
  local function to(x,y) Players.hold(ui,math.max(0,math.min(255,x)),math.max(0,math.min(191,y-plan.off))) end
  if plan.dash then
    if plan.at>4 then plan.at=0;return Players.hold(ui) end
    return to(bx+plan.dx*24,by+plan.dy*24)
  end
  local x,y=plan.p:circle();x,y=Fx.pixel(x),Fx.pixel(y)
  if plan.at>30 or math.abs(x-plan.sx)<4 and math.abs(y-plan.sy)<4 and plan.at>12 then plan.at=0;return Players.hold(ui) end
  to(plan.sx,plan.sy)
end

return Players
