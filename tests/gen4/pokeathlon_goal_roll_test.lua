-- Goal Roll by itself: the edges of the field, walking and dashing, balls,
-- goals, the other teams, matches won and lost with a fixed seed, and both
-- screens.
package.path="./?.lua;"..package.path
local Paint=require("tests.gen4.support.pokeathlon_paint")
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_goal_roll_test: HEARTGOLD_ROM is not set");return end
local Players=require("tests.gen4.support.pokeathlon_players")
local Field=require("src.core.game4.pokeathlon.events.GoalRollField")
local Walls=require("src.core.game4.pokeathlon.events.GoalRollWalls")
local one=4096
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

local function start(seed) return Players.start(cart,"GoalRoll",seed) end
local function wait(run,n) for _=1,n or 1 do run.ui:update(1/30) end end
local function toPlay(run)
  for _=1,400 do
    if run.ui.scene.phase=="play" then return run.ui.scene end
    wait(run)
  end
  error("it never began")
end
local function still(field)
  field.mind.tick=function() end
  for i=0,11 do field.runners[i].x,field.runners[i].y=(112+i*3)*one,170*one;field.runners[i]:stop() end
end
local function put(p,x,y) p.x,p.y,p.motion,p.mode=x*one,y*one,nil,"walk";p:stop() end
-- Puts a Pokémon so that the circle others bump into lies at x,y.
local function circle(p,x,y)
  put(p,x,y)
  local _,cy=p:circle()
  put(p,x,2*y-cy/one)
end

-- What lies beside the code of the event.
do
  local t=Field.tables(cart)
  eq(t.starts[0][1]..","..t.starts[0][2],"88,80","the first starts");eq(t.starts[11][1]..","..t.starts[11][2],"184,152","and the last")
  eq(t.spawns[14][1]..","..t.spawns[14][2],"176,120","the last place of a ball")
  eq(t.goals[3][1]..","..t.goals[3][2],"224,160","the last goal");eq(t.labels[1][1]..","..t.labels[1][2],"255,40","a banner")
  eq(t.posts[0].x/one..","..t.posts[0].y/one,"64,24","a post");eq(t.posts[7].x/one..","..t.posts[7].y/one,"248,128","another")
  eq(table.concat(t.lines[3],","),"192,192,256,128","a line")
  eq(t.speeds[2][4][0]..t.speeds[2][4][29],"71","the best kick rolls longest");eq(t.speeds[1][0][15],0,"a push ends soon")
  eq(t.hard[0]..t.hard[4],"74","how long it stays hard");eq(t.bounce[1],4,"a hop");eq(table.concat(t.flash),"1312","colours")
end

-- The edges. A Pokémon of radius 8 has 24..175 up and down, 16..239 across.
do
  local function keep(x,y,px,py,slanted)
    local side,ox,oy=Walls.keep(x*one,y*one,px*one,py*one,8,slanted)
    return (side or "free")..(side and (":%d,%d"):format(math.floor(ox/one),math.floor(oy/one)) or "")
  end
  eq(keep(128,100,130,100),"free","in the middle")
  -- On the way it slips along the edge by less than a pixel.
  eq(keep(128,20,128,30),"top:128,24","above");eq(keep(128,180,128,170),"bottom:127,175","below")
  eq(keep(10,100,20,100),"left:16,99","left");eq(keep(250,100,230,100),"right:239,100","right")
  eq(keep(10,118,16,118),"left:16,118","along the edge it stays")
  eq(keep(30,40,60,60),"free","a ball goes through to the goal")
  eq(keep(30,40,60,60,true):sub(1,6),"corner","a Pokémon doesn't")
  for _,v in ipairs{{30,40,1,1},{226,40,-1,1},{30,160,1,-1},{226,160,-1,-1}} do
    local side,x,y=Walls.keep(v[1]*one,v[2]*one,(v[1]+v[3]*14)*one,(v[2]+v[4]*14)*one,8,true)
    eq(side,"corner","before goal "..v[1]..","..v[2])
    -- Where the rounded place is behind the line, it stays where it was.
    local off=(x/one-128)*v[3]+(y/one-112)*v[4]+(v[4]>0 and 160 or 144)-8*math.sqrt(2)
    eq(off>=-2 and off<=8,true,"on the line")
  end
  -- Nobody ever leaves the field, whatever way it takes.
  local x,y=128*one,100*one
  for _=1,20000 do
    local nx,ny=x+math.random(-6*one,6*one),y+math.random(-6*one,6*one)
    local side,ox,oy=Walls.keep(nx,ny,x,y,10,true)
    if side then nx,ny=ox,oy end
    x,y=nx,ny
    if x<17*one or x>238*one or y<25*one or y>174*one then error(("out at %g,%g"):format(x/one,y/one)) end
  end
  checks=checks+1
