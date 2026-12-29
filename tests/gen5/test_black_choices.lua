package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("Black choices")
_G.love=require("tests.love_stub")
local Box=require("src.core.game5.menu.Box")
local Services=require("src.core.game5.menu.Services")
local Script=require("src.core.game5.script.Script")

local function rows(n) local t={} for i=1,n do t[i]="row "..i end return t end

-- The positions the original's list takes with ten rows.
do
  local s={index=1,rows=rows(10),box={}}
  Box.open(s)
  local at={}
  local function press(key) Box.press({},s,key) at[#at+1]=s.top..":"..s.index end
  for _=1,9 do press("down") end
  T.eq(table.concat(at," "),"1:2 1:3 1:4 2:5 3:6 4:7 5:8 5:9 5:10","down")
  at={}
  press("left") press("right") press("right")
  T.eq(table.concat(at," "),"2:4 5:10 5:10","a page back and forth")
  at={}
  for _=1,6 do press("up") end
  T.eq(table.concat(at," "),"5:9 5:8 5:7 4:6 3:5 2:4","up")
  at={}
  press("left") press("left")
  T.eq(table.concat(at," "),"1:1 1:1","the list ends at the top")
end

local function words(...)
  local out={}
  for i,n in ipairs({...}) do out[i]=string.char(n%256,math.floor(n/256)) end
  return table.concat(out)
end
local function menu(y,cancel)
  return words(0xb2)..string.char(31,y)..words(0)..string.char(cancel)..words(0x4001)
    ..words(0xaf,3,8,10,0xaf,4,0xffff,11,0xb0,2)
end

local Game5=require("src.core.Game5")
local function host(body,actors)
  local g=setmetatable({player={map="zone:7",x=5,y=6,vars={},flags={},speed=2,party={},money=500,name="Hilda"},
    time=0,mode="field",cart={member=function() return words(2,0,0xfd13)..body end},
    menu={},audio={effect=function() end}},{__index=Game5})
  g.text={get=function(_,_,id) return id==9 and "One.{be01:0}\nWhich one?" or "line "..id end}
  g.font={wrap=function(_,s)
    local out={}
    for line in (s.."\n"):gmatch("(.-)\n") do if line~="" then out[#out+1]=line end end
    return out
  end,width=function(_,s) return #s*6 end}
  g.field={clearAnimation=function() end,actors=function() return actors or {} end}
  local zone={id=7,script=14,init=15,text=22,warps={}}
  g.script=coroutine.create(function() g.ok,g.err=Script.run(g,zone,1,{id=3}) end)
  g:resume()
  return g
end
local function read(g)
  while g.mode=="dialogue" do g:press("a") g:press("a") end
end

local g=host(words(0x3c,0x400,9,3,0,0)..menu(5,1),{{id=3,kind="actor",x=5,y=5}})
T.eq(g.speaker,"#3","the actor who speaks")
T.check(g.textTop,"a speaker further up gets the upper window")
read(g)
T.eq(g.mode,"services",g.err or "the rows")
T.check(g.service.box and g.service.box.speech and g.service.box.y==5,"white box at its row")
T.eq(g.page[1],"Which one?","the question stays")
T.eq(g.speaker,"#3","so does the balloon")
T.eq(g.service.box.about[1],"line 8","the message about a row")
g:press("start")
T.eq(g.service.index,1,"the question prints first")
g:press("a")
T.eq(g.mode,"services","A finishes the question")
g:press("start")
T.eq(g.mode,"services","Start does nothing")
g:press("up")
T.eq(g.service.index,1,"no way round the top")
g:press("down") g:press("down")
T.eq(g.service.index,2,"or the bottom")
g:press("a")
T.eq(g.player.vars[0x4001],11,"chosen value")

g=host(words(0x3c,0x400,9,3,6,0)..menu(1,0),{{id=3,kind="actor",x=5,y=5}})
T.eq(g.speaker,"#3R","the tail comes from the right")
T.check(not g.textTop,"6 is the lower window")
read(g)
g:press("a") g:press("b")
T.eq(g.mode,"services","a list without cancel")

g=host(words(0x40,31,1,0x34,9,0)..menu(1,1))
T.check(g.moneyBox,"money window")
read(g)
T.check(g.service.box and not g.service.box.speech,"dark box for the system's messages")
g:press("a") g:press("b")
T.eq(g.player.vars[0x4001],0xfffe,"B")
T.eq(g.moneyBox,nil,"the event takes the money window along")

g=host(words(0x3c,0x400,9,3,2,0,0x47,0x4001,2),{{id=3,kind="actor",x=5,y=5}})
read(g)
T.eq(g.mode,"confirm","yes or no")
g:press("a")
g:press("left") g:press("up")
T.eq(g.cursor,1,"up stays on yes")
g:press("down") g:press("down")
T.eq(g.cursor,2,"down stays on no")
g:press("a")
T.eq(g.player.vars[0x4001],1,"no")

g=host(words(0x3c,0x400,8,3,2,0,0x3e,2),{{id=3,kind="actor",x=5,y=5}})
read(g)
T.eq(g.mode,"closeText","the closing command folds the balloon")
T.finish()
