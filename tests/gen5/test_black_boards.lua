-- Gate bulletin boards. BLACK_ROM reads the real messages and props.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black gate boards")
local GateBoard=require("src.core.game5.field.GateBoard")
local Services=require("src.core.game5.Services")

do
  local p={party={{id=498},{id=1,egg=true},{id=506}},services={}}
  GateBoard.fame(p,1000)
  T.eq(p.services.fame.at,1000,"time of the Hall of Fame entry")
  T.eq(table.concat(p.services.fame.party,","),"498,506","eggs are left out")
  local camera
  local C={}
  GateBoard.install(C)
  local g={time=0,player={map="gate"},audio={effect=function(_,id) T.eq(id,0x547,"opening sound") end},
    field={boardMap="gate",board={record={[5]=1}}}}
  local s={g=g,word=function() return 36 end}
  local thread=coroutine.create(function() C[0x17e](s) end)
  g.script=thread
  assert(coroutine.resume(thread))
  camera=g.field.gateCamera
  local x,y,_,sine=camera:project(8,4,1)
  T.check(math.abs(x-8)<1e-6 and math.abs(y-4)<1e-6 and sine>0.7,"starts at the usual view")
  g.time=36/30
  x,y,_,sine=camera:project(8,4,1)
  T.check(math.abs(x-8)<1e-6 and math.abs(y+2.75)<1e-6 and sine<0.1,"looks up at the board")
  camera.side=true
  x,y=camera:project(8,4,1)
  T.check(math.abs(x-1.25)<1e-6 and math.abs(y-4)<1e-6,"turns to a side board")
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local rom=file:read("*a") file:close()
local cart=require("src.import.gen5.Cart").open(rom)
local field=require("src.core.game5.Field").new(cart)
local text=require("src.core.game5.Text").new(cart)
local function at(day,hour) return os.time({year=2026,month=12,day=day,hour=hour or 12}) end
local function read(zone,p,now)
  p.map,p.flags,p.name=field:mapName(zone),p.flags or {},"Hilbert"
  return GateBoard.messages(field,p,text,now)
end

local list,record=read(91,{},at(29))
T.eq(list[1],"Dec. 29, 2026","date")
T.eq(list[2],"Nimbasa City: Sunny Route 5: Sunny Driftveil City: Snowy","winter forecast")
T.eq(#list,6,"three city notes and one shop note")
T.eq(record[30],1,"zone 91 has a board")
T.check(read(91,{},at(30))[3]~=list[3],"notes change by weekday")
T.eq(read(1,{},at(29)),nil,"no board outside the gates")

local p={flags={[2421]=true}}
local news=read(91,p,at(29))
T.eq(#news,4,"Gym news replaces the city notes")
T.check(news[3]:find("Clay",1,true),"Driftveil Gym news")

p={flags={[0x960]=true},party={{id=498},{id=506}},services={}}
GateBoard.fame(p,at(28,13))
local fame=read(91,p,at(29))
T.check(fame[1]:find("outbreak at",1,true),"outbreak first")
T.check(fame[4]:find("Hilbert",1,true) and fame[4]:find("Tepig",1,true) and fame[4]:find("Lillipup",1,true),
  "Hall of Fame news")
T.check(not read(91,p,at(29,14))[4]:find("Hilbert",1,true),"it lasts one day")

for zone in pairs(field.boardData.places) do
  for day=1,7 do
    for _,line in ipairs(read(zone,{},at(day)) or {}) do
      T.check(#line>0 and not line:find("{",1,true),"finished message in zone "..zone)
    end
  end
end
T.finish()
