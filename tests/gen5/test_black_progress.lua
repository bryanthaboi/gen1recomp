-- Earn a fresh Route 1 catch or reuse an isolated Unova smoke checkpoint.
-- A copy is used in memory. All travel uses clock ticks and key presses.
-- BLACK_ROM=<IRBO> luajit tests/gen5/test_black_progress.lua
-- BLACK_CHECKPOINT also accepts the third, fifth, sixth and seventh Gym
-- exits, the cave exit and the Icirrus Center exit before the seventh Gym.
-- The mountain crossing uses the winter map. After the summit, the
-- tower exit, Fly landing in Nimbasa, castle return and Route 9
-- arrival, Opelucid Center exit, eighth Gym exit and League approach are also accepted.
-- The League stairs and the throne room before the encounter can resume the ending.
-- An earned first-clear copy from this driver starts the postgame checks only.
-- UNOVA_POSTGAME=1 continues from a fresh run through the second ending.
local version=...=="white" and "white" or "black"
local checkpoint,rom=os.getenv(version:upper().."_CHECKPOINT"),os.getenv(version:upper().."_ROM")
if not rom then return end
-- This input route crosses the winter courtyard and the frozen Route 8.
-- Always exercise it on a fresh run, regardless of the host calendar.
if not checkpoint then
  local time=os.time
  local winter=time{year=2026,month=12,day=29,hour=12}
  os.time=function(date) return date and time(date) or winter end
end
love=require("tests.love_stub")
require("tests.gen5._images")
love.audio=nil
local function read(path)
  local f=assert(io.open(path,"rb"))
  local bytes=assert(f:read("*a"))
  f:close()
  return bytes
end
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local cart=require("src.import.gen5.Cart").open(read(rom),version)
local Game5=require("src.core.Game5")
-- Keep everyone where the events put them while this drives the field.
require("src.core.game5.field.Idle").update=function() end
require("src.core.GameVersion").set(version)
if checkpoint then
  love.filesystem.write("saves/"..version.."/slot1.lua",read(checkpoint))
else
  local first=Game5.new()
  first:init(cart,{})
  require("tests.support.black_route")(first,1,function() end)
  first:reset()
end
local g=Game5.new()
g:init(cart,{})
math.randomseed(624)
local function state()
  local p=g.player
  return ("%s %d,%d %s %s"):format(p.map,p.x,p.y,g.mode,g.scriptError or "")
end
local function tick()
  g:update(1/60)
  assert(not g.scriptError,state())
end
local function press(k)
  require("tests.support.black_turn")(g,k)
  g:keypressed(k)
  g:keyreleased(k)
  tick()
end
local fought,won={},{}
local battleKey,creditsTick
local defend,training,castelia=false,false,false
local function wait(catchId)
  -- Long scripted walks and battles must complete through the game clock.
  for _=1,creditsTick and 90000 or 48000 do
    local mode=g.mode
    -- A wild battle on the same walk replaces the trainer's.
    if g.battle.opponent and g.battle.result then won[g.battle.opponent.id]=g.battle.result=="win" end
    if mode~="battle" then
      for _,m in ipairs(g.player.party) do m.hp=math.min(m.hp,m.maxHp or m.hp) end
    end
    if mode=="field" and not g.motion and not g.script then return end
    if mode=="credits" and creditsTick then creditsTick(g)
    elseif mode=="services" and g.service.outfit then
      local s=g.service
      if s.held or s.mode=="check" then press("z")
      elseif s.mode=="ring" and s.keyTurn==0 and not s.spin then
        if s.outfit.count>0 then press("x") else press("right") for _=1,10 do tick() end press("z") end
      else tick() end
    elseif mode=="dialogue" or mode=="services" then press("z")
    elseif mode=="menu" or mode=="bag" or mode=="party" then press("x")
    elseif mode=="confirm" then press(g.cursor==1 and "z" or "up")
    elseif mode=="battle" then
      local b=g.battle
      if b.opponent then fought[b.opponent.id]=true end
      -- The route must not depend on luck in battle.
      if b.mode=="commands" and not defend then
        b.hero.hp,b.hero.status=b.hero.maxHp*3,nil
        for _,m in ipairs(b.hero.moves) do if m.pp<=1 then m.pp=b:move(m.id).pp end end
      end
      local key=battleKey and battleKey(b)
      if b.mode=="ask" and b.picks[1].label==b:msg(16,6) then
        press("x") -- Keep battling when the opposing trainer sends out another Pokémon.
      elseif b.mode=="learn" and b.roster.page=="forget" then press("z")
      elseif b.mode=="party" and b.roster.page=="menu" then press("z")
      elseif key then press(key)
      elseif b.mode=="party" then
        local mon=b.p.party[b.cursor]
        press(mon and mon.hp>0 and mon~=b.hero and "z" or "right")
      elseif b.mode=="message" and b.duration>0 then tick()
      elseif b.mode=="commands" and b.kind=="wild" and b.foe.id==catchId then
        assert(b:ballCount()>0,"out of balls")
        press(b.cursor==2 and "z" or "left")
      elseif b.mode=="bag" and b.kind=="wild" and b.foe.id==catchId then
        local ball=(g.player.inventory[2] or 0)>0 and 2 or b.ballId
        press(require("tests.support.black_ball")(b.sack,ball))
      elseif b.mode=="commands" and b.kind=="wild" and b.cursor~=4
          and (not training or g.player.map=="zone:355" and
            (b.foe.id==629 or b.foe.id==590 or b.foe.id==539 or b.foe.id==626)) then press("down")
      elseif b.mode=="learn" and b.candidate.id==437 and g.player.map=="zone:355" then
        -- Replace Vine Whip with Leaf Storm, keeping Leaf Blade and Cut.
        assert(b.learning.moves[3].id==22)
        press(b.cursor==3 and "z" or "down")
      elseif b.mode=="learn" then
        -- The castle or Route 11 can level the dragon before League training.
        local claw=b.learning.id==644 and b.candidate.id==337
        press((claw or b.candidate.id==348 or b.candidate.id==406) and "z" or "x")
      elseif b.mode=="moves" then
        local slot=1
        for i,m in ipairs(b.hero.moves) do
          if m.pp>0 and (b:move(m.id).power==0)==defend then slot=i break end
        end
        -- Conserve Leaf Blade for the second half of the castle fights.
        local guard=b.opponent and (b.opponent.id==224 or b.opponent.id==227)
        local cut=castelia and b.foe.id~=557 or guard and (b.foe.id==568 or b.foe.id==510)
        local gym=g.player.map=="zone:121"
        if (cut or gym and b.hero.moves[1].pp==0 or g.player.map=="zone:221" and b.foe.id==545)
            and b.hero.moves[4]
            and b.hero.moves[4].id==15 and b.hero.moves[4].pp>0 then slot=4 end
        -- Use Leer once against Druddigon before attacking.
        local leer=b.hero.moves[2]
        if gym and b.opponent and b.opponent.id==(version=="white" and 132 or 133) and b.foe.id==621
            and b.hero.id==497 and leer and leer.id==43 and leer.pp==30 then slot=2 end
        if b.opponent and b.opponent.id==588 and b.foe.id==500 then
          local storm=b.hero.moves[3]
          if b.hero.id==497 and b.hero.hp<b.hero.maxHp*0.65
              and storm and storm.id==437 and storm.pp==5 then slot=3 end
          if b.hero.id==527 then slot=2 end
        end
        press(b.cursor==slot and "z" or "right")
      else press("z") end
    else tick() end
  end
  error("busy "..state().." "..tostring(g.battle.mode).." "..tostring(g.battle.cursor).." "..tostring(g.battle.kind))
