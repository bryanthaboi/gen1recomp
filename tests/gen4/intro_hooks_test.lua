-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/intro_hooks_test.lua
-- The openings in the game itself: a battle starts with the right one and the
-- right song, and the field comes back out of black before anything goes on.
local T=require("tests.harness").suite("HeartGold battles begin and end")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Actors=require("src.core.game4.Actors")
local Battle=require("src.core.game4.battle.Battle")
local Game4=require("src.core.Game4")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local Theme=require("src.core.game4.battle.Theme")
local Trainer=require("src.core.game4.battle.Trainer")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq
local date=os.date
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.hour=12 end
  return now
end

local p=goldenrod(Actors.male,155)
Roster.prepare(cart,p)
p.party[2]={species=16,level=5,moves={33},pp={},hp=20,maxHp=20}
Roster.prepare(cart,p)
local r=Run.new(cart,p,{})
p.map,p.x,p.z,p.y=33,665,404,nil
r:load(p)
local game=r.game
local songs={}
game.audio.play=function(_,song) songs[#songs+1]=song end

-- The first trainer of a class, or of a double battle.
local function find(class,double)
  for id=1,736 do
    local ok,t=pcall(Trainer.load,cart,p,id)
    if ok and (not class or t.class==class) and (t.double or false)==(double or false)
      and (not double or #t.party>1) then return id,t end
  end
end
local function open(id)
  songs={}
  game.fade=nil
  Game4.challenge(game,"trainer",id,function() end)
  local battle,n=game.battle,0
  check(battle.transition,"it opens with something")
  while battle.transition and n<300 do battle:update(1/30);n=n+1 end
  return n,songs[1],battle
end
local id,who=find(66)
local n,song=open(id)
eq(n,124,"Falkner's own")
eq(song,Theme.here(p,who.battleMusic),"with his song")
id=find(nil,true)
local battle
n,song,battle=open(id)
check(battle.double,"two on each side")
eq(n,45,"have theirs")
eq(song,Theme.here(p,1117),"and the song of any trainer")

-- The way back takes as long as the fade of the first arrival.
for _,row in ipairs {{"won",true},{"lost",false},{"lost",true,true}} do
  game.battle,game.fade=nil,nil
  Game4.challenge(game,"trainer",find(66),function() end,nil,row[3])
  game.battle.onEnd(row[1])
  eq(game.battle,nil,"the battle is gone")
  eq(game.fade~=nil,row[2],"trainer, "..row[1]..(row[3] and ", and it goes on" or ""))
end
for _,row in ipairs {{"won",true},{"fled",true},{"lost",false}} do
  game.battle,game.fade=nil,nil
  Game4.startBattle(game,16,3,function() end)
  check(game.battle.transition,"a wild one has a wipe")
  game.battle.onEnd(row[1])
  eq(game.fade~=nil,row[2],"wild, "..row[1])
end
T.finish()
