-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/intro_test.lua
-- How trainer battles begin: which opening and song each battle has, how many
-- updates every opening takes and what both screens show meanwhile. The
-- lengths are counted from the states of the effects in the decompilation.
local T=require("tests.harness").suite("HeartGold battle openings")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Intro=require("src.core.game4.battle.Intro")
local Trainer=require("src.core.game4.battle.Trainer")
local Kit=require("src.core.game4.battle.IntroKit")
local check,eq=T.check,T.eq
local hour=12
local date=os.date
os.date=function(format,time)
  local now=date(format,time)
  if format=="*t" and not time then now.hour=hour end
  return now
end

-- 1. Which one it is.
local function effect(class,change)
  local battle={trainer=class and {class=class,battleMusic=Trainer.battleMusic(class)},terrain=2}
  for k,v in pairs(change or {}) do battle[k]=v end
  return Intro.effect(battle,change and change.hour or 12),class and Intro.song(battle)
end
local leaders={[66]=12,[67]=13,[70]=14,[72]=15,[74]=16,[75]=17,[73]=18,[76]=19,
  [98]=20,[103]=21,[104]=22,[105]=23,[106]=24,[107]=25,[108]=26,[110]=27,[23]=28,[119]=28,
  [87]=29,[89]=30,[112]=31,[88]=32,[86]=33}
local crew={[55]=39,[62]=39,[118]=40,[117]=41,[116]=42,[114]=43,[124]=44,[47]=45,[109]=46}
for class=0,128 do
  local own=leaders[class] or crew[class]
  eq(effect(class),own or 6,"class "..class.." by day")
  local two,song=effect(class,{double=true})
  eq(two,crew[class] or 38,"class "..class.." with two on each side")
  eq(song,crew[class] and Trainer.battleMusic(class) or 1117,"and its music")
  if not own then
    for terrain,first in pairs {[2]=6,[7]=8,[5]=10} do
      eq(effect(class,{terrain=terrain,hour=19}),first,"evening")
      eq(effect(class,{terrain=terrain,hour=20}),first+1,"night")
      eq(effect(class,{terrain=terrain,hour=3}),first+1,"late")
      eq(effect(class,{terrain=terrain,hour=4}),first,"morning")
    end
  end
end
eq(effect(nil),0,"a wild one in the grass")
eq(effect(nil,{terrain=7,hour=22}),3,"on the water at night")
eq(effect(nil,{terrain=5}),4,"in a cave")
eq(effect(nil,{double=true}),38,"two wild ones")
eq(effect(2,{frontier=true}),37,"the Battle Frontier")
eq(effect(2,{frontier=true,double=true}),38,"and there with two")

-- 2. Everything is drawn once, with a stand-in for the graphics.
local rects,uppers
local function thing(w,h)
  return setmetatable({w=w or 256,h=h or 192},{__index=function(_,key)
    if key=="getDimensions" then return function(s) return s.w,s.h end end
    return function() end
  end})
