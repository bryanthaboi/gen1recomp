-- The Sudowoodo on Route 36, with the real maps, scripts and battles:
--   HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/static_battle_test.lua
local T=require("tests.harness").suite("HeartGold scripted battles")
local path=os.getenv("HEARTGOLD_ROM")
if not path then return T.finish() end
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={},math={random=math.random}}
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local save=require("tests.gen4.support.route33_save")
local check,eq=T.check,T.eq

local TREE,GIRL=4,5
local BOTTLE,POTS,ORAN,PECHA,HM06=477,470,155,151,425
-- South is the way from Goldenrod, east the way from Violet.
local sides={
  south={x=415,z=247,dir="up",after={415,248},center=185,spawn=6},
  east={x=416,z=246,dir="left",after={416,246},center=158,spawn=3},
}
local strong={species=157,level=80,moves={53},isStarter=true}
local weak={species=161,level=5,moves={45},isStarter=true}
local bomb={species=101,level=80,moves={153},isStarter=true}

-- An older save, taken on to where Whitney is beaten and the SquirtBottle is
-- in the Bag. Nothing in it knows about scripted battles.
local function start(side,mon,sprite)
  local p=save(sprite or 0,155)
  for _,id in ipairs({0x77,0x7B,0x7F,0x19F,0x1A9,0x1AA,0x1D5,0x1AC,0x1D0}) do p.flags[tostring(id)]=true end
  p.flags[tostring(0x1CF)],p.flags[tostring(0x1C2)]=false,false
  p.badges,p.badgeSet=3,{["0"]=true,["1"]=true,["2"]=true}
  p.party={{species=mon.species,level=mon.level,moves={unpack(mon.moves)},isStarter=true}}
  p.inventory[tostring(BOTTLE)],p.inventory["1"]=1,1
  p.map,p.x,p.z,p.dir,p.spawn=40,side.x,side.z,side.dir,side.spawn
  return Run.new(cart,p)
end

-- Plays battles with the keys a player has. how is "fight", "ball" or "run".
local function fight(r,how)
  local update,game=r.ev.update,r.game
  local fought=0
  -- The Pokédex waits for its own frames.
  r.menu=function(_,menu) menu:keypressed("z");menu:update(0.5) end
  function r.ev.update(ev,dt)
    local battle=game.battle
    if not battle then return update(ev,dt) end
    fought=fought+1
    for _=1,20000 do
      if game.battle~=battle or game.menu then return end
      if battle.phase=="choose" and battle.menu=="command" and how~="fight" then
        if how=="ball" then battle:useItem(1) else battle:keypressed("x");battle:keypressed("z") end
      else battle:keypressed("z") end
      if game.battle==battle then battle:update(0.1) end
    end
    error("The battle didn't end")
  end
  r:talk()
  r.ev.update=nil
  return fought>0
end

local function saved(r,label) check(r:continue(),"Continue "..label) end

local function rewards(r,label,n)
  T.same({r:count(POTS),r:count(ORAN),r:count(PECHA)},{n,3*n,3*n},label..": the girl's gifts")
  eq(r:count(BOTTLE),1,label..": the SquirtBottle is kept")
end

local function gone(r,label,caught)
  check(not r:shown(TREE) and not r:shown(GIRL),label..": the tree and the girl are gone")
  check(r:flag(0x1C2) and r:flag(0x169)==caught and not r:flag(0xA4),label..": flags")
  check(r:reaches(40,415,247) and r:reaches(40,416,246),label..": the road is open")
end

for name,side in pairs(sides) do
  for _,case in ipairs({{"won",strong,"fight"},{"caught",strong,"ball"},{"fled",strong,"run"}}) do
    local label=name.." "..case[1]
    local r=start(side,case[2])
    check(r:shown(TREE) and not (r:reaches(40,415,247) and r:reaches(40,416,246)),label..": the tree is in the way")
    saved(r,label..", before")
    check(fight(r,case[3]),label..": a battle")
    gone(r,label,case[1]=="caught")
    rewards(r,label,1)
    check(r:at(40,unpack(side.after)),label..": the player stays")
    T.same({r.blackouts,r.p.money},{0,6000},label..": nothing is lost")
    local mon=r.p.party[2]
    if case[1]=="caught" then
      T.same({#r.p.party,mon.species,mon.level,mon.nickname},{2,185,20,"Silver"},label..": the Sudowoodo")
    else eq(#r.p.party,1,label..": no new partner") end
    saved(r,label..", after")
    gone(r,label..", continued",case[1]=="caught")
    r:load(r.p) -- another visit
    gone(r,label..", back again",case[1]=="caught")
  end

  for _,case in ipairs({{"lost",weak},{"draw",bomb}}) do
    local label=name.." "..case[1]
    local r=start(side,case[2])
    check(fight(r,"fight"),label..": a battle")
    eq(r.blackouts,1,label..": one blackout")
    eq(r.p.money,6000-case[2].level*4*9,label..": paid for once")
    check(r:at(side.center,8,13) and r.p.party[1].hp>0,label..": the last Center")
    check(not r:flag(0x1C2) and not r:flag(0xA4),label..": flags")
    rewards(r,label,0)
    saved(r,label)
    -- Go back with something stronger.
    local p=r.p
    p.party={{species=157,level=80,moves={53},isStarter=true}}
    p.map,p.x,p.z,p.dir=40,side.x,side.z,side.dir
    r:load(p)
    check(r:shown(TREE) and r:shown(GIRL),label..": the tree still stands")
    check(fight(r,"fight"),label..": another try")
    gone(r,label..", second try",false)
    rewards(r,label..", second try",1)
  end
end

-- What a script can ask afterwards. 221 means "neither won nor caught".
do
  local Commands=require("src.core.game4.field.Commands")
  local StaticBattle=require("src.core.game4.field.StaticBattle")
  local r=start(sides.south,strong)
  local s=require("src.core.game4.field.Script").new(r.game)
  local function ask(op,...) Commands.run(s,op,0,0x8000,...);return s:get(0x8000) end
  for _,case in ipairs({{"won",1,1,0},{"lost",2,0,1},{"caught",4,1,0},{"fled",5,1,1}}) do
    local answer
    r.game.startBattle=function(_,_,_,after) after(case[1]) end
    local thread=coroutine.wrap(function() Commands.run(s,589,0,185,20,0) end)
    local kind,species,level=thread()
    StaticBattle.start(r.game,species,level,function(v) answer=v end)
    thread(answer)
    T.same({kind,ask(683),ask(220),ask(221,0),ask(221,1)},{"wild",case[2],case[3],case[4],case[4]},"answers after "..case[1])
  end
end

-- Without the bottle, or with No, nothing happens.
do
  local r=start(sides.south,strong)
  r.refuse["40:1"]=true
  check(not fight(r,"fight") and r:shown(TREE),"No leaves the tree alone")
  r=start(sides.east,strong,97)
  r.p.inventory[tostring(BOTTLE)]=nil
  check(not fight(r,"fight") and r:shown(TREE),"so does having no SquirtBottle")
end

-- The man further east gives HM06 once, whether the tree stands or not.
do
  local r=start(sides.east,strong)
  r:walk(40,426,247,"up")
  eq(r:count(HM06),1,"HM06")
  r:talk("up")
  eq(r:count(HM06),1,"HM06 only once")
end
T.finish()
