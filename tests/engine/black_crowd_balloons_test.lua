-- The small balloons of a crowd, as in Accumula Town (issue 3283).
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("Black crowd balloons")
local Commands=require("src.core.game5.script.Commands")
local Bubbles=require("src.core.game5.field.Bubbles")
local lines={[9]="I would like to talk.",[10]="Huh?",[11]="What could it be?",[12]="Over.{be01:0}"}
-- 3c text 9, move, wait for it, pause, two balloons, button, close both
local words={0x64,1,0,0,0x65,3,10,0x3a,10,20,10,1,0x3a,11,28,23,2,0x4b,0x3b,1,0x3b,2,2}
local function game(text)
  local g={time=0,player={x=5,y=5},font={width=function(_,s) return #s*6 end},printed=false}
  g.field={actors=function() return {{id=8,x=5,y=3}} end}
  g.text={get=function(_,_,id) return lines[id] end}
  function g:say(s,stay,open)
    self.said,self.stay=s,stay
    self.mode,self.page="dialogue",{s}
    if open then coroutine.yield("button") self.balloon,self.balloonTop=self.speaker,self.textTop end
  end
  function g:printing() return not self.printed end
  local args={0x400,text,8,5,0}
  local s={g=g,pc=0,bank=1,slots={},r={size=#words*2,u16=function(at) return words[at/2+1] end}}
  function s:word() return table.remove(args,1) end
  s.value=s.word
  return g,s,function(...) args={...} end
end
local g,s,args=game(9)
local co=coroutine.create(function() Commands[0x3c](s) return "on" end)
coroutine.resume(co)
T.check(g.stay and g.attended,"the text waits without a button")
T.eq(coroutine.status(co),"suspended","while it prints")
g.printed=true
T.eq(select(2,coroutine.resume(co)),"on","then the script goes on")
T.eq(g.balloon,"#8R","the balloon stays")
args(10,20,10,1) Commands[0x3a](s)
args(11,28,23,2) Commands[0x3a](s)
local a,b=g.field.bubbles[1],g.field.bubbles[2]
T.eq(table.concat({a.x,a.y,a.w,a.h},","),"160,80,32,16","a line has its own size")
T.eq(table.concat({b.x,b.y,b.w,b.h},","),"144,32,104,16","and is kept on the screen")
T.eq(g.page[1],"I would like to talk.","over the speaker's text")
T.eq(table.concat({Bubbles.scale(a,0),Bubbles.scale(a,3/60),Bubbles.scale(a,1)}," "),"0 0.5 1","opens in quarters")
co=coroutine.create(function() Commands[0x4b](s) return "on" end)
coroutine.resume(co)
T.check(g.mode=="dialogue" and not g.attended,"now a button closes it")
coroutine.resume(co)
T.eq(g.mode,"closeText","the balloon closes")
g.time=1
args(1) Commands[0x3b](s)
T.eq(Bubbles.scale(a,2),0,"one balloon closes")
T.eq(Bubbles.scale(b,2),1,"without the other")
T.check(Bubbles.any(g),"still open")
args(2) Commands[0x3b](s)
T.check(not Bubbles.any(g),"all closed")
g,s=game(12)
co=coroutine.create(function() Commands[0x3c](s) end)
T.eq(select(2,coroutine.resume(co)),"button","a text that ends in a wait still has it")
T.finish()
