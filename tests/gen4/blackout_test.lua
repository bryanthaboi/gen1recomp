-- What the player reads after losing, and what comes before and after it.
local T=require("tests.harness").suite("HeartGold blackout")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Game4=require("src.core.Game4")
local Profile=require("src.core.game4.Profile")
local Run=require("tests.gen4.support.field_run")
local function start(spawn)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33,43},isStarter=true}}
  p.box,p.starter,p.towerCleared,p.spawn={},155,true,spawn
  p.map,p.x,p.z,p.dir=185,8,14,"down"
  p.money=5000
  local r=Run.new(cart,p)
  p.spawn=spawn -- a Pokémon Center has just set it
  r.fades={}
  r.game.audio.fadeMusic=function(_,to,ticks) r.fades[#r.fades+1]=to.."/"..ticks return true end
  return r
end
local frame=1/60
local function pass(screen,frames) for _=1,frames do screen:update(frame) end end

for _,case in ipairs({{nil,"scurried back","at home",63,"40/41"},{4,"scurried to","in a Center",nil,"40/44"}}) do
  local r=start(case[1])
  local g=r.game
  r.p.party[1].hp=0
  g:whiteOut()
  local screen=g.pc
  T.check(screen and screen.words:find("Ethan "..case[2],1,true),"the words of who wakes up "..case[3])
  T.check(not screen.words:find("{",1,true),"without gaps")
  T.eq(r.p.map,185,"nobody has moved yet")
  screen:action("z")
  pass(screen,40)
  T.eq(table.concat(r.fades),"0/20","the music fades first")
  T.eq(screen.dark,1,"on white")
  pass(screen,9)
  T.check(screen.dark<1 and screen.dark>0,"then the words appear")
  screen:action("z")
  pass(screen,8)
  T.eq(screen.dark..screen.shut,"00","a key that comes too early does nothing")
  pass(screen,600)
  T.check(g.pc==screen,"they stay until a key")
  if case[1] then screen:action("x") else screen:pointer(128,96) end
  pass(screen,9)
  T.check(screen.shut>0 and screen.shut<1,"B or a touch turns them black")
  pass(screen,9)
  T.check(not g.pc and (r.p.x~=8 or r.p.z~=14),"and the player wakes up")
  T.check(g.shade and not g.shade.white,"out of the black")
  r:drain()
  T.check(r.messages[case[5]] and not r.messages["40/11"],"to the right words")
  T.check(not g.shade and r.p.party[1].hp~=0,"healed, in the light")
  if case[4] then T.eq(r.p.map,case[4],"at home") end
end

-- The field doesn't flash up between the battle and the words.
do
  local trainer,wild=Battle.trainer,Battle.new
  local function fake(done) return {trainer={battleMusic=1117},start=function() done("lost") end} end
  Battle.trainer=function(_,_,_,done) return fake(done) end
  Battle.new=function(_,_,_,_,done) return fake(done) end
  local r=start(4)
  local songs=0
  r.game.audio.play=function() songs=songs+1 end
  local before=songs
  Game4.startBattle(r.game,16,3)
  T.check(r.game.pc and r.blackouts==1,"a wild Pokémon wins")
  T.eq(songs-before,1,"only the battle had music")
  r:drain()
  local how
  Game4.challenge(r.game,"trainer",10,function(result) how=result end)
  T.check(how=="lost" and not r.game.pc and r.game.shade.white and r.game.shade.out,"after a trainer it stays white for the script")
  T.check(not r.game.fade,"without the usual fade")
  Battle.trainer,Battle.new=trainer,wild
end
T.finish()
