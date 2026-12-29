-- The Pokédex diplomas: member 96 entry 0, member 782 entries 9 and 10, overlays 221 and 222.
local T=require("tests.harness")
love=require("tests.love_stub")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black diplomas skipped (set BLACK_ROM)")
  T.finish("Black diplomas")
  return
end
local Script=require("src.core.game5.script.Script")
local Scenes=require("src.core.game5.Scenes")
local Diploma=require("src.core.game5.script.Diploma")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local player=require("src.core.game5.Profile").new()
player.stage,player.starter,player.name=5,498,"Metro"
player.map,player.x,player.y,player.dir="zone:48",11,2,"right"
player.vars,player.flags,player.postgame={},{[681]=true,[682]=true},true -- member 866 entry 2
local g={player=player,cart=cart,time=0,said={},played={},
  field=require("src.core.game5.Field").new(cart),battle=require("src.core.game5.Battle").new(cart),
  text=require("src.core.game5.Text").new(cart)}
g.audio=setmetatable({fanfare=function(_,id) g.played[#g.played+1]=id end,
  fanfarePlaying=function() return g.jingle end},{__index=function() return function() end end})
player.party={g.battle:mon(498,20)}
function g:say(line) self.said[#self.said+1]=line end
function g:music() end
function g:scene() end
Scenes.timed=function(self,_,duration) self.time=self.time+duration end

local function find(map,script)
  player.map=map
  for _,a in pairs(g.field:actors(player)) do if a.script==script then return a end end
end
local function talk(map,script)
  local actor=find(map,script)
  T.check(actor,map.." has someone with script "..script)
  g.said,g.played,player.vars[0x400a]={},{},nil
  local ok,err
  local co=coroutine.create(function() ok,err=Script.run(g,g.field:zone(map),script,actor) end)
  assert(coroutine.resume(co))
  return co,function() return ok,err end
end
local function close(co,result,wait)
  T.check(coroutine.status(co)=="suspended" and g.mode=="diploma","the diploma opens")
  T.check(not Diploma.ready(g),"the diploma fades in")
  g.time=g.time+wait/60
  T.check(Diploma.ready(g),"the diploma can be closed")
  assert(coroutine.resume(co))
  local ok,err=result()
  T.check(ok,err)
  T.check(coroutine.status(co)=="dead" and not g.diploma,"the diploma closes")
end

local co,result=talk("zone:48",1)
T.check(coroutine.status(co)=="dead" and #g.said>0,"nothing to award yet")
T.check(not find("bedroom",10) and not find("bedroom",11),"no diploma at home yet")

for i=494,649 do player.caught[tostring(i)]=true end
co,result=talk("zone:48",1)
T.eq(g.played[1],0x524,"the award jingle")
g.jingle=true
g.time=g.time+1
T.check(not Diploma.ready(g),"the diploma waits for its jingle")
g.jingle=false
g.time=g.time-1
close(co,result,32)
T.check(find("bedroom",10) and not find("bedroom",11),"the Unova diploma hangs at home")

for i=1,493 do player.caught[tostring(i)]=true end
player.nationalDex=true
co,result=talk("zone:48",1)
T.eq(g.diploma and g.diploma.kind,1,"the National diploma")
close(co,result,32)
for kind,script in pairs({[0]=10,[1]=11}) do
  co,result=talk("bedroom",script)
  T.check(g.diploma and g.diploma.kind==kind and not g.diploma.fresh,"diploma "..kind.." at home")
  T.eq(#g.played,0,"no jingle at home")
  close(co,result,8)
end
T.finish("Black diplomas")
