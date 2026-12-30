-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/radio_test.lua
-- The Pokégear's Radio Card with the real shows. Time runs at 30 ticks a
-- second and the clock is set by hand.
local T=require("tests.harness").suite("HeartGold radio")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Gear=require("src.core.game4.Gear")
local Strip=require("tests.gen4.support.gear")
local Input=require("src.core.Input")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq,same=T.check,T.eq,T.same
Input:init(true)
local real,clock=os.date,{hour=8,min=0,wday=2,yday=10,day=10,month=6}
os.date=function(format,time)
  if format~="*t" or time then return real(format,time) end
  local out={}
  for k,v in pairs(clock) do out[k]=v end
  return out
end

-- Remembers every song. A jingle plays until the test ends it.
local function speaker()
  return {played={},play=function(self,id) self.id,self.song=id,true;self.played[#self.played+1]=id end,
    stopMusic=function(self) self.id,self.song=nil,nil end,effect=function() end}
end
local function open(p)
  local closed={}
  local gear=Gear.new(cart,p,function() closed[1]=true end)
  gear.audio=speaker()
  gear.game={player=p}
  return gear,closed
end
local function player(more)
  local p=goldenrod(0,155)
  p.map,p.radioCard,p.mapCard,p.radioX,p.radioY=78,true,true,nil,nil
  for k,v in pairs(more or {}) do p[k]=v end
  return p
end
local function keys(gear,...) for _,key in ipairs({...}) do gear:keypressed(key) end end
local function run(gear,ticks) for _=1,ticks do gear:update(1/30) end end

-- 1. The cards, and who has a radio.
do
  local gear=open(player({radioCard=false}))
  check(not gear.radio,"no radio before the quiz")
  Strip.to(gear,"map");check(gear.map,"the strip still has the map")
  local old=setmetatable({member=function(self,path,id)
    if path=="a/1/4/7" then error("missing") end
    return cart:member(path,id)
  end},{__index=cart})
  check(not Gear.new(old,player(),function() end).radio,"nor with an import without its archive")
  local closed
  gear,closed=open(player())
  local seen={}
  for i=1,5 do keys(gear,"right");seen[i]=gear.picked end
  same(seen,{"close","radio","map","phone","close"},"the strip's buttons in turn")
  check(not gear.radio.active and not gear.map,"which only move the cursor")
  Strip.to(gear,"radio")
  check(gear.radio.active and gear.tuning,"A opens the card, and is in it")
  keys(gear,"x")
  check(gear.radio.active and not closed[1],"B leaves the dial first")
  keys(gear,"x");check(closed[1],"and then the Pokégear")
  local p=gear.player
  eq(p.gearCard,1,"which remembers its card")
  gear=open(p)
  gear:update(1/30)
  check(gear.radio.active and gear.radio.show and not gear.tuning,"and opens with it")
  gear=open(player({radioCard=false,gearCard=1}))
  gear:update(1/30)
  check(gear.map,"unless the card is gone")
  -- The old card goes dark first, the new one starts when it can be seen.
  gear=open(player())
  gear:update(0)
  keys(gear,"right","right","z")
  check(gear.change and not gear.radio.active,"the change takes a while")
  run(gear,12)
  check(gear.radio.active and not gear.radio.show,"the radio is there, without a sound")
  keys(gear,"x")
  check(gear.change and gear.radio.active,"and hears no key")
  run(gear,20)
  check(not gear.change and gear.radio.show,"until it is all there")
end

-- 2. The dial: buttons, directions, static and touch.
do
  local p=player()
  local gear=open(p)
  Strip.to(gear,"radio")
  local got={}
  for i=1,4 do keys(gear,"z");got[i]=gear.radio.show..gear.audio.id end
  same(got,{"music1100","talk1103","profiles1171","password1104"},"A steps through the four stations")
  eq(gear.radio.signal,2,"a station's own place is clear")
  local clean=gear.radio.lines[1]
  Input:keypressed("up")
  run(gear,1)
  check(p.radioX==136 and p.radioY==114,"held directions move two pixels a tick")
  run(gear,2)
  check(gear.radio.signal==1 and gear.radio.show=="password","a little off the station crackles")
  run(gear,60)
  check(p.radioY>=40,"the needle stays on the dial")
  Input:keyreleased("up")
  check(not gear.radio.station and not gear.audio.song,"between stations there is silence")
  gear.radio.x,gear.radio.y=136,106
  gear:mousepressed(2*136,2*104,1)
  run(gear,60)
  local line=gear.radio.lines[1]
  check(gear.radio.signal==1 and line~=clean and select(2,line:gsub("…",""))>5,"static hides letters: "..tostring(line))
  gear:mousepressed(2*220,2*60,1)
  check(gear.radio.show=="talk" and gear.radio.signal==2,"a tapped button tunes too")
  gear:mousepressed(2*100,2*170,1)
  check(not gear.tuning and gear.radio.active,"tapping the show brings the strip back")
  gear:mousepressed(2*170,2*170,1)
  Strip.wait(gear)
  check(not gear.radio.active and not gear.map,"the phone's button leaves the radio")
end

-- 3. Every show to its end, with everything unlocked and then nothing.
for _,full in ipairs({false,true}) do
  local p=player({badges=full and 16 or 3})
  if full then
    p.inventory["472"]=1
    for _,id in ipairs({0x7B,0xC6,0x964,0x118}) do p.flags[tostring(id)]=true end
    for id=0x9B0,0x9C9 do p.flags[tostring(id)]=true end
  end
  for _,case in ipairs({{8,3,"profiles",1171},{9,3,"town",1172},{9,4,"party",1173},{10,4,"drama",1173},
      {11,4,"password",1104},{12,2,"talk",1103}}) do
    clock.hour=case[1]
    local gear=open(p)
    local radio=gear.radio
    Strip.to(gear,"radio")
    for _=1,case[2] do keys(gear,"z") end
    local name=case[3]..(full and " with everything open" or "")
    check(radio.show==case[3] and gear.audio.id==case[4] and radio.title and radio.host,name)
    local lines,widest,last=0,0,nil
    local function listen(limit,done)
      for _=1,limit do
        gear:update(1/30)
        local text=radio.lines[2]
        if text and text~=last then lines,widest=lines+1,math.max(widest,radio.font:width(text)) end
        last=text
        if done() then return true end
      end
    end
    check(listen(20000,function() return gear.audio.id==1098 end) and lines>=5,name.." reaches its jingle")
    check(widest<=224,name.." fits the panel")
    check(not listen(600,function() return radio.show~=case[3] end),"and waits for it")
    gear.audio.song=nil
    check(listen(100,function() return radio.show=="commercials" end) and not radio.host,"then commercials")
    check(listen(1500,function() return radio.show==case[3] end) and gear.audio.id==case[4],"and the show again")
  end
  check((p.flags[tostring(0xAB6)]==true)==full,"only a Blue Card owner hears today's password")
end

-- 4. The music channel keeps one tune until midnight.
do
  local gear=open(player())
  Strip.to(gear,"radio");keys(gear,"z")
  run(gear,3000)
  same(gear.audio.played,{1173,1100},"Monday's march plays on")
  clock.wday,clock.yday=3,11
  run(gear,1500)
  same(gear.audio.played,{1173,1100,1099},"Tuesday's lullaby follows")
  clock.wday,clock.yday=2,10
end

-- 5. What plays after closing, and what the save keeps.
do
  local function visit(tune)
    local p=player()
    local gear=open(p)
    Strip.to(gear,"radio")
    tune(gear,p)
    keys(gear,"x","x")
    return gear.audio,p
  end
  eq(visit(function(gear) keys(gear,"z") end).id,1100,"a tuned station plays on in the field")
  eq(visit(function(gear) gear.radio.x,gear.radio.y=128,44;gear.radio:pointer(128,44) end).id,78,
    "without one the map's music is back")
  local gear=open(player())
  Strip.to(gear,"radio");keys(gear,"z","z")
  gear.radio.idle=true
  Strip.to(gear,"map")
  check(gear.map and gear.audio.id==78,"also from the commercials, and when changing cards")

  local r=Run.new(cart,player({x=390,z=180,dir="down"}))
  gear=open(r.p)
  Strip.to(gear,"radio");keys(gear,"z","z","x","x")
  check(r:continue() and r.p.radioX==152 and r.p.radioY==76 and r.p.radioCard,"Continue keeps the card and the dial")
  gear=open(r.p)
  gear:update(1/30)
  eq(gear.radio.show,"talk","and the station answers at once")
  r.p.radioX="far"
  gear=open(r.p)
  check(gear.radio.x==128 and gear.radio.y==128,"a dial the save can't mean starts over")
end

-- 6. Pokémon Talk names the place of today's outbreak first.
do
  local Swarm=require("src.core.game4.field.Swarm")
  local Maps=require("src.core.game4.Maps")
  clock.hour=12
  local function heard(p)
    local gear=open(p)
    Strip.to(gear,"radio");keys(gear,"z","z")
    check(gear.radio.show=="talk","Pokémon Talk")
    local last,all=nil,{}
    for _=1,1500 do
      gear:update(1/30)
      local line=gear.radio.lines[2] or gear.radio.lines[1]
      if line~=last then all[#all+1]=line;last=line end
    end
    return table.concat(all," "),gear.text
  end
  local p=player()
  p.swarm={on=true,seed=3,day=p.day}
  local map,_,species=Swarm.today(cart,p)
  local all,text=heard(p)
  local whole=text:message(414,32,{text:message(279,Maps.all[map].section),text:message(237,species)},true)
  for line in whole:gmatch("[^\n\r\f]+") do
    check(all:find(line,1,true),"the outbreak is on the radio: "..line)
  end
  p.swarm.on=nil
  check(not heard(p):find(whole:match("[^\n\r\f]+"),1,true),"but not before it")
end

-- 7. Places with a signal of their own.
for _,case in ipairs({{244,nil},{323,"unown",1101},{87,"signal",1093},{78,"rocket",1182}}) do
  local p=player({map=case[1]})
  if case[2]=="rocket" then p.vars[tostring(0x4077)]=2 end
  local gear=open(p)
  gear.radio.x,gear.radio.y=128,92
  Strip.to(gear,"radio")
  run(gear,600)
  check(gear.radio.show==case[2] and gear.audio.id==case[3],"map "..case[1]..": "..tostring(case[2]))
end

os.date=real
T.finish()
