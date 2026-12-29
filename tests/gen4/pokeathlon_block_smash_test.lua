-- Block Smash by itself: the stack, a blow, stamina and the gauge, switching,
-- the other teams, rounds won and lost with a fixed seed, and both screens.
package.path="./?.lua;"..package.path
local Paint=require("tests.gen4.support.pokeathlon_paint")
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_block_smash_test: HEARTGOLD_ROM is not set");return end
local Players=require("tests.gen4.support.pokeathlon_players")
local Teams=require("src.core.game4.pokeathlon.events.BlockSmashTeams")
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

local function start(seed) return Players.start(cart,"BlockSmash",seed) end
local function wait(run,n) for _=1,n or 1 do run.ui:update(1/30) end end
local function toPlay(run)
  for _=1,400 do
    if run.ui.scene.phase=="play" then return run.ui.scene end
    wait(run)
  end
  error("it never began")
end
-- One tap: the stylus is down for a frame and up for the next.
local function tap(run,x,y)
  Players.hold(run.ui,x,y);wait(run)
  Players.hold(run.ui);wait(run)
end

-- Ten blocks come down, one every three frames, before the countdown.
do
  local run=start(1)
  local scene=run.ui.scene
  eq(run.ui.light.top,1,"it begins out of white")
  local stack,first,last=scene.stack,nil,nil
  for n=1,60 do
    wait(run)
    if stack.left==1 and not first then first=n end
    if stack.left==10 and not last then last=n end
    if scene.phase~="stack" then break end
  end
  eq(last-first,27,"three frames for each");eq(scene.phase,"count","then the countdown")
  eq(run.game.sounds[2241],10,"ten thuds");eq(run.game.sounds[2237],1,"and the stack is ready")
  for i,b in ipairs(stack.blocks) do
    eq(b.sprite.y,172-i*4,"block "..i)
    eq(b.spot.x-b.sprite.x>=-16 and b.spot.x-b.sprite.x<=17,true,"its weak spot is on it")
  end
  -- A new block has its weak spot in another corner.
  local slots={}
  for i,b in ipairs(stack.blocks) do slots[i]=b.slot end
  toPlay(run)
  stack.left=0
  for _=1,60 do wait(run);if stack.left==10 and not stack.falling then break end end
  for i,b in ipairs(stack.blocks) do eq(b.slot~=slots[i],true,"moved") end
  -- What counts as a touch of the top block, which lies at 120,132.
  for _,v in ipairs({{120,114,true},{120,113,false},{120,144,true},{120,145,false},{90,144,true},{90,143,false},
    {104,114,true},{97,129,true},{97,128,false},{150,114,true},{150,115,false},{136,144,true},{143,129,true},{143,130,false}}) do
    eq(stack:touched(v[1],v[2]),v[3],"touch "..v[1]..","..v[2])
  end
  local spot=stack.blocks[10].spot
  for _,v in ipairs({{0,-1,-2,true},{0,1,0,true},{0,1,1,false},{0,-2,-1,true},{0,0,2,false},{1,2,0,true},{1,3,0,false},{1,-2,-2,true},{2,2,1,true},{2,1,2,true},{2,2,2,false}}) do
    eq(stack:onSpot(spot.x+v[2],spot.y+v[3],v[1]),v[4],("spot %d at %d,%d"):format(v[1],v[2],v[3]))
  end
end