end

-- The stylus: a long touch leads, a short one sends off.
do
  local run=start(1)
  local scene=run.ui.scene
  eq(run.ui.light.top,0,"it begins in the dark")
  scene=toPlay(run)
  eq(run.game.sounds[2205],3,"three, two, one")
  local field=scene.field
  still(field)
  field.balls[1].x,field.balls[1].y=200*one,60*one
  local p,other=field.runners[0],field.runners[1]
  put(p,100,100);put(other,130,60)
  local deeds=run.course.deeds[1]
  Players.hold(run.ui,90,100);wait(run,14)
  eq(field.hand==p,true,"the nearest one listens");eq(math.floor(p.x/one),90,"and comes to the stylus")
  eq(p.mode,"walk","at a walk")
  Players.hold(run.ui,140,100);wait(run,3)
  eq(p.dir,4,"it looks to the right")
  Players.hold(run.ui);wait(run,3)
  eq(field.hand,nil,"let go");eq(p.mode,"walk","still walking");eq(deeds[1].dashes,0,"no dash")
  wait(run,40);eq(p.x,140*one,"it goes on to where the stylus was")
  eq(run.course.instructions,1,"one touch")
  Players.hold(run.ui,150,112);wait(run,3);Players.hold(run.ui);wait(run,2)
  eq(p.mode,"dash","a short touch");eq(deeds[1].dashes,1,"is a dash")
  wait(run,30)
  eq(p.x==150*one and p.y==112*one,true,"right to the place");eq(p.mode,"walk","and it is over")
  eq(run.game.sounds[2252]>=1,true,"it was heard");eq(run.course.instructions,2,"two touches")
  -- Too far from everybody: 80 pixels are the limit.
  put(p,40,60);put(other,40,64);put(field.runners[2],40,68)
  Players.hold(run.ui,130,60);wait(run,4)
  eq(field.hand,nil,"nobody hears that");Players.hold(run.ui);wait(run,2)
  -- A worn out one only creeps, and never dashes.
  p.power=20;Players.hold(run.ui,60,60);wait(run,3)
  local x=p.x
  wait(run);eq(p.mode,"tired","worn out");eq(p.x-x,2*one,"two pixels a frame")
  Players.hold(run.ui);wait(run,2);eq(p.mode,"tired","no dash now")
  wait(run,30+10*10);eq(p.mode,"walk","rest helps")
end

-- The pad: the hand walks and A holds, taps send off.
do
  local run=start(1)
  local scene=toPlay(run)
  local field=scene.field
  still(field)
  local p=field.runners[0]
  put(p,90,80)
  local down={}
  run.ui.down=function(_,key) return down[key] end
  down.z=true;wait(run,3);down.z=nil;wait(run,3)
  eq(p.mode,"dash","A for a moment");wait(run,30)
  eq(p.x==72*one and p.y==72*one,true,"to the hand")
  down.z=true;down.right=true;wait(run,12);down.right=nil;wait(run,10);down.z=nil;wait(run,20)
  eq(p.x>90*one,true,"A held leads it along");eq(run.course.deeds[1][1].dashes,1,"without a dash")
end

