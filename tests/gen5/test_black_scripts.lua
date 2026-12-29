local T=require("tests.harness").suite("Black field scripts")
local Story=require("src.core.game5.Story")
local Script=require("src.core.game5.script.Script")
local Opening=require("src.core.game5.script.Opening")
local Commands=require("src.core.game5.script.Commands")
local Scenes=require("src.core.game5.Scenes")
local function words(...)
  local out={}
  for i=1,select("#",...) do
    local n=select(i,...)
    out[i]=string.char(n%256,math.floor(n/256)%256)
  end
  return table.concat(out)
end
local function host()
  local g={time=0,player={stage=5,flags={},vars={},party={{id=495}},starter=495,
    map="route",name="A",x=788,y=678,dir="up",townMap=true},events={},field={},audio={}}
  function g.field:clearAnimation() end
  function g.audio:effect() end
  function g.audio:effectPlaying() return false end
  function g.audio:fadeMusic() end
  function g:music(id) self.song=id end
  function g.audio:fanfare() end
  function g.audio:fanfarePlaying() return false end
  function g:say(text)
    self.events[#self.events+1]=text
    self.mode="dialogue"
    coroutine.yield()
  end
  function g:ask(text) self.mode="confirm" return coroutine.yield() end
  function g:resume(answer)
    local ok,err=coroutine.resume(self.script,answer)
    assert(ok,err)
    if coroutine.status(self.script)=="dead" then self.script=nil end
  end
  function g:event(fn,...)
    assert(not self.script)
    local args={...}
    self.script=coroutine.create(function() fn(self,unpack(args)) end)
    self:resume()
  end
  function g:place(target)
    local p=self.player
    p.map,p.x,p.y,p.dir=target.map,target.x,target.y,target.dir
  end
  function g:finish(answer)
    for _=1,320 do
      if not self.script then return end
      if Scenes.active(self.mode) then Scenes.update(self,1/60,true)
      else self:resume(answer) end
    end
    error("event did not complete")
  end
  return g
end

local function fixture(body)
  local g=host()
  g.cart={member=function() return words(2,0,0xfd13)..body end}
  function g.field:mapName(id) return "zone:"..id end
  function g.field:zone() return {id=7,script=14,text=22} end
  function g:fight(kind,options)
    T.eq(kind,"trainer","trainer command")
    T.eq(options.trainerId,42,"battle argument")
    self.mode="battle"
    return coroutine.yield()
  end
  return g
end

-- Resume a yielded battle, rewind a failed script, and exercise the limits
-- independently of cartridge availability. No profiles are opened or saved.
local g=fixture(words(0x23,3,0x10,3,8,1,0x11,1,0x1f)..string.char(255)..words(4,0,
  0x24,3,4,24,0,0x85,42,0,0,0x8d,0x4000,0xc2,9,10,11,0,2,0x23,4,5))
local function start(g)
  g:event(function(self)
    local ok,err=Script.run(self,self.field:zone(),1)
    self.scriptError=err
  end)
end
start(g)
T.eq(g.mode,"battle",g.scriptError or "stop at the battle")
T.check(g.player.flags[4] and not g.player.flags[3],"flag test, call and return in order")
T.eq(g.player.vars[0x4000],nil,"pending result never committed")
if g.script then g:resume("win") end
T.eq(g.player.vars[0x4000],1,"battle outcome")
T.eq(g.player.map,"route","wait for warp fade")
g:finish()
T.eq(g.player.map,"zone:9","warp destination")
T.eq(g.player.y,11,"warp coordinates")
for _,case in ipairs({
  {words(0x23,9,0xeeee),"#14 entry 1 +0xA cmd 0xEEEE"},
  {words(0x28,0x4001),"binary range"},
  {words(0x1e,-6,-1),"instruction limit"},
  {words(4,-6,-1),"call depth"},
  {words(0x1e,-9,-1),"invalid script destination"},
  {words(0x0a,0x8000),"stack underflow"},
}) do
  local bad=fixture(case[1])
  start(bad)
  T.check(bad.scriptError and bad.scriptError:find(case[2],1,true),bad.scriptError or case[2])
  T.eq(bad.player.flags[9],nil,"failed event rolled back")
end

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field=require("src.core.game5.Field").new(cart)
  local text=require("src.core.game5.Text").new(cart)
  local function session()
    local game=host()
    game.cart,game.field=cart,field
    game.lines={}
    game.text={get=function(_,bank,id,story)
      game.lines[#game.lines+1]=bank.."."..id
      return text:get(bank,id,story)
    end}
    game.battle={name=function(_,id) return text:get(70,id,false) end}
    function game.battle:heal(p) self.healed=true end
    Opening.sync(game.player)
    return game
  end
  local visited={}
  local original={}
  for op,fn in pairs(Commands) do
    original[op]=fn
    Commands[op]=function(s)
      visited[op]=true
      return fn(s)
    end
  end
  for _,answer in ipairs({true,false}) do
    local game=session()
    game.player.map="town"
    game:event(Story.talk,"local",774,749)
    T.eq(game.mode,"confirm",game.scriptError or "cartridge prompt")
    game:finish(answer)
    T.eq(table.concat(game.lines,","),answer and "428.25,428.26" or "428.25,428.27","branch by choice")
  end
  local declined=session()
  Story.step(declined)
  declined:finish(false)
  T.eq(declined.scriptError,nil,"declined event")
  T.eq(declined.player.vars[0x407c],1,"declining leaves objective open")
  T.eq(declined.player.y,679,"movement backs away")
  T.eq(table.concat(declined.lines,","),"349.16,349.17","decline dialogue")
  for i=1,6 do
    local game=session()
    local p=game.player
    p.x=787+i
    local count=(i-1)%3+1
    for j=2,count do p.party[j]={id=504} end
    T.check(Story.step(game),"trigger before encounter")
    T.eq(p.vars[0x407c],1,"pending objective")
    game:finish(true)
    T.eq(game.scriptError,nil,"Route 1 event")
    T.eq(p.vars[0x407c],2,"completion")
    T.check(p.flags[0x203],"friends depart")
    local expected=({"349.20","349.19","349.18"})[count]
    T.check(table.concat(game.lines,","):find("349.16,"..expected..",349.21,349.23,349.24,192.0,192.1,192.2,192.3,192.4,349.25",1,true),
      "party branch and call order: "..table.concat(game.lines,","))
    Opening.sync(p)
    p.y=678
    T.check(not Story.step(game),"no replay on return")
    if i==1 then
      game:event(Story.warp,{map="zone:397",x=790,y=671,dir="up",seamless=true})
      game:finish()
      T.eq(p.map,"zone:397","next zone")
      T.eq(game.scriptError,nil,"zone initialization")
      p.x,p.y,p.dir=796,659,"up"
      game:event(Story.talk,"actor",796,658)
      game:finish()
      T.eq(game.scriptError,nil,"scripted entrance")
      T.eq(p.map,"zone:398","entered Center")
      T.check(p.flags[520] and p.vars[0x407a]==1,"professor cleared exterior landing")
      T.eq(p.vars[0x407b],1,"heal required")
      T.check(not field:objectAt(p,7,18),"interior landing clear after choreography")
      if p.vars[0x407b]==1 then
        T.eq(p.x,7,"lined up with counter")
        T.eq(p.y,12,"in front of counter")
        for _,answer in ipairs({false,true}) do
          game:event(Story.talk,"wall",7,11)
          game:finish(answer)
          T.eq(game.scriptError,nil,"counter interaction")
          T.eq(p.vars[0x407b],answer and 3 or 1,"heal gates continuation")
        end
        T.check(game.battle.healed and p.flags[511],"healed and interior actor hidden")
        local exit=field:warp(p,397,0)
        T.check(exit and exit.x==796 and exit.y==658,"unblocked return warp")
        if exit then
          game:event(Story.warp,exit)
          game:finish()
          T.eq(game.scriptError,nil,"return to town")
          T.eq(p.vars[0x407a],2,"arrival script runs once")
          function game:fight(kind,options)
            T.eq(options.trainerId,64,"plaza opponent read from script")
            T.eq(p.vars[0x407a],2,"plaza remains pending during battle")
            self.mode="battle"
            return coroutine.yield()
          end
          p.x,p.y,p.dir=792,657,"left"
          T.check(Story.step(game),"plaza trigger")
          game:finish("win")
          T.eq(game.scriptError,nil,"plaza script")
          T.eq(p.vars[0x407a],3,"win completes plaza")
          T.check(p.flags[0x20b] and not p.flags[0x27e],"crowd removed after battle")
          p.map,p.x,p.y,p.dir="zone:319",754,648,"left"
          T.check(Story.step(game),"second call trigger")
          game:finish()
          T.eq(game.scriptError,nil,"second call")
          T.check(p.runningShoes and p.vars[0x407d]==1,"shoes and stage after call")
          function game:fight(kind,options)
            T.eq(options.trainerId,498,"starter-specific rival team")
            return "win"
          end
          p.x,p.y,p.dir=786,613,"up"
          T.check(Story.step(game),"rival trigger")
          game:finish()
          T.eq(game.scriptError,nil,"rival event")
          T.eq(p.vars[0x407d],2,"rival defeated")
        end
      end
    end
  end
  local n,total=0,0
  for op,fn in pairs(original) do
    Commands[op]=fn
    total=total+1
    if visited[op] then n=n+1 end
  end
  print(("Player event command IDs exercised: %d / %d handlers"):format(n,total))
end
T.finish()