-- Blows.
do
  local run=start(2)
  local scene=toPlay(run)
  for team=2,4 do scene.minds[team].tick=function() end end
  local own,stack,deeds=scene.own,scene.stack,run.course.deeds[1]
  local member=own.members[1]
  member.power,member.most,member.stamina,member.kind=60,100,100,1
  tap(run,133,140)
  eq(stack.score,0,"not through yet");eq(stack.blocks[10].health,40,"40 left");eq(stack.blocks[10].sprite.seq,2,"cracks")
  eq(own.mode,"hit","it swings");eq(deeds[1].tackles,1,"a blow");eq(own.gauge,0,"beside the spot")
  tap(run,133,140)
  eq(stack.score,1,"broken");eq(stack.left,9,"nine left");eq(stack.blocks[9].health,80,"the rest goes on")
  eq(member.stamina,96,"two frames after the last one it costs 4");eq(deeds[1].points,1,"a point")
  wait(run,12)
  local spot=stack.blocks[9].spot
  tap(run,spot.x,spot.y)
  eq(stack.score,3,"220 from the weak spot");eq(stack.blocks[7].health,60,"60 left of the third")
  eq(member.stamina,96,"nothing after a pause");eq(own.gauge,30,"the gauge fills")
  eq(scene.shake~=nil or scene.scroll~=16,true,"the ground shakes")
  wait(run,20)
  eq(own.gauge,20,"and falls by itself")
  own.gauge=72
  spot=stack.blocks[7].spot
  Players.hold(run.ui,spot.x,spot.y);wait(run);Players.hold(run.ui)
  eq(own.full,true,"full");eq(run.game.sounds[2239],1,"with a sound")
  wait(run,20)
  local left=stack.left
  tap(run,stack.blocks[left].sprite.x+15,stack.blocks[left].sprite.y+10)
  eq(stack.score,5+left-stack.left,"210 anywhere")
  wait(run,70)
  eq(own.full,false,"after three seconds it is over");eq(own.gauge,0,"empty");eq(member.stamina,10,"and it is worn out")
  -- It breaks down, and rests for two seconds.
  local ticks=0
  while own.mode~="exhausted" and ticks<60 do
    if stack.left>0 and not stack.falling then stack.blocks[stack.left].health=100;tap(run,133,stack.blocks[stack.left].sprite.y+8) else wait(run) end
    ticks=ticks+1
  end
  eq(own.mode,"exhausted","no strength left");eq(deeds[1].failures,1,"a failure");eq(member.stamina,0,"nothing")
  local before=stack.blocks[stack.left].health
  tap(run,133,stack.blocks[stack.left].sprite.y+8)
  eq(stack.blocks[stack.left].health,before,"it can't hit")
  run.ui:keypressed("x");wait(run)
  eq(own.active,1,"nor be called back");eq(run.game.sounds[2204],1,"which the button says")
  ticks=0
  while own.mode=="exhausted" and ticks<80 do wait(run);ticks=ticks+1 end
  eq(ticks>50 and ticks<=61,true,"two seconds of rest");eq(member.stamina,8,"then 8")
end

-- Three ways to send in the next one.
do
  local run=start(3)
  local scene=toPlay(run)
  local own=scene.own
  local function settle(n)
    eq(own.active,n,"number "..n);eq(own.mode,"switch","it changes")
    eq(own:canHit(),false,"no blow meanwhile")
    local ticks=0
    while own.mode=="switch" do
      if ticks%4==0 then Paint.panel(run.ui,true) end
      wait(run);ticks=ticks+1
    end
    eq(ticks,26,"as long as the computer takes");eq(own.body.member,n,"it is there")
    eq(own.lower.member,n%3+1,"the next one waits below");eq(own.upper.member,(n+1)%3+1,"the last one above")
    eq(own.lower.y,136,"in its place");eq(own.upper.y,48,"in its place")
  end
  run.ui:keypressed("x");wait(run);settle(2)
  Players.hold(run.ui,63,31);wait(run);Players.hold(run.ui);settle(3)
  eq(run.game.sounds[2203],2,"the button sounds")
  for i=0,4 do Players.hold(run.ui,136,140-i*8);wait(run) end
  Players.hold(run.ui);wait(run);settle(1)
  -- Too slow, too short.
  for i=0,10 do Players.hold(run.ui,136,140-i*6);wait(run) end
  Players.hold(run.ui);wait(run)
  eq(own.active,1,"a slow stroke is none")
  for i=0,3 do Players.hold(run.ui,136,140-i*10);wait(run) end
  Players.hold(run.ui);wait(run)
  eq(own.active,1,"nor a short one")
  eq(run.course.deeds[1][1].switches,1,"counted for the one that leaves")
end

-- With the pad: the hand moves to the weak spot, A hits.
do
  local run=start(4)
  local scene=toPlay(run)
  local keys={}
  run.ui.down=function(_,key) return keys[key] end
  local stack,pen=scene.stack,scene.stylus
  local spot=stack.blocks[10].spot
  for _=1,60 do
    local key=pen.x<spot.x and "right" or pen.x>spot.x and "left" or pen.y<spot.y and "down" or pen.y>spot.y and "up"
    if not key then break end
    keys={[key]=true}
    wait(run);keys={};wait(run)
  end
  eq(pen.x..","..pen.y,spot.x..","..spot.y,"a pixel at a time")
  keys={z=true};wait(run)
  eq(stack.score>=1,true,"A hits it");eq(run.course.instructions,1,"one order")
  keys={};wait(run)
  scene:touch(133,140);wait(run)
  eq(run.course.instructions,2,"a short tap counts")
