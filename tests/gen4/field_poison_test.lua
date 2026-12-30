-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/field_poison_test.lua
-- Poison on the way, and the battles of someone who travels with a trainer.
local T=require("tests.harness").suite("HeartGold poison on the way")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Actors=require("src.core.game4.Actors")
local Battle=require("src.core.game4.battle.Battle")
local Game4=require("src.core.Game4")
local Poison=require("src.core.game4.field.Poison")
local Roster=require("src.core.game4.battle.Roster")
local check,eq=T.check,T.eq

local text
local function start(statuses)
  local p=goldenrod(Actors.male,155)
  Roster.prepare(cart,p)
  for i,status in ipairs(statuses) do
    if i>1 then p.party[i]={species=16,level=5,moves={33},pp={},hp=20,maxHp=20} end
  end
  local r=Run.new(cart,p,{onMessage=function(_,bank,id,said) if bank==40 then text[#text+1]=id..said end end})
  Roster.prepare(cart,p)
  for i,status in ipairs(statuses) do p.party[i].status=status or nil end
  text={}
  -- Two free tiles to and fro in the Pokémon Center.
  function r.go4(n)
    for i=1,n do assert(r:press(i%2==1 and "down" or "up"),"a step") end
  end
  p.map,p.x,p.z,p.y=185,8,14,nil
  r:load(p)
  return r,p.party
end

-- Every fourth step takes 1 HP, from everyone who is poisoned.
do
  local r,party=start({"poison",false,"toxic","burn","poison"})
  party[5].egg=true
  local hp={}
  for i,mon in ipairs(party) do hp[i]=mon.hp end
  r.sounds={}
  r.go4(3)
  eq(party[1].hp,hp[1],"three steps do nothing")
  check(not r.sounds[1551],"and make no sound")
  r.go4(1)
  eq(party[1].hp,hp[1]-1,"the fourth hurts")
  eq(r.p.hp,party[1].hp,"the starter's own HP follow")
  eq(party[2].hp,hp[2],"but nobody healthy")
  eq(party[3].hp,hp[3]-1,"bad poison is no worse")
  eq(party[4].hp,hp[4],"a burn doesn't hurt")
  eq(party[5].hp,hp[5],"nor does an Egg suffer")
  check(r.sounds[1551] and r.game.poisonAt,"The picture shakes")
  r.go4(3)
  party[5].egg=nil
  check(r:continue(),"Continue keeps the count of steps")
  r.go4(1)
  eq(r.p.party[1].hp,hp[1]-2,"which goes on after it")
  eq(#text,0,"without a word")
  -- Saves from before had no count, and a mod can write anything.
  r.p.poisonSteps="x"
  r.go4(4)
  eq(r.p.party[1].hp,hp[1]-3,"A broken count starts again")
end

-- The last HP stays, and the poison goes. The Pokémon don't forget it.
do
  local r,party=start({"poison","poison","poison"})
  party[2].hp,party[3].hp=2,1
  party[1].friendship,party[2].friendship,party[3].friendship=120,220,3
  local mood=party[2].mood or 0
  r.go4(4)
  eq(party[2].hp,1,"nobody faints")
  eq(party[2].status,nil,"the poison is gone")
  eq(party[3].hp,1,"also for one at 1 HP already")
  eq(party[3].status,nil,"which gets over it too")
  eq(party[1].status,"poison","the others stay poisoned")
  eq(party[1].friendship,120,"and don't mind")
  eq(party[2].friendship,210,"ten points less from 200 on")
  eq(party[3].friendship,0,"five below that, down to nothing")
  eq(party[2].mood,mood-50,"and in a bad mood")
  eq(#text,2,"a message for each")
  check(text[1] and text[1]:find("^53") and text[1]:find("PIDGEY"),"with its name")
  local hp=party[2].hp
  r.go4(4)
  eq(party[2].hp,hp,"No more harm")
end

-- How far the picture is torn, update by update.
do
  local r=start({"poison"})
  local g=r.game
  local moved={}
  local old=love
  local none=function() end
  local canvas=function() return {getDimensions=function() return 512,384 end,getWidth=function() return 512 end,setFilter=none} end
  love={graphics=setmetatable({newCanvas=canvas,newQuad=function(_,y,_,h) return {y=y,h=h} end,
    draw=function(_,quad,x,y) if type(quad)=="table" then moved[#moved+1]={x,y,quad.h} end end},
    {__index=function() return none end})}
  g.canvas=canvas()
  g.poisonAt=10
  local far={}
  for tick=0,8 do
    moved={}
    g.time=10+(tick+0.5)/30
    Poison.draw(g)
    far[#far+1]=moved[1] and moved[1][1]/2 or 0
    if moved[1] then
      check(moved[2][1]==-moved[1][1] and moved[2][2]==20 and moved[1][3]==20,"bands of ten lines, each the other way")
    end
  end
  love=old
  eq(table.concat(far," "),"0 1 2 3 2 1 0 0 0","there and back in seven updates")
  eq(g.poisonAt,nil,"and then it is over")
end

-- Someone who travels with the player heals the party after a battle.
do
  local result,at
  local function fake(done)
    return {trainer={battleMusic=1117},start=function() at.hp=3;done(result) end}
  end
  local trainer,wild,tutorial=Battle.trainer,Battle.new,Battle.tutorial
  Battle.trainer=function(_,_,_,done) return fake(done) end
  Battle.new=function(_,_,_,_,done) return fake(done) end
  Battle.tutorial=function(_,_,done) return fake(done) end
  local function hp(how,ended,company)
    local r=start({"poison"})
    at,result=r.p.party[1],ended
    r.p.flags["2401"]=company or nil
    r.game.capture=function(_,_,_,_,after) after("caught") end
    if how=="wild" then Game4.startBattle(r.game,16,3,function() end)
    else Game4.challenge(r.game,how,10,function() end) end
    return at.hp==at.maxHp and at.status==nil and "healed" or at.hp
  end
  eq(hp("trainer","won",true),"healed","after a trainer")
  eq(hp("trainer","won"),3,"but not for someone alone")
  eq(hp("trainer","lost",true),3,"nor after a loss")
  eq(hp("wild","won",true),"healed","after a wild Pokémon")
  eq(hp("wild","fled",true),"healed","or a flight")
  eq(hp("wild","won"),3,"alone it stays hurt")
  eq(hp("wild","lost",true),3,"and after a loss")
  Battle.trainer,Battle.new,Battle.tutorial=trainer,wild,tutorial
  local r=start({false})
  r.p.flags["2401"]=true
  r.game:whiteOut()
  eq(r.p.flags["2401"],nil,"A blackout parts them")
end
T.finish()
