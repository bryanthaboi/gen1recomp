-- The film of a trade: what is heard and said in which update, where the Ball
-- is seen, and what the save holds at the end.
-- HEARTGOLD_ROM="/path/to/HeartGold.nds" luajit tests/gen4/trade_film_test.lua
local T=require("tests.harness").suite("HeartGold trade film")
local Film=require("src.core.game4.field.TradeFilm")
local check,same=T.check,T.eq

-- MT19937, against the published numbers of its first seed.
local first=Film.random(5489)
for i,n in ipairs({3499211612,581869302,3890346734,3586334585,545404204}) do same(first(),n,"random "..i) end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then
  print("SKIP trade_film_test cartridge checks (set HEARTGOLD_ROM)")
  return T.finish()
end
local Loan=require("src.core.game4.field.Loan")
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"));f:close()
local dialogue=require("src.core.game4.Dialogue").new(cart)

local function play(trade,dt,jingle)
  local seen={list={}}
  local film
  local function note(kind,id)
    seen.list[#seen.list+1]={kind=kind,id=id,tick=film and film.tick or 0,scene=film and film.scene}
  end
  local old={species=51,level=40,pid=9,moves={33},pp={["33"]=35}}
  local p={map=430,x=1,z=1,flags={},vars={},settings={},party={{species=1,level=9,pid=3,moves={33},pp={}},old}}
  local busy=0
  local game={cart=cart,dialogue=dialogue,player=p,audio={ambient=function() end,
    play=function(_,id) note("music",id) end,effect=function(_,id) note("effect",id) end,
    cry=function(_,id) note("cry",id) end,fanfare=function(_,id) note("fanfare",id);busy=jingle or 0 end,
    fanfarePlaying=function() busy=busy-1;return busy>0 end}}
  local task=Film.start(game,2,Loan.record(cart,dialogue,trade,old.level))
  film=game.pc
  local text,view
  seen.lowest,seen.highest={},{}
  for _=1,4000 do
    if not game.pc then break end
    check(not task:update(1/60),"the script waits")
    if film.field or film.scene==nil then same(p.party[2],old,"the trade waits for the dark") end
    film:action("x");film:action("z");film:pointer(100,100)
    film:update(dt)
    if film.text~=text then text=film.text;note("text",text or false) end
    if film.scene and film.view~=view then view=film.view;note("view",view) end
    if film.level.main<-16 or film.level.main>16 then check(false,"brightness "..film.level.main) end
  end
  check(not game.pc and task:update(1/60),"the film ends")
  seen.film,seen.game,seen.party=film,game,p.party
  return seen
end

local a=play(6,1/30)
same(#a.party,2,"party")
same(a.party[1].species,1,"the others stay")
same(a.party[2].species,213,"Shuckle came")
same(a.party[2].level,40,"at the level of the one that went")
same(a.party[2].nickname,"Shuckie","with its name")
check(a.game.fade,"the field fades in")
local order={}
for _,e in ipairs(a.list) do
  if e.kind~="view" then order[#order+1]=e.kind.." "..tostring(e.id) end
end
same(table.concat(order,"\n"),[[
music 1012
text DUGTRIO will be sent to Kirk.
text Bye-bye, DUGTRIO!
cry 51
text false
effect 1703
effect 1510
effect 1510
effect 1510
effect 1709
effect 1709
effect 1709
effect 1709
effect 1711
effect 1707
effect 1708
effect 1704
effect 1706
effect 1709
effect 1709
effect 1709
effect 1510
cry 213
fanfare 1188
text Kirk sent over Shuckie.
text Take good care of Shuckie!
text false
music 430]],"order")
local views={}
for _,e in ipairs(a.list) do if e.kind=="view" then views[#views+1]=e.id end end
same(table.concat(views," "),"stage cable sky pass sky cable stage","scenes")
local function at(kind,id,nth)
  for _,e in ipairs(a.list) do
    if e.kind==kind and (id==nil or e.id==id) then
      nth=(nth or 1)-1
      if nth==0 then return e.tick end
    end
  end
end
-- npc_trade_task.c and the scenes count these themselves.
same(at("text","Bye-bye, DUGTRIO!")-at("text"),61,"the first message stays")
same(at("text",false)-at("text","Bye-bye, DUGTRIO!"),61,"and the second")
same(at("effect",1703)-at("text",false),22,"then the flash")
same(at("effect",1709,2)-at("effect",1709),30,"a ring every half second")
same(at("text","Take good care of Shuckie!")-at("fanfare"),61,"the last two stay as long")

-- A slow display drops pictures, but nothing that happens.
local b=play(6,1/10)
same(b.film.tick,a.film.tick,"the same length")
same(#b.list,#a.list,"the same events")
-- The jingle keeps its message on the screen.
local c=play(6,1/30,200)
check(c.film.tick>a.film.tick+100,"it waits for the jingle")

-- Every record there is. The scripts only show the film for some of them.
for id=0,12 do
  local d=play(id,1/10)
  local record=Loan.record(cart,dialogue,id,40)
  same(d.party[2].species,record.species,"trade "..id)
  check(d.film.values[2]==record.nickname and d.film.values[3]==record.ot,"names of trade "..id)
end

-- Every update can be drawn, on two screens and on one. What it looks like is
-- in tests/drivers/heartgold_trade.lua.
local real=love
local drawn
local function thing()
  return setmetatable({},{__index=function() return function(self) return self end end})
end
local graphics=setmetatable({draw=function(image) assert(image);drawn=drawn+1 end},{__index=function() return thing end})
love={graphics=graphics,image={newImageData=function(w,h,_,pixels)
  assert(not pixels or #pixels==w*h*4,"size of a picture")
  return thing()
end}}
for _,two in ipairs({true,false}) do
  local p={map=430,x=1,z=1,flags={},vars={},settings={},party={{species=51,level=40,pid=9,moves={33},pp={}}}}
  local game={cart=cart,dialogue=dialogue,player=p,dualScreen=two,screen=function() end,field=function() end,
    hud={message=function(_,text) assert(type(text)=="string") end}}
  Film.start(game,1,Loan.record(cart,dialogue,6,40))
  local film,empty=game.pc,0
  while game.pc do
    film:update(1/30)
    drawn=0
    if game.pc and film.tick%5==0 then
      film:draw()
      if drawn==0 and not film.field then empty=empty+1 end
    end
  end
  same(empty,0,"something is always there")
end
love=real
T.finish()
