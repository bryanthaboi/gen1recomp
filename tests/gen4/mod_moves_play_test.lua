-- Moves of a mod in a battle, and what is left of them once the mod is off.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto new moves in play test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Cart=require("src.import.gen4.Cart")
local Dialogue=require("src.core.game4.Dialogue")
local DSHost=require("src.mods.DSHost")
local HeartGoldMon=require("src.save_convert.ds.HeartGoldMon")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Runtime=require("src.mods.Runtime")
local SaveCheck=require("src.core.game4.SaveCheck")
local SaveData=require("src.core.SaveData")
local Screens=require("tests.gen4.support.screens")
local Wifi=require("src.core.game4.frontier.Wifi")
require("src.core.GameVersion").set(version)

local MANIFEST="mods/play/manifest.json"
love.filesystem.write("mods/play/main.lua",[[
  local mod=...
  local c=mod.content.moves
  local function add(index,id,base,name,effect)
    c:register(id,{base=base,index=index,name=name,type="NORMAL",power=20,accuracy=100,pp=10,effect=effect})
  end
  add(600,"MOD_KICK","TACKLE","100% Kick")
  add(601,"MOD_SUN","SOLARBEAM","Mod Sun")
  add(602,"MOD_WRAP","WRAP","Mod Wrap")
  add(603,"MOD_SKETCH","SKETCH","Mod Sketch")
  add(604,"MOD_DOOM","DOOM_DESIRE","Mod Doom")
  add(605,"MOD_RAY","TACKLE","Mod Ray",c:get("SOLARBEAM").effect)
]])
local world={canStand=function() return true end,setPlayer=function() end,resetObjects=function() end,restore=function() end}
local function session(on)
  if on then
    love.filesystem.write(MANIFEST,[[{"id":"play","name":"Play","version":"1.0","api":3,"games":["]]..version
      ..[["],"entry":"main.lua"}]])
  else love.filesystem.remove(MANIFEST) end
  local game={version=version,cart=Cart.open(bytes,version),world=world}
  world.cart=game.cart
  DSHost.start(game,version)
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end

-- ------- in a battle
local game=session(true)
local Bout=require("tests.gen4.support.bout")(game.cart)
local function first(id,foe)
  local b=Bout.battle({{moves={id}},foe})
  local ran,lines=pcall(Bout.turn,b)
  return ran and lines or {tostring(lines)},b
end
local rock={primary=5,secondary=5}
T.eq(first(600,rock)[1],"ONE used 100% Kick!","it is announced by its own name")
T.eq(first(600,rock)[2],first(33,rock)[2],"and what it did follows by itself")
T.eq(first(601)[1],first(76)[1],"one that charges says what its base says")
T.eq(first(605)[1],first(76)[1],"also with only the effect")
T.eq(first(602)[2],first(35)[2],"one that binds too")
T.eq((first(604)[1]:gsub("Mod Doom","Doom Desire")),first(353)[1],"and one that strikes later")
local _,b=first(603,{speed=300,moves={33}})
T.eq(b.ally.moves[1].id,33,"one that sketches finds its own place")

-- ------- in the save
local function stored(ids,more)
  local r={species=155,level=12,pid=2,moves=ids,pp={}}
  local mon=Roster.mon(game.cart,r)
  r.hp,r.maxHp,r.experience,r.pp=mon.maxHp,mon.maxHp,mon.experience,{}
  for _,m in ipairs(mon.moves) do r.pp[m.key]=m.maxPP end
  for key,value in pairs(more or {}) do r[key]=value end
  return r
end
local p=Profile.new(0,"Test",version)
Profile.prepare(p)
p.party,p.map,p.x,p.z={stored({33}),stored({600},{egg=true,eggCycles=5})},64,6,6
p.contest={balls=5,elapsed=2,day=2,slot=1,held={stored({600,52})},opponents={},caught=stored({601})}
p.globalTerminal={gts={op=("a"):rep(32),kind="deposit",wanted={species=1,gender=0,min=1,max=100},mon=stored({600,52})}}
p.hallOfFame={total=1,teams={{date="2026-01-02",mons={{species=155,level=12,moves={600,33}}}}}}
local entry=Wifi.pack(game.cart,p,stored({600,52}))
local raw,field,detail=HeartGoldMon.toRaw(game.cart,p,stored({52,600}))
T.check(raw==nil and field=="moves" and detail==600,"a cartridge's save can't have one")
SaveCheck.prepare(game.cart,p)
SaveData.setActiveSlot(version,SaveData.createSlot(version))
T.eq(SaveData.save(p),true,"it saves")
close(game)

game=session(false)
local q,why=Profile.open(world,function(copy) SaveCheck.prepare(game.cart,copy) end,version)
T.check(q,"without the mod it continues: "..tostring(why))
if q then
  T.eq(table.concat(q.party[2].moves," "),"33","an Egg is left with a move")
  T.eq(table.concat(q.contest.held[1].moves," ").."/"..table.concat(q.contest.caught.moves," "),"52/33","during a contest")
  T.eq(table.concat(q.globalTerminal.gts.mon.moves," "),"52","and at the Global Terminal")
  local plain=love
  love=setmetatable(Screens.love(),{__index=plain})
  game.player,game.dialogue=q,Dialogue.new(game.cart)
  local ran,bad=pcall(function()
    local screen=require("src.core.game4.hall.Showcase").new(game,function() end)
    for _=1,40 do screen:update(1/60) screen:draw() end
  end)
  love=plain
  T.check(ran,"the Hall of Fame shows a team that had them: "..tostring(bad))
end
local ran,mon=pcall(Wifi.fighter,game.cart,entry)
T.eq(ran and #mon.moves==1 and mon.moves[1].id,52,"so does a Trainer of the Wi-Fi Battle Tower")
local empty={species=155,moves={}}
require("src.core.game4.MoveList").drop(empty)
T.eq(#empty.moves,0,"and nothing is added where nothing was lost")
close(game)
T.finish("gen4 mod moves in play")
