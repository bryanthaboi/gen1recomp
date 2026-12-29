-- Passerby Analytics HQ, Zorua, Meloetta and Keldeo. BLACK_ROM and
-- WHITE_ROM each enable a run of the real scripts in that edition.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black and White surveys and event Pokémon")
local City=require("src.core.game5.script.CityActivities")
local Stage=require("src.core.game5.script.Stage")
local Release=require("src.core.game5.field.Release")
local Serializer=require("src.core.SaveSerializer")
local Script=require("src.core.game5.script.Script")
local Services=require("src.core.game5.Services")
local Inventory=require("src.core.game5.Inventory")

for _,row in ipairs({{0,0},{55,1.5},{110,3},{190,3},{230,1.5},{270,0}}) do
  local x,y=Stage.circle(row[1])
  T.check(math.abs(math.sqrt(x*x+y*y)-row[2])<1e-6,"radius of the dance at tick "..row[1])
end
do
  local ball={start=1,x=2,y=7,height=0,toX=4,toY=5,toHeight=8,flight=8,arc=24}
  T.same({Release.position(ball,1+4/30)},{3,16,6,0},"midflight height includes the arc")
  T.same({Release.position(ball,1+8/30)},{4,8,5,0},"ball lands on its target")
  local t={rank=1,request=12,passed=0,started=123,collected={},votes={}}
  local p={name="Me",trainerId=1,services={survey=t}}
  local partner={name="Peer",trainerId=123,services={answers={["4"]=2,["6"]=1}}}
  City.meet(p,partner)
  T.same(t.collected,{[4]=true,[6]=true},"missing answer left blank")
  t.collected={}
  partner.services.answers["14"]=4
  City.meet(p,partner)
  T.same(t.collected,{[4]=true,[6]=true,[14]=true},"a returning trainer can answer a later request")
  T.check(City.valid(t),"valid answers")
  t.sent={["123/Peer"]="Incomplete"}
  T.check(not City.valid(t),"reject a damaged card message")
  t.sent=nil
  t.votes[14]["123/Peer"]=5
  T.check(not City.valid(t),"reject out-of-range answer")
end

