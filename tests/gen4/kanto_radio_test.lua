-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/kanto_radio_test.lua
-- Kanto's radio: its stations before and after the Power Plant runs, the EXPN
-- Card, what Pokémon Music plays each day, the commercials of both regions, and
-- Snorlax on Routes 11 and 12, who wakes only to the Poké Flute. The maps are
-- opened for this test even while the region files keep them shut.
local T=require("tests.harness").suite("HeartGold Kanto radio")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
local mine={fuchsia=true,lavender=true,vermilion=true}
for id,row in pairs(Maps.all) do if mine[Maps.region[id]] then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Audio=require("src.core.game4.Audio")
local Gear=require("src.core.game4.Gear")
local Strip=require("tests.gen4.support.gear")
local Index=require("src.core.game4.field.ops.Index")
local Input=require("src.core.Input")
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq,same=T.check,T.eq,T.same
local POWER,EXPN,MET,CAUGHT,ENGAGED="280","287","249","371","2408"
local date,clock=os.date,{hour=8,min=0,wday=2,yday=10,day=10,month=6}
os.date=function(format,time)
  if format~="*t" or time then return date(format,time) end
  local out={}
  for k,v in pairs(clock) do out[k]=v end
  return out
end
Input:init(true)

local function player(map,flags,more)
  local p=goldenrod(0,155)
  p.map,p.radioCard,p.mapCard,p.radioX,p.radioY=map,true,true,nil,nil
  for _,id in ipairs(flags or {}) do p.flags[id]=true end
  for k,v in pairs(more or {}) do p[k]=v end
  return p
