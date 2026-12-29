-- Entering every Battle Subway platform and the attendant's desk.
local path=os.getenv("BLACK_ROM")
if not path then print("SKIP Black Subway platforms (BLACK_ROM not set)") os.exit(0) end
love=require("tests.love_stub")
local T=require("tests.harness")
local cart=require("src.import.gen5.Cart").open(assert(io.open(path,"rb")):read("*a"))
local Script=require("src.core.game5.script.Script")
local Scenes=require("src.core.game5.Scenes")
local Services=require("src.core.game5.menu.Services")
local Story=require("src.core.game5.Story")
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local battle={data=require("src.core.game5.battle.Data").new(cart)}

local function game()
  local p=require("src.core.game5.Profile").new()
  p.name,p.stage,p.starter="Metro",5,498
  p.flags,p.vars={[0x960]=true},{}
  p.party={battle.data:mon(495,20)}
  local g={player=p,cart=cart,field=field,text=text,battle=battle,time=0,lines={},
    audio={effect=function() end,fanfare=function() end,fanfarePlaying=function() return false end}}
  function g:place(at) p.map,p.x,p.y,p.dir=at.map,at.x,at.y,at.dir end
  function g:say(line) self.lines[#self.lines+1]=line end
  function g:ask() return true end
  function g:music() end
  function g:event(fn,...) fn(self,...) end
  field:clearAnimation()
  return g,p
end
local walks
Scenes.field=function(g,name)
  walks=walks+1
  g.field:animate(g.player,name,0)
  assert(g.field:animate(g.player,name,60),"unfinished walk")
end
Scenes.timed=function(g,_,seconds) g.time=g.time+seconds end
local answers
Services.choose=function(_,_,rows) return table.remove(answers,1),rows end

local function said(g,id)
  local want=text:get(9,id,true):match("^[^\n{]+\n?[^\n{]*"):gsub("%s"," ")
  for _,line in ipairs(g.lines) do if line:gsub("%s"," "):find(want,1,true) then return true end end
  return false
end

for zone=67,73 do
  local g,p=game()
  p.map,p.x,p.y,p.dir="zone:"..zone,12,18,"up"
  local ok,err=Script.enter(g,field:zone(p.map),true)
  T.check(ok,"platform "..zone.." opens: "..tostring(err))
end

-- Stepping beside the attendant starts the same talk as pressing A.
local beside={[14]={12,14},[16]={12,16},[17]={12,16}}
for _,y in ipairs({14,16,17}) do
  local g,p=game()
  walks,answers=0,{2,3}
  p.map,p.x,p.y,p.dir="zone:67",12,y,"up"
  T.check(Story.step(g),"a step onto row "..y.." calls the attendant")
  T.check(said(g,1) and said(g,21) and said(g,13) and said(g,14) and said(g,46),"welcome, both Info pages and farewell from row "..y)
  T.same({p.x,p.y},{beside[y][1]-1,beside[y][2]},"the player steps off the calling tile")
  T.check(walks>=2,"both turn before the talk")
end

local function talk(zone,setup)
  local g,p=game()
  walks,answers=0,{3}
  p.map,p.x,p.y,p.dir="zone:"..zone,11,15,"right"
  local state=require("src.core.game5.activities.MusicalRecords").state(p)
  if setup then setup(state,p) end
  T.check(require("src.core.game5.Services").interact(g,"actor",12,15),"the desk answers on "..zone)
  return g
end
for zone,line in pairs({[67]=1,[69]=2,[71]=3,[73]=100}) do T.check(said(talk(zone),line),"welcome of "..zone) end
for zone,line in pairs({[68]=92,[70]=93,[72]=94}) do
  T.check(said(talk(zone),line),"locked Super train "..zone)
  T.check(said(talk(zone,function(_,p) p.flags[0x960]=nil end),line+5),"Super train "..zone.." before the Hall of Fame")
  T.check(said(talk(zone,function(s) s.best[zone==72 and 71 or zone-1]=21 end),({[68]=5,[70]=7,[72]=9})[zone]),"open Super train "..zone)
end

-- The Gear Station monitor has no Wi-Fi Train records to show.
do
  local g,p=game()
  p.map,p.x,p.y,p.dir="zone:66",4,-3,"up"
  local ok,err=Script.run(g,field:zone(p.map),7)
  T.check(ok,"the monitor answers: "..tostring(err))
  T.eq(g.lines[1],text:get(71,26,true),"Under Construction")
end

-- The Musical counter for friends asks before it declines.
do
  local g,p=game()
  p.map,p.x,p.y,p.dir="zone:77",10,12,"up"
  function g:ask(line) self.asked=line return false end
  require("src.core.game5.Services").visit(g)
  T.check(require("src.core.game5.Services").interact(g,field:tile(p,10,11),10,11),"the counter answers")
  T.check(g.asked and g.asked:find("you and your friends can",1,true),"cartridge question")
end
T.finish("Black Subway platforms")