-- Drive the same modal input paths as normal play. Let fades, movement,
-- release effects and the music run on the game clock without skipping.
local function finish(g,choices)
  local seen={pages={}}
  for _=1,14000 do
    assert(not g.scriptError,g.scriptError)
    if not g.script then return seen end
    local mode=g.mode
    local fx=g.field.release
    if fx then seen[fx.kind]=true end
    if g.field.cutin then seen.cutin=true end
    if g.roadTrack and g.roadTrack.circle then
      local c=g.roadTrack.circle
      if c.actor.x>c.x+2.9 and c.actor.lift==64 then seen.dance=true end
    end
    if mode=="name" then
      seen.prompt=g.naming.prompt
      g:press("start")
    elseif mode=="dialogue" or mode=="portrait" or mode=="bag" then
      if mode=="dialogue" then seen.pages[#seen.pages+1]=table.concat(g.page," ") end
      if g.portrait then seen.portrait=g.portrait.id end
      g:press("a")
    elseif mode=="services" or mode=="confirm" then
      if (mode=="confirm" or g.service.box and g.service.box.prompt) and g:printing() then g:press("a") end
      local choice=choices and assert(table.remove(choices,1),"unexpected prompt") or 1
      local current=mode=="services" and g.service.index or g.cursor
      for _=1,math.abs(current-choice) do g:press(current<choice and "down" or "up") end
      g:press("a")
    else g:step(1/60) end
  end
  error("scene did not finish in "..g.mode)
end

local function enter(g)
  g:event(function() assert(Script.enter(g,g.field:zone(g.player.map),true)) end)
  return finish(g)
end

local function talk(g,id,...)
  local p=g.player
  local zone=g.field:zone(p.map)
  local actor=zone.actors[id]
  if actor then p.x,p.y=actor.x,actor.y+1 end
  g:event(function() assert(Script.run(g,zone,actor and actor.script or id,actor)) end)
  return finish(g,select("#",...)>0 and {...} or nil)
end

local function test(version,rom)
  require("src.core.GameVersion").set(version)
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
  file:close()
  local function start(zone,x,y,guest)
    local g=require("src.core.Game5").new(version)
    g:init(cart,{})
    local p=g.player
    p.name,p.stage,p.starter,p.trainerId="Test",6,495,77
    p.party={g.battle.data:mon(134,100)}
    if guest then
      local mon=g.battle.data:mon(guest,50)
      mon.fateful,mon.metLocation,mon.moves=true,guest==251 and 30010 or 1,{{id=1,pp=10}}
      p.party[2]=mon
      if guest==647 then
        for i,id in ipairs({638,639,640}) do p.party[i+2]=g.battle.data:mon(id,50) end
      end
    end
    g:place({map="zone:"..zone,x=x,y=y,dir="up"})
    return g,p,enter(g)
  end

  local g,p=start(47,5,7)
  T.eq(talk(g,1).portrait,570,"the child's Zorua portrait")
  T.eq(#p.party,1,"no Zorua without Celebi")
  g,p=start(47,4,7,251)
  Inventory.add(p,1,1)
  Inventory.add(p,4,3)
  local seen=talk(g,0)
  T.check(seen.open and seen.reveal and seen.close,"Celebi interrupts the disguise")
  local mon=assert(p.party[3])
  T.same({mon.id,mon.level,mon.gender,mon.ball},{570,10,0,1},"Zorua in selected ball")
  T.check(mon.metOn and mon.metLocation==g.field:zone(p.map).place,"gift records place and date")
  T.eq(Inventory.count(p,1),0,"the chosen ball is consumed")
  T.eq(p.party[2].metLocation,30011,"Celebi cannot trigger a second event")

  g,p=start(53,5,5,648)
  seen=talk(g,0)
  T.check(seen.open and seen.dance and seen.cutin and seen.close,"Meloetta dances and remembers")
  T.eq(p.party[2].moves[2].id,547,"Relic Song")
  T.check(not g.field.release and not g.field.cutin and not g.roadTrack,"clear stage effects")
  g,p,seen=start(346,30,49,647)
  T.check(seen.open and seen.close,"the swords of justice appear and return")
  T.eq(p.party[2].moves[2].id,548,"Secret Sword")
  for _,a in ipairs(g.field:actors(p)) do T.check(a.id>3,"departed party member "..a.id) end
  T.check(Services.valid(p,g.battle.data,g.field),"visit can be saved")
  p.services.removed.ids[1]=false
  T.check(not Services.valid(p,g.battle.data,g.field),"damaged visit refused")
  p.services.removed.ids[1]=true
  enter(g)
  T.eq(p.services.removed,nil,"a new visit starts over")

  g,p=start(42,8,6)
  talk(g,0,1,2,1,1)
  local survey=p.services.survey
  T.eq(survey.rank,1,"statistician recruited")
  T.eq(survey.request,1,"timed version survey")
  T.check(table.concat(talk(g,13).pages," "):find("C rank",1,true),"report board displays rank")
  talk(g,0,3,2)
  T.eq(survey.request,1,"timed survey not ready")
  local partner={version=version,trainerId=78,name="Other"}
  partner.services={survey={sent={["77/Test"]="Cheers!"}}}
  City.meet(p,partner)
  T.check(table.concat(talk(g,13).pages," "):find("Number of times thanked: 1",1,true),"board reads thanks from saved cards")
  partner.services=nil
  local copy=assert(Serializer.decode(Serializer.encode(survey)))
  T.same(copy,survey,"in-progress request round-trips")
  p.services.survey,survey=copy,copy
  p.clock.offset=7200
  local result=table.concat(talk(g,0,3).pages," ")
  local name=version=="white" and "White" or "Black"
  T.check(result:find("have Pokémon "..name.." Version.",1,true),"report names the winning version")
  T.check(survey.request==0 and p.flags[0xc3],"timed survey reported")
  T.eq(Inventory.count(p,3),1,"survey reward")
  talk(g,1,1)
  talk(g,2,1)
  T.same({survey.greeting,survey.thanks},{"Hello!","Thanks!"},"phrase editors retain their defaults")
  talk(g,10)
  T.check(survey.hobby==1 and p.services.answers["25"]==1 and p.services.answers["27"]==1,
    "the first and last questionnaires store the trainer's answers")
  T.eq(Inventory.count(p,31),1,"all questionnaires earn Soda Pop")
  talk(g,0,1,1,1,1)
  T.eq(survey.request,24,"head-count survey")
  for id=78,81 do partner.trainerId=id City.meet(p,partner) end
  talk(g,0,3,2)
  T.eq(survey.request,24,"repeat contact does not double-count")
  partner.trainerId=82
  City.meet(p,partner)
  talk(g,0,3)
  T.check(survey.request==0 and p.flags[0xc2] and Inventory.count(p,3)==2,"five people complete the request")
  T.check(Services.valid(p,g.battle.data,g.field),"survey save accepted")
  survey.rank=6
  T.check(not Services.valid(p,g.battle.data,g.field),"invalid survey rank refused")
end

for _,version in ipairs({"black","white"}) do
  local rom=os.getenv(version:upper().."_ROM")
  if rom and rom~="" then test(version,rom) end
end
T.finish()