-- Balls and those who meet them.
do
  local run=start(2)
  local scene=toPlay(run)
  local field,t=scene.field,Field.tables(cart)
  local deeds=run.course.deeds
  local ball=field.balls[1]
  local p,q=field.runners[0],field.runners[3]
  local function lay(x,y) ball.x,ball.y,ball.speed,ball.rolls,ball.state,ball.dx,ball.dy,ball.touching=x*one,y*one,0,nil,"rolling",0,0,{} end
  still(field)
  -- Walking into it pushes it a little.
  lay(128,100);circle(p,128-p.radius-9,100)
  p.tx=p.x+6*one;field:tick()
  eq(ball.rolls,1,"a push");eq(ball.speed,t.speeds[1][p.row][0],"at the speed of a push");eq(ball.dx>4000,true,"to the right")
  eq(ball.by==p,true,"whose ball it is");eq(deeds[1][1].tackles,0,"not a hit")
  p:stop()
  for _=1,31 do field:tick() end
  eq(ball.speed,0,"it lies still again");eq(ball.x>150*one,true,"some way off")
  -- Dashing into it makes it dangerous.
  lay(100,100);circle(p,100-p.radius-9,100)
  p.tx,p.mode=p.x+20*one,"dash";field:tick()
  eq(ball.state,"kicked","a hit");eq(ball.speed,7,"fast");eq(deeds[1][1].tackles,1,"counted")
  eq(p.motion,"kick","it bounces back");eq(p.mode,"walk","and stops")
  local x=p.x
  for _=1,4 do field:tick() end
  eq(p.motion,nil,"for three frames");eq(x-p.x>=5*one and x-p.x<=6*one,true,"by six pixels")
  -- Whoever is in the way is hurt, all the more by strength.
  lay(100,100);circle(p,100-p.radius-9,100);circle(q,130,100);q.power=q.most
  p.tx,p.mode=p.x+20*one,"dash";field:tick();p:stop()
  for _=1,8 do field:tick();if q.motion then break end end
  eq(q.motion,"hit","hit");eq(q.power,math.max(0,q.most-p.kick),"it costs power")
  local d=q.dir;field:tick();eq(q.dir~=d or q.mode=="out",true,"it spins")
  -- Without power left it is out for three seconds.
  q.motion=nil;q.power,q.mode=1,"walk";circle(q,160,100)
  lay(130,100);ball.state,ball.speed,ball.rolls,ball.step,ball.steps,ball.strength,ball.by,ball.level="kicked",7,2,1,30,50,p,4
  ball.dx,ball.vx,ball.vy=one,7*one,0
  local failed=deeds[2][1].failures
  for _=1,8 do field:tick();if q.mode=="out" then break end end
  eq(q.mode,"out","out");eq(deeds[2][1].failures,failed+1,"a failure");eq(q.stun,90,"ninety frames")
  lay(60,60)
  for _=1,89 do field:tick() end
  eq(q.mode,"out","still");field:tick()
  eq(q.mode,"walk","up again");eq(q.power>=q.most,true,"as fresh as ever")
  -- The same one is never hurt by its own ball.
  lay(130,100);circle(p,130,100);ball.state,ball.by,ball.strength="kicked",p,50
  local power=p.power;field:tick();eq(p.motion,nil,"its own ball");eq(p.power>=power,true,"does nothing")
  still(field)
  -- Edges and posts turn a ball round.
  lay(128,30);ball.speed,ball.rolls,ball.step,ball.steps,ball.row,ball.dy,ball.vx,ball.vy=5,1,1,30,0,-one,0,-10*one
  field:tick();eq(ball.y,24*one,"at the edge");eq(ball.dy,one,"and back")
  lay(64,42);ball.speed,ball.rolls,ball.step,ball.steps,ball.row,ball.dy,ball.vx,ball.vy=5,1,1,30,0,-one,0,-5*one
  field:tick();eq(ball.dy>0,true,"off the post")
end