end
-- Remembers every song. A jingle plays for as long as the test wants.
local function speaker()
  return {played={},play=function(self,id) self.id,self.song=id,true;self.played[#self.played+1]=id end,
    stopMusic=function(self) self.id,self.song=nil,nil end,effect=function() end}
end
local function open(p)
  local gear=Gear.new(cart,p,function() end)
  gear.audio=speaker()
  gear.game={player=p}
  Strip.to(gear,"radio")
  return gear,gear.radio
end
local function tune(gear,x,y)
  local radio=gear.radio
  radio.x,radio.y=x,y
  radio:pointer(x,y)
  radio.drag=nil
end
local function run(gear,ticks) for _=1,ticks do gear:update(1/30) end end

-- 1. Which stations answer.
local dial={{112,76},{152,76},{96,108},{136,116},{128,48}}
local function heard(p)
  local gear,radio=open(p)
  local out={}
  for i,at in ipairs(dial) do tune(gear,at[1],at[2]);out[i]=radio.show or "-" end
  return table.concat(out," "),gear
end
do
  local none="- - - - -"
  eq(heard(player(19)),none,"nothing on Route 11 before there is power")
  eq(heard(player(19,{EXPN})),none,"not even with the EXPN Card")
  eq(heard(player(19,{POWER})),"music talk profiles - -","three stations with power")
  eq(heard(player(19,{POWER,EXPN})),"music talk profiles password flute","five with the card")
  eq(heard(player(439,{POWER})),"music talk profiles - -","also in the station itself")
  eq(heard(player(78,{POWER,EXPN})),"music talk profiles password -","no flute in Goldenrod City")
  clock.hour=9
  eq(heard(player(19,{POWER,EXPN})),"music talk town party flute","an hour later")
  clock.hour=10
  eq(heard(player(19,{POWER,EXPN})),"music talk profiles drama flute","and another")
  clock.hour=8
  local gear,radio=open(player(19,{POWER}))
  local got={}
  for i=1,4 do gear:keypressed("z");got[i]=radio.show or "-" end
  eq(table.concat(got," "),"music talk profiles -","the fourth button finds nothing without the card")
  check(not gear.audio.song and not radio.title,"and the radio is silent there")
end

-- 2. The Poké Flute at the top of the dial.
do
  local gear,radio=open(player(19,{POWER,EXPN}))
  tune(gear,128,44);check(radio.show=="flute" and radio.signal==2,"clear within four pixels")
  tune(gear,128,42);check(radio.show=="flute" and radio.signal==1,"weak within eight")
  tune(gear,137,48);check(not radio.show and not gear.audio.song and gear.audio.radio==nil,"and then nothing")
  tune(gear,128,48)
  run(gear,30000)
  check(gear.audio.id==1102 and gear.audio.radio==1102 and gear.audio.played[#gear.audio.played]==1102,"it plays on and on")
  check(radio.title==gear.text:message(417,0) and not radio.host and #radio.lines==0,"with a name and no words")
  -- Held up from the first button's place: the way there without a stylus.
  gear,radio=open(player(19,{POWER,EXPN}))
  gear:keypressed("z")
  Input:keypressed("up") Input:keypressed("right")
  run(gear,8)
  Input:keyreleased("right")
  run(gear,20)
  Input:keyreleased("up")
  check(radio.x==128 and radio.y==40 and radio.show=="flute","the directions reach it: "..radio.x..","..radio.y)
end

-- 3. What a script hears.
do
  local function hears(id,kind)
    local got
    Index.ops[779].run({game={audio={radio=id}},get=function(_,v) return v end,set=function(_,_,v) got=v end},kind,0x800C)
    return got
  end
  for id,kind in pairs({[1100]=1,[1312]=1,[1099]=2,[1311]=2,[1169]=3,[1170]=4,[1102]=5,[1314]=5,[1101]=6,[1098]=0,[1218]=0}) do
    for k=0,6 do eq(hears(id,k),k==kind,"song "..id.." as "..k) end
  end
  eq(hears(nil,0),true,"no radio")
  eq(hears(nil,5),false,"no flute")
end

-- 4. Pokémon Music through the week.
do
  local function day(wday,more)
    clock.wday=wday
    local gear,radio=open(player(78,nil,more))
    tune(gear,112,76)
    local last,all=nil,{}
    for _=1,900 do
      gear:update(1/30)
      local line=radio.lines[2] or radio.lines[1]
      if line~=last then all[#all+1]=line;last=line end
    end
    all=table.concat(all," ")
    local message
    for i=3,12 do
      local whole,found=gear.text:message(416,i,nil,true),true
      for line in whole:gmatch("[^\n\r\f]+") do found=found and all:find(line,1,true) end
      if found then message=i end
    end
    return gear.audio.radio..":"..tostring(message)
  end
  local function week(more) local out={};for i=1,7 do out[i]=day(i,more) end;return table.concat(out," ") end
  eq(week(),"1100:12 1100:4 1099:5 1100:6 1099:7 1100:8 1099:9","a week in Johto")
  local bag=player(78).inventory
  bag["502"]=1
  local random,at=math.random,1
  math.random=function(a,...) if a==25 and not ... then return at end;return random(a,...) end
  local all={}
  for i=1,25 do at=i;all[day(1,{inventory=bag})]=true end
  math.random=random
  local count,wrong=0,nil
  for name in pairs(all) do
    count=count+1
    local id,message=name:match("(%d+):(%d+)")
    if tonumber(id)<1218 or tonumber(id)>1332 or message~="3" then wrong=name end
  end
  check(count==25 and not wrong,"the GB Sounds bring 25 songs on Sundays "..tostring(wrong))
  eq(week({nationalDex=true}),"1100:12 1100:4 1099:5 1169:10 1170:11 1100:8 1099:9","Hoenn and Sinnoh with the National Dex")
  clock.wday=2
end

-- 5. The commercials of both regions, by station and by what they wait for.
do
  local first={}
  local text=open(player(78)).text
  for i=0,35 do first[text:message(412,2+i,nil,true):match("[^\n\r\f]+")]=i end
  local random=math.random
  -- Every one that can follow a show, from the shortest way there.
  local function all(p,station)
    local found,list={},{}
    for k=1,36 do
      local gear,radio=open(p)
      math.random=function(...)
        if radio.idle and select("#",...)==1 then return math.min(k,(...)) end
        return random(...)
      end
      tune(gear,dial[station][1],dial[station][2])
      for _=1,20000 do
        gear:update(1/30)
        if gear.audio.id==1098 then gear.audio.song=nil end
        if radio.show=="commercials" and radio.lines[1] then break end
      end
      found[assert(first[radio.lines[1]],"No commercial")]=true
    end
    math.random=random
    for i=0,35 do if found[i] then list[#list+1]=i end end
    return table.concat(list," ")
  end
  clock.hour=8
  local always="0 1 2 3 4"
  -- 11 and 12 begin with the same line.
  local dex="12 13 14"
  eq(all(player(78),4),always.." 5 6 7 8 "..dex,"Johto's own")
  eq(all(player(19,{POWER,EXPN}),4),always.." "..dex.." 35","Kanto's own")
  local flags={POWER,EXPN,"2404"}
  for id=0x9B0,0x9C9 do flags[#flags+1]=tostring(id) end
  eq(all(player(78,flags),4),always.." 5 6 7 8 "..dex.." 15 16 17 22 29 35","everything seen, Johto")
  eq(all(player(19,flags),4),always.." "..dex.." 29 30 31 32 33 34 35","everything seen, Kanto")
  eq(all(player(19,flags),2),always.." "..dex.." 23 24 25 26 27 28","Kanto's second station")
  eq(all(player(19,flags),3),always.." 9 10 "..dex.." 20 21","and its third")
end

-- 6. Professor Oak speaks of the region the player is in.
do
  local function places(p)
    local gear,radio=open(p)
    tune(gear,152,76)
    local out,last={},nil
    for _=1,60000 do
      gear:update(1/30)
      if gear.audio.id==1098 then gear.audio.song=nil end
      if radio.show=="talk" and radio.lines[2]~=last then
        last=radio.lines[2]
        if last then out[#out+1]=last end
      end
    end
    return table.concat(out," "),gear.text
  end
  local names,special={[false]={},[true]={}},{}
  local r=cart:table("radio.landmarks")
  for i=1,#r,2 do special[r:byte(i)+256*r:byte(i+1)]=true end
  local kanto,text=places(player(19,{POWER}))
  local johto=places(player(78))
  for id,row in pairs(Maps.all) do
    if row.land and not special[id] then names[row.kanto and true or false][text:message(279,row.section)]=true end
  end
  local function count(all,region)
    local n,seen,wrong=0,{},nil
    for name in all:gmatch("may be seen around (.-)!") do
      if not seen[name] then n,seen[name]=n+1,true end
      if not names[region][name] then wrong=name end
    end
    return n,wrong
  end
  local n,wrong=count(kanto,true)
  check(n>=20 and not wrong,"Kanto's places in Kanto: "..n.." "..tostring(wrong))
  n,wrong=count(johto,false)
  check(n>=20 and not wrong,"Johto's in Johto: "..n.." "..tostring(wrong))
end

-- 7. The rhythm of a show, in ticks, and a jingle without sound.
do
  local gear,radio=open(player(78))
  tune(gear,112,76) tune(gear,136,116)
  local at,tick,last={},0,radio.lines[2]
  while #at<4 and tick<2000 do
    gear:update(1/30)
    tick=tick+1
    if radio.lines[2] and radio.lines[2]~=last then at[#at+1]=tick end
    last=radio.lines[2]
  end
  same(at,{47,102,157,212},"the second line after 47 ticks, the others after 55")
  gear.audio.play=function() end -- as Audio does when muted
  gear.audio.song=nil
  local from,to
  for i=1,20000 do
    gear:update(1/30)
    if radio.idle and not from then from=i end
    if radio.show=="commercials" then to=i;break end
  end
  check(from and to and to-from>=228 and to-from<=280,"a muted jingle takes its time: "..tostring(to and to-from))
end

-- 8. The card starts over each time, but for the needle.
do
  local gear,radio=open(player(78))
  gear:keypressed("z") gear:keypressed("z")
  radio.last=5
  Strip.to(gear,"map") Strip.to(gear,"radio")
  check(radio.active and radio.show=="talk" and radio.last~=5 and radio.button==4 and not radio.lit,"back on the card")
end

-- 9. Snorlax.
local fought,result
local function field(p)
  local r=Run.new(cart,p)
  r.game.audio=Audio.new(cart,{})
  function r.game.startBattle(_,species,level,after) fought={species,level};after(result) end
  return r
end
local spots={
  {map=19,x=1354,z=305,id=4,others={7,8,9},flag="609",bank=346},
  {map=20,x=1411,z=307,id=15,others={16,17,18},flag="795",bank=348},
}
for _,spot in ipairs(spots) do
  local name="map "..spot.map
  local function start(song)
    local p=player(spot.map,{POWER,EXPN},{x=spot.x,z=spot.z,dir="up"})
    -- Route 12 has its own from the first time in the Hall of Fame on.
    p.flags[spot.flag]=false
    local r=field(p)
    fought=nil
    r.game.audio.radio=song
    r:talk("up")
    return r
  end
  for _,song in ipairs({0,1100,1169,1101}) do
    local r=start(song>0 and song or nil)
    check(r.messages[spot.bank.."/2"] and not fought and r:shown(spot.id) and not r:flag(MET),name.." sleeps through song "..song)
  end
  for _,case in ipairs({{"won"},{"caught",true},{"fled"}}) do
    result=case[1]
    local r=start(1102)
    local what=name.." "..result
    check(r.messages[spot.bank.."/3"] and fought and fought[1]==143 and fought[2]==50,what..": the flute wakes it")
    check(not r:shown(spot.id) and r:flag(spot.flag) and r:flag(MET) and not r:flag(ENGAGED),what..": it is gone for good")
    for _,id in ipairs(spot.others) do check(not r:shown(id),what..": and nobody stands around") end
    eq(r:flag(CAUGHT),case[2]==true,what..": remembered as caught")
    r.p.x,r.p.z=spot.x,spot.z
    check(r:reaches(spot.map,spot.x,spot.z-1),what..": the way is free")
  end
  result="lost"
  local r=start(1102)
  check(r.blackouts==1 and not r:flag(MET),name.." lost: a blackout, and another try")
  -- It takes the place of four people.
  local p=player(spot.map,nil,{x=spot.x,z=spot.z,dir="up"})
  p.flags[spot.flag]=false
  r=field(p)
  for _,id in ipairs(spot.others) do
    local o=r.w:object(spot.map,id)
    local _,why=r.w:step(spot.map,o.x-1,o.z,"right",true)
    check(o.movement==53 and (why=="object" or o.x-1==r.w:object(spot.map,spot.id).x),name..": nobody walks through person "..id)
  end
end

-- 10. The EXPN Card from the director in Lavender Town.
do
  local p=player(439,nil,{x=9,z=4,dir="up"})
  local r=field(p)
  local director=r:shown(2) and 2 or 5
  local o=r.w:object(439,director)
  r:go(439,o.x,o.z+1,"up")
  check(not r:flag(EXPN),"no card while the station is off the air")
  p=player(439,{POWER},{x=o.x,z=o.z+1,dir="up"})
  p.flags["600"],p.flags["601"]=true,false
  r=field(p)
  r:talk("up")
  check(r:flag(EXPN) and p.radioCard,"the EXPN Card with power")
  eq(heard(p),"music talk profiles password flute","and it works at once")
end

-- 11. Every script of these maps can run.
for _,map in ipairs({19,20,425,439}) do
  local r=field(player(map,nil,{x=1,z=1}))
  for _,s in ipairs(Scripts.of(r.w,cart,map)) do
    local ops,unknown=Scripts.read(cart,map,s.id)
    local first=ops and next(unknown)
    check(ops and not first,("map %d, %s, script %d: %s"):format(map,s.what,s.id,first and first.." at "..unknown[first] or "fine"))
  end
end

os.date=date
T.finish()