end
local tint={1,1,1,1}
local which
local graphics=setmetatable({
  newCanvas=function() return thing(512,384) end,
  newImage=function(data) return thing(data.w,data.h) end,
  newQuad=function() return thing() end,
  getColor=function() return unpack(tint) end,
  setColor=function(r,g,b,a)
    if type(r)=="table" then r,g,b,a=unpack(r) end
    tint={r,g,b,a or 1}
  end,
  rectangle=function(_,x,y,w,h) rects[#rects+1]={which,x,y,w,h,unpack(tint)} end,
},{__index=function() return function() end end})
local pictures={newImageData=function(w,h) return thing(w,h) end}
local function run(class,terrain,at,double,single)
  hour=at or 12
  local game={cart=cart,dualScreen=not single,canvas={},bottom={},player={map=33,x=1,z=1,sprite=0,rivalName="Silver"},
    screen=function(_,i) which=i end}
  local battle={trainer={class=class,name="Name"},terrain=terrain or 2,double=double}
  local intro=Intro.new(game,battle)
  local ticks,seen=0,{}
  repeat
    rects,which={},1
    local ok,why=pcall(intro.draw,intro)
    if not ok then check(false,"class "..class.." update "..ticks..": "..tostring(why));break end
    seen[ticks]=rects
    local done=intro:update(1/30)
    ticks=ticks+1
  until done or ticks>300
  return ticks,seen,intro
end
love={graphics=graphics,image=pictures}

-- What the last rectangle over a whole screen does to it.
local function shade(list,screen)
  local level=0
  for _,r in ipairs(list) do
    if r[1]==screen and r[2]==0 and r[3]==0 and r[4]==256 and r[5]==192 and r[9]>0 then
      level=(r[6]>0.5 and 1 or -1)*math.floor(r[9]*16+.5)
    end
  end
  return level
end
-- class, terrain, hour, double, updates, first flash, lower screen, the end
local rows={
  {2,2,12,false,50,1,-1,-1},{2,2,22,false,50,-1,-1,-1},{2,7,12,false,50,1,-1,-1},{2,7,22,false,48,-1,-1,-1},
  {2,5,12,false,89,1,-1,-1},{2,5,22,false,52,-1,-1,-1},{2,2,12,true,45,1,-1,-1},
  {55,2,12,false,77,-1,-1,-1},{47,2,12,false,75,-1,-1,-1},
}
for class,number in pairs(leaders) do if number<=28 then rows[#rows+1]={class,2,12,false,124,1,1,1} end end
for class,number in pairs(crew) do if number>=40 and number<=44 then rows[#rows+1]={class,2,12,false,77,1,-1,1} end end
for _,row in ipairs(rows) do
  local class=row[1]
  local name=("class %d, terrain %d, %d h%s"):format(class,row[2],row[3],row[4] and ", double" or "")
  local ticks,seen=run(class,row[2],row[3],row[4])
  eq(ticks,row[5],name..": length")
  local executive=crew[class] and crew[class]>=40 and crew[class]<=44
  local late=executive and 1 or 0
  if not executive then
    eq(shade(seen[4],1),-16,name..": nothing yet") -- only the ground under the picture
    eq(shade(seen[7],1),16*row[6],name..": the flash at its height")
  end
  eq(shade(seen[2-late],2),0,name..": the lower screen is still there")
  eq(shade(seen[6-late],2),8*row[7],name..": half gone")
  eq(shade(seen[10-late],2),16*row[7],name..": gone after eight updates")
  for i=3,1,-1 do
    eq(shade(seen[ticks-i],1),16*row[8],name..": the end above")
    eq(shade(seen[ticks-i],2),16*row[8],name..": and below")
  end
end
-- With one screen nothing is ever sent to the other.
do
  local wrong,lengths=0,{}
  for _,class in ipairs {2,66,55,118,47} do
    local ticks,seen=run(class,2,12,false,true)
    lengths[#lengths+1]=ticks
    for i=0,ticks-1 do for _,r in ipairs(seen[i]) do if r[1]~=1 then wrong=wrong+1 end end end
  end
  eq(wrong,0,"one screen")
  T.same(lengths,{50,124,77,77,75},"and the same time")
end
-- 37 has no way in yet but the Frontier's.
do
  local kit=require("src.core.game4.battle.IntroTrainer").new({cart=cart,canvas={},player={}},37)
  local ticks=0
  repeat rects={};kit:draw();ticks=ticks+1 until kit:update(1/30)
  eq(ticks,50,"the Frontier's length")
end

-- 3. The moves of the original.
eq(Kit.line(0,16,3)(1),5,"steps are cut, not rounded")
eq(Kit.line(16,0,3)(1),11,"also on the way down")
local slide=Kit.ease(272,214,-64,4)
check(slide(0)==272 and slide(4)==214 and slide(3)<200,"a Leader goes too far and comes back")

-- 4. The shutters: open at first, shut at the end, and never opening again.
for kind,n in pairs {[16]=6,[18]=8,[24]=8,[34]=12} do
  local kit=setmetatable({at=5},Kit)
  eq(kit:shut(kind,n),n+(kind==34 and 2 or 1),"fade "..kind.." reports back")
  local before=math.huge
  for k=0,n do
    kit.at=6+k
    local spans,area=kit:spans(),0
    for y=0,191 do
      local a,b,c,d=spans(y)
      check(a<=b and (not c or b<=c and c<=d),"spans in order")
      area=area+b-a+(c and d-c or 0)
    end
    if k==0 then check(area>=48000,"fade "..kind.." begins with a whole picture, "..area) end
    check(area<=before,"fade "..kind.." only closes")
    before=area
  end
  eq(before,0,"fade "..kind.." ends black")
end

-- 5. Art without the wrong colors: the bands have one palette only.
local Binary=require("src.import.gen5.Binary")
local Art=require("src.core.game4.UiArt")
for _,id in ipairs {22,25,28,31,34,37,40,43,46,217,218} do
  local sections,r=Binary.sections(Art.member(cart,"a/1/0/9",id),"RCSN")
  local at,odd=sections.NRCS.dataOffset+12,0
  for i=0,767 do if r.u16(at+2*i)>=4096 then odd=odd+1 end end
  eq(odd,0,"screen "..id.." has a single palette")
end
love=nil
-- Without any graphics the battle still comes.
do
  local intro=Intro.new({cart=cart,player={map=33}},{trainer={class=66,name="Falkner"},terrain=2})
  local n=0
  repeat n=n+1;intro:draw() until intro:update(1/30) or n>200
  eq(n,124,"an opening nobody sees")
end
T.finish()
