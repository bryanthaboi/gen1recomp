-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ilex_event_test.lua
-- The shrine in Ilex Forest: the Spiky-eared Pichu that comes to one of an
-- event, and the way back in time with Celebi, to the end or to a defeat.
local T=require("tests.harness").suite("HeartGold shrine")
local check,eq,same=T.check,T.eq,T.same
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Event=require("tests.gen4.support.event_run")
Event.open("sinjoh","viridian")
local EventMons=require("src.core.game4.EventMons")
local Shiny=require("src.core.game4.battle.Shiny")
local TimeTravel=require("src.core.game4.field.Legend.TimeTravel")
local FOREST,ROUTE22,ROOM=117,27,298

local function pichu(extra)
  local mon=Event.mon(cart,172,30,{fateful=true,otId=4000,ot="GAME"})
  mon.pid=Shiny.personality(4000)
  for k,v in pairs(extra or {}) do mon[k]=v end
  return mon
end

-- Who counts as one.
do
  local p={trainerId=1,party={pichu(),pichu({species=25}),pichu({fateful=false}),pichu({pid=0x12340000}),pichu({species=39})}}
  local answers={}
  for i=1,5 do answers[i]=EventMons.trigger(p,0,i-1) end
  same(answers,{true,true,false,false,false},"a Pichu of an event with the other colors")
  p.party={Event.mon(cart,251,50,{fateful=true}),Event.mon(cart,251,50)}
  same({EventMons.trigger(p,3,0),EventMons.trigger(p,3,1)},{true,false},"a Celebi of an event")
end

-- The number of the Spiky-eared one follows from the Trainer's.
for _,trainer in ipairs({0,1,255,4660,12345,65535}) do
  local pid=EventMons.personality(trainer,127,4,1,0)
  check(pid>=0 and pid<4294967296 and pid%25==4 and pid%256<127 and pid%2==0 and not Shiny.check(trainer,pid),
    "Naughty, a girl, Static and never shiny for "..trainer)
end