end

-- The others: what they decide, and that they hit and tire.
do
  local run=start(5)
  local course,ui=run.course,run.ui
  local mind=Teams.Mind.new(ui,course,2)
  local m=mind.members[1]
  local function often(f) local n=0;for _=1,2000 do if f() then n=n+1 end end;return n/2000 end
  local function near(got,want,what) checks=checks+1;if math.abs(got-want)>.04 then error(what..": "..got.." for "..want,2) end end
  m.stamina=4;near(often(function() return mind:wantsChange() end),.85,"worn out")
  mind.gauge=90;near(often(function() return mind:wantsChange() end),.35,"but nearly there")
  mind.gauge=0;m.stamina=12;near(often(function() return mind:wantsChange() end),.1,"half tired")
  m.stamina=40;near(often(function() return mind:wantsChange() end),0,"fresh")
  near(often(function() return mind:wantsMore() end),1,"fresh again");m.stamina=5
  near(often(function() return mind:wantsMore() end),.6,"tired again")
  m.power,m.stamina,mind.health,mind.recent=60,40,100,nil
  mind:hit(true)
  eq(mind.score,2,"220");eq(mind.health,80,"the rest goes on");eq(mind.gauge,30,"the gauge");eq(m.stamina,40,"the first is free")
  mind.since=2;mind:hit(false)
  eq(m.stamina,36,"the second costs");eq(mind.health,20,"60 more")
  mind.score,mind.health=9,50;mind.since=5;mind:hit(false)
  eq(mind.mode,"stack","ten are gone")
  m.stamina,mind.mode=2,"ready";mind.since=2;mind:hit(false)
  eq(mind.mode,"exhausted","worn out");eq(course.deeds[2][1].failures,1,"a failure")
end

-- Whole rounds.
local wins,losses=0,0
for seed=1,6 do
  for _,aim in ipairs({1,0}) do
    Players.aim=aim
    local run=Players.finish(start(seed),Players.BlockSmash,3000)
    local r,deeds=run.result,run.course.deeds
    if r[1]>math.max(r[2],r[3],r[4]) then wins=wins+1 elseif r[1]<math.min(r[2],r[3],r[4]) then losses=losses+1 end
    for team=1,4 do
      eq(deeds[team][1].points+deeds[team][2].points+deeds[team][3].points,r[team],"every block is somebody's")
      eq(r[team]>=(team==1 and 10 or 30) and r[team]<=130,true,"a likely number")
    end
    eq(run.game.sounds[2199],3,"the last three seconds")
    eq(run.course.instructions>40,true,"touches are counted")
  end
end
eq(wins>=4,true,"it can be won");eq(losses>=4,true,"and lost")
do
  local run=Players.finish(start(1),nil,3000)
  eq(run.result[1],0,"nothing breaks by itself");eq(run.course.instructions,0,"and nothing was told to")
end

-- Both screens, on two and on one, also with twenty bars full.
do
  Players.aim=1
  local run=start(3)
  local top,seen
  Players.finish(run,function(ui,scene,n)
    Players.BlockSmash(ui,scene,n)
    if scene.phase=="play" and scene.timer==300 then scene.stack.score=130;scene.minds[2].score=99 end
    if n%41==0 and scene.phase~="out" and n>10 then
      local dual=n%2==0
      Paint.panel(ui,dual)
      eq(Paint.colors(0,0,256,dual and 192 or 96)>8,true,"something is on the upper screen")
      eq(Paint.colors(0,dual and 192 or 96,256,dual and 192 or 96)>16,true,"and on the lower one")
    end
    if scene.rows then top,seen=scene.rows[1],scene.told or seen end
  end,3000)
  Paint.stop()
  eq(top.slabs[5].shown,true,"five slabs after a hundred");eq(top.bars[6].shown and not top.bars[19].shown,true,"and the row again")
  eq(seen,run.result[1],"the result is told")
end
print("pokeathlon_block_smash_test: "..checks.." checks passed")