end
local function talk(dir)
  press(dir)
  press("z")
  wait()
end

local dirs={{"up",0,-1},{"right",1,0},{"left",-1,0},{"down",0,1}}
-- Search only the active map. Choose the destination from the cartridge's event data.
local function path(tx,ty)
  local p=g.player
  -- The same coordinates can lie on the log or the path underneath it.
  -- Ask about each edge from its own origin without moving the player.
  local origin={}
  for k,v in pairs(p) do origin[k]=v end
  local q={{p.x,p.y,upper=p.upper}}
  local seen={{},{}}
  seen[p.upper and 2 or 1][65536*p.y+p.x]=true
  for i=1,16384 do
    local current=q[i]
    if not current then break end
    origin.x,origin.y,origin.upper=current[1],current[2],current.upper
    for _,d in ipairs(dirs) do
      local x,y=current[1]+d[2],current[2]+d[3]
      local key=y*65536+x
      local tile,err,upper=g.field:tile(origin,x,y)
      local plane=seen[upper and 2 or 1]
      local open=tile=="floor" or tile=="grass"
      if not plane[key] and (open or type(tile)=="table") then
        plane[key]=true
        local entry={x,y,current,d[1],upper=upper}
        if x==tx and y==ty then
          local steps={}
          while entry[3] do
            steps[#steps+1]=entry[4]
            entry=entry[3]
          end
          return steps
        end
        if open then q[#q+1]=entry end
      elseif err and x==tx and y==ty then
        error(err)
      end
    end
  end
  error(("no route to %d,%d from "):format(tx,ty)..state())
end
local function walk(tx,ty)
  local p=g.player
  if p.x==tx and p.y==ty then return end
  local steps=path(tx,ty)
  for i=#steps,1,-1 do
    local x,y,map=p.x,p.y,p.map
    press(steps[i])
    wait()
    if p.map~=map then return end
    if i>1 then assert(p.x~=x or p.y~=y,state()) end
  end
end
local function check(label)
  print(label,state())
  for name in pairs(package.loaded) do
    assert(not name:match("^src%.core%.game5%.native%."),name)
  end
end
local function save()
  local p=g.player
  press("f1")
  assert(g.hint=="Game saved",state().." "..tostring(g.hint))
  press("f2")
  assert(g.hint=="Game loaded" and g.player~=p and g.player.map==p.map and g.player.x==p.x and g.player.y==p.y)
end
local function continueGame()
  require("tests.support.black_title")(g)
  assert(g.mode=="titlesave" and g.continue and g.continue.version==version and not g.recovered,state())
  press("z")
  wait()
  check("Continue")
end
continueGame()
local function awaitMode(mode)
  for _=1,240 do
    local box=mode=="services" and g.service and g.service.box
    if g.mode==mode and not ((mode=="confirm" or box and box.prompt) and g:printing()) then return end
    tick()
  end
  error("expected "..mode.." in "..state())
end
local function menu(choice)
  press("escape")
  awaitMode("menu")
  if g.menu.unlit then press("z") end
  local slot=assert(({1,3,2,5,6})[choice])
  if g.menu.slot%2~=slot%2 then press(slot%2==0 and "right" or "left") end
  for _=1,2 do
    if g.menu.slot~=slot then press(g.menu.slot<slot and "down" or "up") end
  end
  assert(g.menu.choice==choice)
  press("z")
end
local function bagItem(item)
  awaitMode("bag")
  local pocket=require("src.core.game5.Inventory").info(g.cart,item).pocket
  for _=1,5 do if g.bagPocket~=pocket then press("right") end end
  for _=1,#g.items do
    if g.items[g.cursor]==item then break end
    press("down")
  end
  assert(g.items[g.cursor]==item)
  press("z")
  if g.bagDetail then press("z") end
end
local function useOnLead(item)
  menu(2)
  bagItem(item)
  awaitMode("party")
  press("z")
end
local function reopen()
  g:reset()
  g=Game5.new()
  g:init(cart,{})
  continueGame()
  return g
end
local input={
  press=press,wait=wait,tick=tick,walk=walk,check=check,save=save,talk=talk,useOnLead=useOnLead,
  fought=fought,won=won,awaitMode=awaitMode,reopen=reopen,setTraining=function(active) training=active end,
  battleKeys=function(choose) battleKey=choose end,
}
-- Drive the cartridge party grid and its contextual rows by action.
input.menu,input.bagItem=menu,bagItem
local function member(slot,action)
  menu(1)
  awaitMode("services")
  local s=g.service
  assert(s.screen==require("src.core.game5.menu.Member"))
  for _=2,slot do press("right") end
  assert(s.index==slot)
  press("z")
  for _,row in ipairs(s.rows) do
    if type(row)=="table" and (row.action==action or row.move==action) then return press("z") end
    press("down")
  end
  error("missing party action "..action)
end
local function closeParty()
  for _=1,60 do
    if g.mode=="field" and not g.script then return end
    if g.mode=="services" then press(g.service.line and "z" or "x")
    elseif g.mode=="menu" then press("x")
    else tick() end
  end
  error("could not close party in "..state())
end
function input.lead(id)
  for slot,mon in ipairs(g.player.party) do
    if mon.id==id then
      if slot==1 then return end
      member(slot,"SWITCH")
      for _=2,slot do press("left") end
      assert(g.service.index==1)
      press("z")
      closeParty()
      return assert(g.player.party[1].id==id)
    end
  end
  error("missing party species "..id)
end
function input.egg(give)
  member(1,"ITEM")
  if not give then press("down") end
  press("z")
  if give then bagItem(231) end
  closeParty()
  assert((g.player.party[1].item==231)==give)
end
function input.fly(id)
  local field=require("src.core.game5.Services")
  assert(field.canUse(g.player,19))
  local slot
  for i,mon in ipairs(g.player.party) do
    for _,move in ipairs(mon.moves) do if move.id==19 then slot=i end end
  end
  member(assert(slot),19)
  awaitMode("services")
  local listed=false
  for _,stop in ipairs(field.destinations(g)) do listed=listed or stop.zone==id end
  assert(listed)
  for _,place in ipairs(g.service.places) do
    if place.zone==id then g.service.cx,g.service.cy=place.snapX,place.snapY end
  end
  for _=1,8 do tick() end
  assert(g.service.place.zone==id)
  press("z")
  wait()
  check("Fly")
  assert(g.player.map==g.field:mapName(id))
  save()
end
local function postgame()
  for id in pairs(fought) do fought[id]=nil end
  math.randomseed(624)
  -- The second ending commits before the credits and omits the demo.
  local parts,automatic={},nil
  local slot="saves/"..version.."/slot1.lua"
  creditsTick=function(host)
    local scene=assert(host.credits)
    if scene.part~=parts[#parts] then
      parts[#parts+1]=scene.part
      assert(not host:quickSaveAllowed() and host.player.credits==2)
      if scene.part=="credits" then automatic=assert(love.filesystem.read(slot)) end
    end
    if scene.part=="end" and scene.phase=="wait" then press("z") else tick() end
  end
  require("tests.support.black_post_clear")(g,input)
  creditsTick=nil
  assert(table.concat(parts,",")=="credits,end" and not g.credits)
  assert(g.player.map=="bedroom" and automatic and love.filesystem.read(slot)==automatic)
  reopen()
  local p=g.player
  assert(love.filesystem.read(slot)==automatic and p.credits==2 and p.postgame and p.flags[0x97b])
  assert(p.map=="bedroom" and p.x==5 and p.y==6 and p.dir=="down")
  local log=p.services.postgame.hallOfFame
  assert(#log==1 and log[1].entry==1 and #log[1].party==#p.party)
  for i,m in ipairs(p.party) do
    assert(m.hp==m.maxHp and log[1].party[i].id==m.id and log[1].party[i].level==m.level)
  end
  check("Second credits and Hall of Fame Continue")
  assert(not p.flags[0x331])
  walk(9,2)
  walk(5,10)
  walk(777,740)
  walk(6,7)
  talk("up")
  assert(g.player.map=="lab" and g.player.flags[0x15f] and g.player.flags[0xac5])
  talk("up")
  check("Bianca in the lab")
  g:reset()
  print("PASS "..cart.soundProfile.name.." second credits, Hall of Fame and Continue")
end
if checkpoint and g.player.postgame then return postgame() end
local function castle()
  local parts,automatic={},nil
  local slot="saves/"..version.."/slot1.lua"
  creditsTick=function(host)
    local scene=assert(host.credits)
    if scene.part~=parts[#parts] then
      parts[#parts+1]=scene.part
      assert(not host:quickSaveAllowed() and host.player.vars[0x40b6]==5)
      if scene.part=="end" then
        assert(host.player.map=="bedroom" and host.player.credits==1)
        automatic=assert(love.filesystem.read(slot))
      end
    end
    if scene.part=="end" and scene.phase=="wait" then press("z") else tick() end
  end
  require("tests.support.black_late")(g,input)
  creditsTick=nil
  assert(table.concat(parts,",")=="credits,demo,end" and not g.credits)
  assert(g.player.postgame and g.player.vars[0x40b6]==6 and g.player.map=="bedroom")
  -- The game writes before The End. Do not quick-save the later script state.
  assert(automatic and love.filesystem.read(slot)==automatic)
  reopen()
  local p=g.player
  assert(love.filesystem.read(slot)==automatic and p.vars[0x40b6]==5)
  assert(p.map=="bedroom" and p.x==5 and p.y==6 and p.dir=="down")
  assert(p.postgame and p.credits==1 and p.flags[0x960] and p.flags[0x133] and p.caught[version=="white" and "644" or "643"])
  assert(not g.credits and not g.script and g:quickSaveAllowed())
  for _,mon in ipairs(p.party) do assert(mon.hp==mon.maxHp) end
  print("PASS "..cart.soundProfile.name.." first credits, automatic save and Continue")
  if os.getenv("UNOVA_POSTGAME")=="1" then return postgame() end
  g:reset()
end
local function league()
  local p=g.player
  assert(p.map=="zone:136" and p.x==32 and p.y==57 and p.rail==nil)
  for i=1,8 do assert(p.badges[i] and p.flags[135+i]) end
  assert(p.vars[0x40b8]==4 and p.flags[594] and p.vars[0x40cf]==1)
  require("tests.support.black_late")(g,input)
  reopen()
  assert(g.player.map=="zone:138" and g.player.x==30 and g.player.y==83 and g.player.dir=="down")
  for flag=0x969,0x96c do assert(g.player.flags[flag]) end
  return castle()
end
local function afterEighth()
  require("tests.support.black_late")(g,input)
  reopen()
  return league()
end
local function afterCastle()
  require("tests.support.black_late")(g,input)
  reopen()
  assert(g.player.badges[8] and g.player.map=="zone:120" and g.player.x==430 and g.player.y==(version=="white" and 140 or 139))
  return afterEighth()
end
local function afterTower()
  require("tests.support.black_late")(g,input)
  reopen()
  assert(g.player.map=="zone:158" and g.player.x==61 and g.player.y==32)
  assert(g.player.vars[0x409f]==1)
  return afterCastle()
end
local function late()
  require("tests.support.black_late")(g,input)
  reopen()
  assert(g.player.map=="zone:205" and g.player.x==179 and g.player.y==146)
  assert(g.player.badges[7] and g.player.vars[0x40a7]==9 and g.player.vars[0x4035]==790)
  return afterTower()
end
local function middle()
  require("tests.support.black_middle")(g,input)
  if g.player.season==4 then return late() end
  g:reset()
  print("PASS "..cart.soundProfile.name.." through the sixth Gym exit")
end
if checkpoint and (g.player.map=="zone:138" or g.player.map=="zone:278"
    and g.player.x==16 and g.player.y==43 and g.player.vars[0x40b6]==1) then return castle() end
if checkpoint and g.player.map=="zone:136" then return league() end
if checkpoint and g.player.badges[8] and g.player.map=="zone:120"
    and g.player.x==430 and g.player.y==(version=="white" and 140 or 139) then return afterEighth() end
if checkpoint and g.player.badges[7] and (
    g.player.map=="zone:158" and g.player.x==61 and g.player.y==32 and g.player.vars[0x409f]==1 or
    g.player.map=="zone:348" and g.player.x==337 and g.player.y==175 or
    g.player.map=="zone:120" and g.player.x==425 and g.player.y==173 and not g.player.badges[8]) then
  return afterCastle()
end
if checkpoint and g.player.badges[7] and g.player.vars[0x40a7]==9 and (
    g.player.map=="zone:205" or g.player.map=="zone:62" and g.player.x==406 and g.player.y==469) then
  return afterTower()
end
if checkpoint and g.player.badges[6] and (
    g.player.map=="zone:107" and g.player.x==78 and g.player.y==269 or
    g.player.map=="zone:113" and g.player.x==184 and g.player.y==196 and not g.player.badges[7] or
    g.player.map=="zone:113" and g.player.x==171 and g.player.y==169 and g.player.badges[7]) then
  return late()
end
if checkpoint and (g.player.map=="zone:31" and g.player.badges[3] or
    g.player.map=="zone:96" and g.player.x==212 and g.player.y==401 and g.player.badges[5] or
    g.player.map=="zone:107" and g.player.x==103 and g.player.y==310 and g.player.badges[5]) then
  return middle()
end
assert(g.player.starter==495 and g.player.map=="route" and #g.player.party==2 and g.player.vars[0x407c]==1)
walk(791,678)
check("Route 1")
assert(g.player.vars[0x407c]==2)
walk(790,671)
check("Accumula")
assert(g.player.map=="zone:397")
save()
walk(796,659)
talk("up")
check("Center script")
assert(g.player.map=="zone:398" and g.player.flags[520] and g.player.vars[0x407a]==1)
assert(g.player.vars[0x407b]==1)
walk(7,12)
talk("up")
check("Healed")
for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
assert(g.player.flags[511] and g.player.vars[0x407b]==3)
save()
walk(7,19)
check("Exit")
assert(g.player.map=="zone:397")
walk(796,657)
check("Re-entry")
assert(g.player.map=="zone:398")
walk(7,19)
check("Second exit")
assert(g.player.map=="zone:397")
save()

-- Intentionally exhaust the party using status moves. Reload before the rematch.
defend=true
walk(790,657)
check("Blackout")
assert(g.battle.result=="lose","unexpected battle result")
for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
assert(g.player.vars[0x407a]==2)
press("f2")
check("Rematch")
assert(g.hint=="Game loaded" and g.player.map=="zone:397")
defend=false
walk(790,657)
check("Plaza")
assert(g.battle.opponent.id==64 and g.battle.result=="win")
assert(g.player.vars[0x407a]==3,"plaza objective incomplete")
assert(g.player.flags[0x20b] and not g.player.flags[0x27e])
save()
assert(g.player.vars[0x407a]==3 and g.player.flags[0x20b])
walk(768,647)
check("Gate")
assert(g.player.map=="zone:320")
walk(1,5)
check("Route 2")
assert(g.player.map=="zone:319")
walk(754,649)
check("Route 2 call")
assert(g.player.runningShoes and g.player.vars[0x407d]==1)
save()

-- Return through the gate for healing during ordinary grass battles.
local function recover()
  walk(761,647)
  assert(g.player.map=="zone:320")
  walk(15,5)
  assert(g.player.map=="zone:397")
  walk(796,657)
  assert(g.player.map=="zone:398")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  assert(g.player.map=="zone:397")
  walk(768,647)
  walk(1,5)
  assert(g.player.map=="zone:319")
end
local function train(level)
  local lead=g.player.party[1]
  training=true
  for i=1,4000 do
    if lead.level>=level then break end
    if lead.hp<18 or lead.moves[1].pp<=3 then recover() end
    walk(i%2==1 and 750 or 749,647)
    assert(g.player.map=="zone:319" and lead.hp>0,state())
  end
  training=false
  assert(lead.level>=level)
  recover()
  check("Trained to "..lead.level)
  save()
end
recover()
train(19)
local function trainer(id)
  check("Trainer "..id)
  assert(g.battle.opponent and g.battle.opponent.id==id and g.battle.result=="win",state())
  assert(g.player.defeatedTrainers[id])
  save()
  assert(g.player.defeatedTrainers[id])
end
walk(754,637)
trainer(1)
walk(769,633)
trainer(2)
walk(781,620)
trainer(85)
walk(786,613)
check("Rival")
assert(won[498])
assert(g.player.vars[0x407d]==2)
save()
walk(786,607)
check("Striaton")
assert(g.player.map=="zone:6")

local function striatonCenter()
  walk(781,587)
  assert(g.player.map=="zone:8")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  assert(g.player.map=="zone:6")
end
striatonCenter()
walk(774,586)
assert(g.player.map=="zone:15")
walk(9,3)
talk("up")
check("School")
assert(won[287])
assert(g.player.flags[0x21a] and not g.player.flags[0x21b] and g.player.flags[0xc0])
assert(g.player.inventory[155]==3)
walk(7,15)
assert(g.player.map=="zone:6")
save()
striatonCenter()

-- Unlock the Gym and try a wrong switch before solving each curtain.
walk(788,588)
talk("up")
check("Gym door")
assert(g.player.flags[0x21b])
walk(788,586)
check("Gym entry")
assert(g.player.map=="zone:7")
save()
assert(g.player.vars[0x4082]==1 and g.player.inventory[30]==1)
local function switch(x,y,stage)
  walk(x,y)
  check("Curtain "..stage)
  assert(g.player.vars[0x4082]==stage,state())
end
switch(9,36,1)
switch(15,36,2)
walk(15,30)
trainer(9)
switch(9,26,3)
walk(9,20)
trainer(10)
switch(12,16,4)
switch(12,6,5)
save()
walk(12,4)
talk("up")
check("First badge")
assert(won[11],state())
save()
assert(g.player.badges[1] and g.player.inventory[410]==1)
walk(12,43)
check("Gym exit")
assert(g.player.map=="zone:10")
save()
assert(g.player.vars[0x4094]==1 and g.player.inventory[420]==1)
assert(g.player.flags[541] and g.player.services.objects["zone:9"][2].x==5)

local function teach(item,move,slot)
  useOnLead(item)
  awaitMode("services")
  for _=1,slot do press("down") end
  press("z")
  press("z")
  wait()
  assert(g.player.party[1].moves[slot].id==move)
end
teach(420,15,4)
save()

local function leaveLab()
  walk(10,2)
  check("Downstairs")
  assert(g.player.map=="zone:9")
  walk(7,10)
  assert(g.player.map=="zone:6")
end
leaveLab()
striatonCenter()

-- Use the earned machine in the field and return to the lab.
walk(805,580)
check("Dreamyard")
assert(g.player.map=="zone:152")
save()
walk(15,28)
trainer(8)
walk(23,27)
talk("up")
check("Cut")
assert(g.field:tile(g.player,23,26)=="floor")
walk(23,26)
check("Dreamyard entrance")
assert(g.player.vars[0x4094]==2)
save()
walk(25,23)
assert(g.player.vars[0x4094]==3)
walk(27,14)
check("Dreamyard battles")
assert(g.player.vars[0x4094]==4)
assert(fought[293] and fought[308] and g.battle.result=="win")
save()
walk(8,28)
assert(g.player.map=="zone:6")
walk(789,594)
assert(g.player.map=="zone:9")
walk(8,2)
assert(g.player.map=="zone:10")
walk(11,7)
talk("down")
check("Lab")
save()
assert(g.player.cgear and g.player.vars[0x4094]==5)
leaveLab()
walk(750,584)
save()

-- The second party member comes from the Route 1 catch.
math.randomseed(624)
walk(750,575)
check("Route 3")
assert(g.player.map=="zone:321")
save()
walk(741,564)
check("Twins")
assert(won[18] and g.battle.format==1)
assert(g.player.vars[0x407e]==1)
save()
walk(717,564)
check("Route 3 rival")
assert(g.battle.opponent.id==56 and g.battle.result=="win")
save()
assert(g.player.vars[0x4095]==1)
walk(680,555)
check("Wellspring entrance")
assert(g.player.vars[0x4095]==3)
walk(679,554)
assert(g.player.map=="zone:324")
save()
walk(25,5)
check("Wellspring")
assert(fought[294] and fought[62] and g.battle.result=="win")
assert(g.battle.allyTrainer.id==56 and g.battle.partner.id==63)
save()
assert(g.player.vars[0x4095]==4)
walk(30,5)
assert(g.player.map=="zone:321")
if g.player.vars[0x4095]==4 then walk(716,565) end
check("Reunion")
save()
assert(g.player.vars[0x4095]==5 and g.player.inventory[14]==3)
walk(716,580)
trainer(3)
walk(719,582)
assert(g.player.vars[0x407e]==2)
walk(750,576)
assert(g.player.map=="zone:6")
striatonCenter()
walk(750,575)
assert(g.player.map=="zone:321")
walk(685,593)
trainer(84)
walk(678,599)
check("Nacrene gate")
assert(g.player.map=="zone:27")
save()

-- After reaching Nacrene, use its Center between trips back to Route 3.
local function nacreneCenter()
  walk(637,597)
  assert(g.player.map=="zone:20")
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  assert(g.player.map=="zone:16")
end
walk(1,5)
assert(g.player.map=="zone:16")
walk(665,600)
check("Nacrene")
assert(g.player.vars[0x4092]==1)
nacreneCenter()
save()
walk(671,599)
assert(g.player.map=="zone:27")
walk(15,5)
assert(g.player.map=="zone:321")
local function trainingBreak()
  walk(678,599)
  assert(g.player.map=="zone:27")
  walk(1,5)
  assert(g.player.map=="zone:16")
  nacreneCenter()
  walk(671,599)
  assert(g.player.map=="zone:27")
  walk(15,5)
  assert(g.player.map=="zone:321")
end
local function trainRoute3(level)
  training=true
  for i=1,48000 do
    local lead=g.player.party[1]
    if lead.level>=level then break end
    if lead.hp<35 or lead.moves[1].pp<=3 or lead.status and lead.status~=0 then trainingBreak() end
    walk(i%2==1 and 686 or 687,599)
    assert(g.player.map=="zone:321" and lead.hp>0,state())
  end
  training=false
  assert(g.player.party[1].level>=level)
  check("Route 3 training")
  save()
  walk(678,599)
  assert(g.player.map=="zone:27")
  walk(1,5)
  assert(g.player.map=="zone:16")
  nacreneCenter()
end
trainRoute3(33)
walk(644,582)
check("Museum battle")
assert(won[65])
save()
assert(g.player.vars[0x4092]==2)
nacreneCenter()
walk(644,581)
assert(g.player.map=="zone:17")
walk(12,23)
check("Museum tour")
assert(g.player.vars[0x4084]==1)
walk(12,2)
check("Nacrene Gym")
assert(g.player.map=="zone:18")
save()
walk(9,24)
trainer(86)

-- Leave the library partway through and verify the clues survive a second visit.
local function shelf(x,y,stage)
  walk(x,y+1)
  talk("up")
  check("Library "..x..","..y)
  assert(g.player.vars[0x408a]==stage)
end
shelf(6,18,2)
shelf(4,10,3)
shelf(6,3,4)
shelf(6,2,5)
shelf(13,18,6)
save()
local function libraryHeal()
  walk(9,30)
  assert(g.player.map=="zone:17")
  walk(12,28)
  assert(g.player.map=="zone:16")
  nacreneCenter()
  walk(644,581)
  walk(12,2)
  assert(g.player.map=="zone:18")
end
libraryHeal()
assert(g.player.vars[0x408a]==6)
shelf(13,11,6)
assert(g.player.x==12 and g.player.y==12 and not g.field:objectAt(g.player,13,11))
shelf(13,10,7)
assert(g.player.flags[0x80] and g.player.flags[0x81])
save()
libraryHeal()
assert(g.player.vars[0x408a]==7)
walk(12,9)
check("Leader room")
assert(g.player.map=="zone:19")
save()
walk(5,11)
talk("up")
check("Second badge")
assert(won[21],state())
save()
assert(g.player.badges[2] and g.player.inventory[394]==1)
walk(4,19)
assert(g.player.map=="zone:18")
walk(9,30)
assert(g.player.map=="zone:17")
walk(12,9)
check("Museum incident")
assert(g.player.vars[0x4084]==3)
walk(12,28)
check("Outside museum")
assert(g.player.map=="zone:16")
save()
assert(g.player.vars[0x4092]==4 and g.player.badges[2])
walk(607,590)
check("Pinwheel approach")
assert(g.player.map=="zone:154")
save()
walk(592,584)
assert(g.player.vars[0x408d]==1)
walk(584,588)
check("Pinwheel Forest")
assert(g.player.map=="zone:155")
walk(73,71)
check("Pursuit")
save()

local function chase(x,y,stage)
  walk(x,y)
  check("Pursuit "..stage)
  assert(g.player.vars[0x40aa]==stage)
  save()
end
chase(60,73,1)
assert(g.player.defeatedTrainers[32])
chase(46,74,2)
chase(22,53,3)
assert(g.player.flags[551] and g.player.flags[636])
assert(g.player.vars[0x40aa]==3)
walk(25,50)
assert(not g.player.upper)
walk(25,48)
check("Log crossing")
assert(g.player.upper)
save()
assert(g.player.upper and g.player.x==25 and g.player.y==48)
walk(25,43)
assert(not g.player.upper)
walk(37,43)
walk(37,41)
save()
chase(43,33,4)
assert(g.player.vars[0x408d]==3 and g.player.vars[0x4092]==5)
assert(g.player.inventory[81]==1)
assert(g.player.flags[551] and g.player.flags[636])

-- A talks to the object ahead. Only a directional step can jump a ledge.
walk(62,35)
walk(63,35)
assert(g.player.dir=="right")
press("z")
wait()
assert(g.player.x==63 and not g.motion)
local before=g.steps
press("right")
assert(g.motion and g.motion.ledge and g.motion.x==-2 and not g:quickSaveAllowed())
wait()
assert(g.steps==before+1 and g.player.x==65 and g.player.y==35)
press("left")
assert(not g.motion and g.player.x==65 and g.steps==before+1)
check("One-way ledge")
save()
walk(66,35)
walk(66,37)
walk(69,37)
walk(69,38)
walk(72,38)
walk(72,24)
walk(72,23)
check("Forest exit")
assert(g.player.map=="zone:250")
walk(20,25)
check("Bridge gate")
assert(g.player.map=="zone:251")
save()
walk(12,1)
check("Bridge approach")
save()

walk(12,0)
check("Bridge")
assert(g.player.map=="zone:249" and g.player.rail==13 and g.player.x==1 and g.player.y==0)
save()
assert(g.player.rail==13)
local function along(dir,target)
  for i=1,512 do
    press(dir)
    wait()
    if g.player.map==target then
      check("Bridge exit "..i)
      assert(g.player.rail==nil)
      return
    end
  end
  error("bridge exit missing "..state())
end
along("up","zone:252")
walk(9,11)
assert(g.player.map=="zone:249")
along("down","zone:251")
walk(12,0)
along("up","zone:252")
walk(1,4)
check("Castelia")
assert(g.player.map=="zone:28" and g.player.rail==1 and g.player.x==3 and g.player.y==1)
save()

-- Rail positions use signed lanes. Ask the same collision resolver as walk.
local function railRoute(target)
  local p=g.player
  local origin={}
  for k,v in pairs(p) do origin[k]=v end
  local q,seen={{p.rail,p.x,p.y}},{}
  for i=1,16384 do
    local at=q[i]
    if not at then break end
    origin.rail,origin.x,origin.y=at[1],at[2],at[3]
    for _,dir in ipairs(dirs) do
      local kind,x,y,rail,err=g.field:step(origin,dir[1])
      assert(not err,err)
      if type(kind)=="table" and kind.map==target then
        local keys={dir[1]}
        while at[4] do
          keys[#keys+1]=at[5]
          at=at[4]
        end
        return keys
      end
      if kind=="floor" or kind=="grass" then
        local key=rail.."/"..x.."/"..y
        if not seen[key] then
          q[#q+1]={rail,x,y,at,dir[1]}
          seen[key]=true
        end
      end
    end
  end
  error("no crossing from "..state().." to "..target)
end
local function cross(target)
  local keys=railRoute(target)
  for i=#keys,1,-1 do
    press(keys[i])
    wait()
  end
  check("Crossing")
  assert(g.player.map==target)
end
cross("zone:252")
walk(1,4)
assert(g.player.map=="zone:28")
cross("zone:31")
walk(24,48)
check("Gym search")
assert(g.player.vars[0x40af]==1)
save()
walk(10,63)
assert(g.player.map=="zone:28")
cross("zone:38")
check("Pier")
assert(g.player.vars[0x40d3]==2)
save()
walk(16,1)
check("Pier exit")
assert(g.player.map=="zone:28")
save()
assert(g.player.rail==3 and g.player.y==-4)
cross("zone:31")
assert(g.player.vars[0x40af]==2)
walk(10,35)
check("Guard")
assert(won[552])
assert(g.player.vars[0x40d9]==1)
save()
local actor=g.field:zone("zone:28").actors[10]
local position=(g.player.services.objects["zone:28"] or {})[10] or actor
assert(position.x==28 and position.y==-1 and (position.rail or actor.rail)==4 and position.dir=="up")
walk(6,32)
assert(g.player.map=="zone:56")
walk(7,10)
check("Building")
assert(g.player.vars[0x40d9]==2 and g.player.inventory[188]==1)
walk(7,12)
assert(g.player.map=="zone:31")
save()

local function cityCenter()
  cross("zone:41")
  if not g.player.flags[0x169] then
    walk(7,13)
    talk("up")
    check("Center queue")
    assert(g.player.flags[0x169])
  end
  walk(7,12)
  talk("up")
  for _,mon in ipairs(g.player.party) do assert(mon.hp==mon.maxHp) end
  walk(7,19)
  assert(g.player.map=="zone:28")
  cross("zone:31")
  walk(25,48)
  check("Castelia Gym")
  assert(g.player.map=="zone:29")
  save()
end
local function gymBreak()
  walk(31,48)
  assert(g.player.map=="zone:31")
  walk(10,63)
  cityCenter()
end
local function button(x,y,n)
  walk(x,y)
  check("Switch "..n)
  assert(g.player.vars[0x4000+n]==1)
end
local function solve()
  button(32,29,6)
  button(44,29,7)
  -- A trainer appears in the path on this switch. Re-plan from here.
  walk(38,25)
  button(44,21,4)
  button(32,21,3)
  button(38,17,1)
  button(26,25,5)
  button(20,21,2)
  button(26,17,0)
  save()
end
math.randomseed(624)
walk(10,63)
cityCenter()
button(32,29,6)
button(44,29,7)
assert(fought[196])
gymBreak()
castelia=true
button(32,29,6)
button(44,29,7)
button(38,25,8)
assert(fought[199])
save()
button(44,21,4)
button(26,25,5)
button(20,29,9)
assert(fought[200])
save()
gymBreak()
solve()
assert(fought[198])
gymBreak()
solve()
walk(32,5)
local recovery=g.player.returnPoint
talk("up")
check("Third Gym challenge")
assert(g.battle.opponent.id==22)
if g.battle.result=="lose" then
  assert(g.player.returnPoint==recovery)
  if recovery==nil then
    -- Older saves without a registered Center return home.
    assert(g.player.map=="home")
    walk(5,10)
    assert(g.player.map=="town")
    walk(789,735)
    check("Back to Route 1")
    assert(g.player.map=="route")
    walk(790,671)
    assert(g.player.map=="zone:397")
    walk(768,647)
    walk(1,5)
    assert(g.player.map=="zone:319")
    walk(786,607)
    assert(g.player.map=="zone:6")
    walk(750,575)
  else
    local p=g.player
    assert(recovery==5 and p.map=="zone:41" and p.x==7 and p.y==12 and p.dir=="down",state())
    for _,mon in ipairs(p.party) do assert(mon.hp==mon.maxHp) end
    -- Backtrack via the forest deck. The ledge on the pursuit path is one-way.
    walk(7,19)
    cross("zone:252")
    walk(9,11)
    along("down","zone:251")
    walk(1,5)
    assert(g.player.map=="zone:250",state())
    walk(16,30)
    assert(g.player.map=="zone:155",state())
    walk(72,47)
    walk(72,56)
    walk(72,71)
    walk(86,73)
    assert(g.player.map=="zone:154",state())
    walk(608,590)
    assert(g.player.map=="zone:16",state())
    walk(671,599)
    assert(g.player.map=="zone:27")
    walk(15,5)
  end
  check("Back to Route 3")
  assert(g.player.map=="zone:321")
  save()
  castelia=false
  trainRoute3(41)
  walk(607,590)
  assert(g.player.map=="zone:154")
  walk(584,588)
  assert(g.player.map=="zone:155")
  walk(73,71)
  walk(60,73)
  walk(46,74)
  walk(22,53)
  walk(25,50)
  walk(25,43)
  walk(37,43)
  walk(37,41)
  walk(43,33)
  walk(63,35)
  press("right")
  wait()
  assert(g.player.x==65)
  walk(72,23)
  assert(g.player.map=="zone:250")
  walk(20,25)
  assert(g.player.map=="zone:251")
  walk(12,0)
  along("up","zone:252")
  walk(1,4)
  cityCenter()
  -- Keep the rematch reproducible regardless of how many wild encounters occurred.
  math.randomseed(624)
  castelia=true
  solve()
  walk(32,5)
  talk("up")
end
castelia=false
check("Third badge")
assert(won[22],state())
save()
assert(g.player.badges[3] and g.player.inventory[403]==1)
walk(31,48)
check("Third Gym exit")
assert(g.player.map=="zone:31" and g.player.vars[0x40af]==5)
save()
print("PASS "..cart.soundProfile.name.." early progression")
middle()