-- The way through time by the tick.
do
  local game={player={map=FOREST,x=16,z=56},follower={x=17,z=56},world={height=function() return 0 end,
    camera=function() return 4 end}}
  local travel=TimeTravel.start(game)
  eq(#travel:models(),0,"white first")
  travel:update(4/30)
  check(not game.follower.hidden,"the partner is there until all is white")
  travel:update(1/30)
  same({game.follower.hidden,#travel:models(),travel:models()[1].tick,travel:models()[1].x},{true,1,0,280},"then the model")
  travel:update(6/30)
  eq(travel:models()[1].tick,1,"it moves once the light is gone")
  eq(travel.roll,nil,"level at first")
  travel:update(32/30)
  local small=travel.roll
  check(small and small>0 and small<0.1,"then the picture begins to turn")
  travel:update(89/30)
  check(math.abs(math.abs(travel.roll)-math.pi)<1e-6,"upside down in the middle")
  travel:update(200/30)
  eq(travel.roll,nil,"and level at the end")
  travel:stop()
  eq(game.world.legend,nil,"over")
end

if not Event.hooked() then
  print("The scripts wait for the shared files (branch requests)")
  T.finish()
  return
end

local nobody={[0x29B]=true,[0x29C]=true,[0x301]=true,[0x302]=true,[0x303]=true,[0x310]=true,[0x311]=true}
local function start(mons,opts)
  opts=opts or {}
  opts.flags=opts.flags or {}
  for id,on in pairs(nobody) do if opts.flags[id]==nil then opts.flags[id]=on end end
  return Event.start(cart,mons,FOREST,16,57,"up",opts)
end

-- With room for it.
do
  local r=start({pichu()})
  r:walk(FOREST,16,56,"up")
  eq(r:said(),"115/38 115/46 115/47 115/48 115/49 115/39 115/43 115/52 115/44 115/53 115/40 115/45 115/54 115/51","the Pichu")
  local mon=r.p.party[2]
  same({mon.species,mon.form,mon.level,mon.item,mon.ball,mon.gender,mon.pid%25},{172,1,30,300,4,1,4},"what it is like")
  same(mon.moves,{270,344,207,220},"what it knows")
  same({mon.metLocation,mon.nickname},{214,"Silver"},"where it's from")
  same({r:var(0x412B),r:shown(14),r:shown(15)},{2,false,false},"they are gone")
  check(r:continue(),"saved")
  r:walk(FOREST,16,56,"up")
  eq(r:said(),"115/28","once")
end

-- Without room they wait at the shrine.
do
  local party={pichu()}
  for i=2,6 do party[i]=Event.mon(cart,16,5) end
  local r=start(party)
  r:walk(FOREST,16,56,"up")
  check(r:said():match("115/43 115/50$"),"no room")
  same({r:var(0x412B),#r.p.party},{1,6},"it stays")
  check(r:continue(),"saved")
  r:load(r.p)
  same({r.w:object(FOREST,15).x,r.w:object(FOREST,15).z,r.w:object(FOREST,14).z},{15,58,59},"both wait")
  r:walk(FOREST,15,57,"down")
  eq(r:said(),"115/50","the old man still sees no room")
  r:walk(FOREST,16,59,"left")
  eq(r:said(),"115/43 115/42","nor Pichu")
  r.p.party[6]=nil
  r:talk("left")
  check(r:said():match("^115/43 115/52 115/44 115/53 115/40"),"now it comes along")
  same({#r.p.party,r.p.party[6].form,r:var(0x412B)},{6,1,2},"it does")
end

local function celebi() return Event.mon(cart,251,50,{fateful=true,otId=60720,ot="GAMESTP"}) end
do
  local r=start({celebi()})
  r:walk(FOREST,16,56,"up")
  eq(r:said(),"115/28","not before Team Rocket has left the Radio Tower")
  r=start({Event.mon(cart,251,50)},{flags={[0xC6]=true}})
  r:walk(FOREST,16,56,"up")
  eq(r:said(),"115/28","not with any Celebi")
end

for _,case in ipairs({{0,"won"},{97,"lost"},{97,"won",true}}) do
  local sprite,how,fainted=case[1],case[2],case[3]
  local name=how.." "..sprite..": "
  local party={celebi(),Event.mon(cart,16,5)}
  local r=start(party,{sprite=sprite,flags={[0xC6]=true}})
  if how=="lost" then r.lose[700]=true end
  -- Celebi can have fainted by the time Giovanni is beaten.
  local challenge=r.game.challenge
  function r.game.challenge(...)
    if fainted then party[1].hp=0 end
    return challenge(...)
  end
  local travels,begin=0,TimeTravel.start
  function TimeTravel.start(game) travels=travels+1 return begin(game) end
  r:walk(FOREST,16,56,"up")
  TimeTravel.start=begin
  eq(travels,3,name.."three ways through time")
  eq(r.battles[700],1,name.."Giovanni")
  local said=r:said()
  check(said:find("360/2 360/8 360/3 360/9 360/4 360/10 360/5 360/6 360/7",1,true),name.."the past of the rival")
  check(said:find("131/2 131/3 131/"..(how=="lost" and 6 or 4),1,true),name.."what Giovanni says: "..said)
  check(said:find(sprite==0 and "115/57" or "115/56",1,true)==1,name.."the friend")
  eq(said:find("131/2[2-5]")~=nil,fainted==true,name.."a rest for Celebi")
  if fainted then check(party[1].hp==nil or party[1].hp>0,name.."it is well again") end
  same({r.p.map,r:var(0x40FE),r:shown(16),r:flag(0x178)},{FOREST,how=="lost" and 0 or 5,false,how=="lost"},name.."back home")
  check(r.w.legend==nil and r.blackouts==0,name.."nothing left over")
  check(r:continue(),name.."saved")
  r:walk(FOREST,16,56)
  r.lose[700]=nil
  r:talk("up")
  eq(r.battles[700],how=="lost" and 2 or 1,name.."again only after a defeat")
end

T.finish()
