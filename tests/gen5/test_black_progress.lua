-- Earn a fresh Route 1 catch or reuse an isolated Black smoke checkpoint.
-- A copy is used in memory. All travel uses clock ticks and key presses.
-- BLACK_ROM=<IRBO> luajit tests/gen5/test_black_progress.lua
local checkpoint,rom=os.getenv("BLACK_CHECKPOINT"),os.getenv("BLACK_ROM")
if not rom then return end
love=require("tests.love_stub")
love.audio=nil
local function read(path)
  local f=assert(io.open(path,"rb"))
  local bytes=assert(f:read("*a"))
  f:close()
  return bytes
end
assert(require("src.core.SaveData").persistenceFs()==love.filesystem)
local cart=require("src.import.gen5.Cart").open(read(rom))
local Game5=require("src.core.Game5")
require("src.core.GameVersion").set("black")
if checkpoint then
  love.filesystem.write("saves/black/slot1.lua",read(checkpoint))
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
  g:keypressed(k)
  g:keyreleased(k)
  tick()
end
local fought={}
local defend,training=false,false
local function wait()
  -- Long scripted walks and battles must complete through the game clock.
  for _=1,24000 do
    local mode=g.mode
    if mode=="field" and not g.motion and not g.script then return end
    if mode=="dialogue" then press("z")
    elseif mode=="confirm" then press(g.cursor==1 and "z" or "up")
    elseif mode=="battle" then
      local b=g.battle
      if b.opponent then fought[b.opponent.id]=true end
      if b.mode=="message" and b.duration>0 then tick()
      elseif b.mode=="commands" and not training and b.kind=="wild" and b.cursor~=4 then press("down")
      elseif b.mode=="learn" then press("x")
      elseif b.mode=="moves" then
        local slot=1
        for i,m in ipairs(b.hero.moves) do
          if m.pp>0 and (b:move(m.id).power==0)==defend then slot=i break end
        end
        press(b.cursor==slot and "z" or "right")
      else press("z") end
    else tick() end
  end
  error("busy "..state())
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
  local q,seen={{p.x,p.y}},{[65536*p.y+p.x]=true}
  for i=1,16384 do
    local current=q[i]
    if not current then break end
    for _,d in ipairs(dirs) do
      local x,y=current[1]+d[2],current[2]+d[3]
      local key=y*65536+x
      if not seen[key] then
        seen[key]=true
        local tile=g.field:tile(p,x,y)
        local entry={x,y,current,d[1]}
        if x==tx and y==ty then
          local steps={}
          while entry[3] do
            steps[#steps+1]=entry[4]
            entry=entry[3]
          end
          return steps
        end
        if tile=="floor" or tile=="grass" then q[#q+1]=entry end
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
press("z")
press("z")
for _=1,150 do tick() end
assert(g.mode=="titlesave" and g.continue and not g.recovered,state())
press("z")
wait()
check("Continue")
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
walk(780,620)
trainer(85)
walk(786,613)
check("Rival")
assert(g.battle.result=="win" and g.battle.opponent.id==498)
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
assert(g.battle.result=="win" and g.battle.opponent.id==287)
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
assert(g.battle.result=="win" and g.battle.opponent.id==11,state())
save()
assert(g.player.badges[1] and g.player.inventory[410]==1)
walk(12,43)
check("Gym exit")
assert(g.player.map=="zone:10")
save()
assert(g.player.vars[0x4094]==1 and g.player.inventory[420]==1)
assert(g.player.flags[541] and g.player.services.objects["zone:9"][2].x==5)

local function awaitMode(mode)
  for _=1,240 do
    if g.mode==mode then return end
    tick()
  end
  error("expected "..mode.." in "..state())
end
local function teach(item,move,slot)
  press("escape")
  awaitMode("menu")
  for _=1,5 do
    if g.menu.choice==2 then break end
    press("down")
  end
  assert(g.menu.choice==2)
  press("z")
  awaitMode("bag")
  for _=1,#g.items do
    if g.items[g.cursor]==item then break end
    press("down")
  end
  assert(g.items[g.cursor]==item)
  press("z")
  if g.bagDetail then press("z") end
  awaitMode("party")
  press("z")
  awaitMode("services")
  for _=2,slot do press("down") end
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
g:reset()
print("PASS Black early progression")