-- Goals.
do
  local run=start(3)
  local scene=toPlay(run)
  local field=scene.field
  still(field)
  local deeds,ball,sounds=run.course.deeds,field.balls[1],run.game.sounds
  local function score(goal,by,kind)
    local at=({{30,40},{226,40},{30,160},{226,160}})[goal]
    ball.x,ball.y,ball.kind,ball.state,ball.speed,ball.by=at[1]*one,at[2]*one,kind or "small","rolling",0,by
    ball.touching={}
    wait(run)
    eq(ball.state,"scored","in goal "..goal)
  end
  field.scores={0,2,0,0}
  score(2,field.runners[1])
  eq(field.scores[1],1,"a point");eq(field.scores[2],1,"and one less for the owner");eq(deeds[1][2].points,1,"for the second")
  wait(run)
  eq(sounds[2251],1,"cheers");eq(scene.goals[2].label.shown and scene.goals[2].banner.shown,true,"GOAL")
  eq(scene.plates[1].said,307,"+1");eq(scene.plates[2].said,309,"-1")
  wait(run);eq(scene.plates[1].palette,2,"bright");eq(scene.plates[2].palette,3,"dark")
  wait(run,6);eq(scene.plates[1].palette,1,"on and off")
  wait(run,26);eq(scene.plates[1].said,nil,"the name again")
  wait(run,8);eq(scene.goals[2].label.shown,false,"the rays end")
  eq(ball.state=="rolling",true,"it is back");eq(sounds[2249],1,"with a sound")
  score(3,field.runners[0],"big");eq(field.scores[1],3,"two for the large one");eq(field.scores[3],0,"never below nothing")
  wait(run);eq(scene.plates[1].said,308,"+2");wait(run,40)
  score(1,field.runners[2]);eq(field.scores[1],2,"an own goal")
  eq(deeds[1][3].selfImpedes,1,"stands in its own way");eq(deeds[1][3].failures,1,"and fails")
  wait(run);eq(sounds[2246],1,"no cheers");eq(scene.plates[1].said,309,"-1");wait(run,40)
  score(1,field.runners[4]);eq(field.scores[1],1,"another scores in it");eq(field.scores[2],2,"for its team")
  wait(run);eq(sounds[2246],2,"no cheers either");wait(run,40)
  score(4,nil);eq(table.concat(field.scores,","),"1,2,0,0","nobody's ball counts for nobody")
  wait(run);eq(scene.balls[1].ball.shown,false,"but it is gone");eq(sounds[2246],2,"silently")
  wait(run,40)
  field.scores[1]=99;score(2,field.runners[0]);eq(field.scores[1],99,"99 is the most")
  wait(run,8);eq(scene.points,99,"told within four frames");eq(scene.board,99,"on the board as well")
  eq(scene.leads[1] and not scene.leads[2],true,"who leads")
  field.timer=300;wait(run);eq(scene.leads[1],false,"is not told at the end")
end

-- The ball comes back at a free place, small at first and perhaps large later.
do
  local run=start(4)
  local field=toPlay(run).field
  still(field)
  local ball=field.balls[1]
  local function big(timer,times)
    local n,last=0,nil
    for _=1,times do
      field.timer,field.misses=timer,0
      last=ball.spawn
      field:back(ball)
      eq(ball.spawn~=last and ball.spawn~=field.balls[2].spawn,true,"somewhere else")
      if ball.kind=="big" then n=n+1 end
    end
    return n/times
  end
  eq(big(1200,100),0,"never at first")
  for _,v in ipairs{{1199,.05},{599,.1},{299,.25}} do
    eq(math.abs(big(v[1],1500)-v[2])<.035,true,"later at times: "..v[1])
  end
  field.timer,field.misses,ball.kind=1500,0,"small"
  for _=1,300 do field:back(ball);if ball.kind=="big" then break end end
  eq(ball.kind,"big","sooner or later it comes")
  -- The second one is there for the last thirty seconds.
  field.timer=902;field:tick()
  eq(field.balls[2].kind,nil,"not yet");field:tick();eq(field.balls[2].state,"waiting","now")
  eq(field:packet().balls[2].y,108,"it hops");for _=1,7 do field:tick() end
  eq(field.balls[2].state,"rolling","and plays along")
  -- Two balls that meet part again.
  local a,b=field.balls[1],field.balls[2]
  for _,v in ipairs{a,b} do v.state,v.kind,v.speed,v.touching="rolling","small",0,{} end
  a.x,a.y,b.x,b.y,a.by,b.by=120*one,100*one,130*one,100*one,field.runners[1],nil
  field:balling()
  eq(a.dx,-one,"one left");eq(b.dx,one,"one right");eq(a.speed..b.speed,"33","slowly");eq(b.by==field.runners[1],true,"and share who kicked")
  a.x,a.y,b.x,b.y=128*one,100*one,128*one,100*one
  a.speed,b.speed,b.rolls=0,0,nil;field:balling()
  eq(a.dy..b.dy,-one..""..one,"up and down from the same place")
end

-- The other teams: who does what, and when.
do
  local run=start(5)
  local field=toPlay(run).field
  local mind=field.mind
  for team=2,4 do
    local order,seen=mind.orders[team],{}
    for i=0,2 do seen[order[i].who.member]=true;eq(order[i].who.team,team,"its own") end
    eq(#seen,3,"all three")
    eq(order[1].who.row+order[1].who.level>=order[2].who.row+order[2].who.level,true,"the better kicker hunts")
  end
  -- One team a frame, the next Pokémon of each three frames later.
  local turns={}
  local names={"keeper","hunter","third"}
  local old={}
  for _,name in ipairs(names) do old[name]=mind[name];mind[name]=function(_,team) turns[#turns+1]=name..team;return 1 end end
  mind.timer,mind.current,mind.role,mind.running=3,0,0,false
  for team=2,4 do for i=0,2 do mind.orders[team][i].wait=0;put(mind.orders[team][i].who,60,60) end end
  for _=1,9 do mind:tick() end
  eq(table.concat(turns," "),"keeper2 keeper3 keeper4 hunter2 hunter3 hunter4 third2 third3 third4","in turn")
  turns={};for _=1,9 do mind:tick() end;eq(#turns,0,"then they wait as told")
  for _,name in ipairs(names) do mind[name]=old[name] end
  -- The guard comes back to its goal and chases what gets near it.
  local a=mind.orders[2][0].who
  local ball=field.balls[1]
  -- It looks at the farther of two balls, also while there is only one.
  ball.state,ball.x,ball.y="rolling",20*one,150*one
  put(a,100,150);mind:keeper(2,a)
  eq(a.ty<112*one and a.tx>160*one,true,"back to the upper right goal")
  ball.x,ball.y=180*one,60*one;put(a,190,50)
  local dashes=0
  for _=1,200 do put(a,190,50);eq(mind:keeper(2,a),10,"a chase");if a.mode=="dash" then dashes=dashes+1 end end
  eq(a.tx==ball.x,true,"after the ball");eq(math.abs(dashes/200-.8)<.1,true,"mostly at a dash")
  -- The hunter behind the ball always dashes.
  local h=mind.orders[2][1].who
  ball.x,ball.y=60*one,60*one;put(h,100,85);mind:hunter(2,h)
  eq(h.mode,"dash","behind it");eq(h.tx==ball.x,true,"right through")
  local walks,none=0,0
  for _=1,300 do put(h,30,40);local w=mind:hunter(2,h);if w==0 then none=none+1 elseif h.mode=="walk" then walks=walks+1 end end
  eq(math.abs(none/300-.2)<.08,true,"before it: nothing");eq(math.abs(walks/300-.7)<.09,true,"or a walk")
end

-- Whole matches.
local wins,losses=0,0
for seed=1,8 do
  local run=Players.finish(start(seed),Players.GoalRoll,4000)
  local r,deeds=run.result,run.course.deeds
  if r[1]>math.max(r[2],r[3],r[4]) then wins=wins+1 end
  local function own(name) return deeds[1][1][name]+deeds[1][2][name]+deeds[1][3][name] end
  eq(own("tackles")>5 and own("dashes")>=own("tackles"),true,"hits come from dashes");eq(run.course.instructions>40,true,"touches")
  eq(own("points")*2>=r[1],true,"every goal is somebody's")
  local again=Players.finish(start(seed),Players.GoalRoll,4000)
  eq(table.concat(again.result,","),table.concat(r,","),"the same seed, the same match")
  local idle=Players.finish(start(seed),nil,4000)
  r=idle.result
  eq(r[1],0,"nobody scores alone")
  if math.max(r[2],r[3],r[4])>0 then losses=losses+1 end
  eq(idle.course.instructions,0,"and nothing was told to");eq(idle.game.sounds[2201],1,"finish")
  eq(idle.ticks>2700+240,true,"ninety seconds and the rest")
end
eq(wins>=7,true,"it can be won");eq(losses>=7,true,"and lost")

-- Both screens, on two and on one, also with everything there is to see.
do
  local run=start(3)
  local seen,wind
  Players.finish(run,function(ui,scene,n)
    Players.GoalRoll(ui,scene,n)
    if scene.phase=="play" and scene.field.timer==700 then
      scene.field.runners[4].mode,scene.field.runners[4].stun="out",90
      scene.field.runners[1].power=10
      scene.field.balls[1].kind="big"
    end
    if (n%67==0 or scene.field.timer==690) and scene.phase~="out" and n>14 then
      local dual=n%2==0
      Paint.panel(ui,dual)
      eq(Paint.colors(0,0,256,dual and 192 or 96)>8,true,"something is on the upper screen")
      eq(Paint.colors(0,dual and 192 or 96,256,dual and 192 or 96)>16,true,"and on the lower one")
    end
    wind=wind or scene.wind and scene.field.timer
    seen=scene.told or seen
  end,4000)
  Paint.stop()
  eq(wind,900,"Second Wind for the last thirty seconds");eq(seen,run.result[1],"the result is told")
end
print("pokeathlon_goal_roll_test: "..checks.." checks passed")
