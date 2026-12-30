-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/field_music_test.lua
local T=require("tests.harness").suite("HeartGold field music")
local Events=require("src.core.game4.field.Events")
local Script=require("src.core.game4.field.Script")
local Movement=require("src.core.game4.field.Movement")

local function words(...)
  local out={}
  for _,n in ipairs({...}) do out[#out+1]=string.char(n%256,math.floor(n/256)) end
  return table.concat(out)
end

-- A single event in the local script table, no audio device or UI needed.
local function fixture(body,cart)
  local log,audio={},{}
  function audio:play(id) log[#log+1]=id end
  function audio:stopMusic() log[#log+1]="stop" end
  function audio:fadeMusic(target,frames,fromZero)
    log[#log+1]={target,frames,fromZero}
    return not self.muted
  end
  function audio:fanfare(id)
    log[#log+1]="jingle"..id
    self.active=not self.muted
  end
  function audio:fanfarePlaying() return self.active end
  local game={audio=audio,world={objects=function() return {} end},player={map=63,sprite=0,vars={},flags={},trainers={}},
    cart=cart or {member=function(_,path,id)
      if path=="a/0/5/5" then return string.char(0,id==43 and 79 or 69) end
      return words(0,0)..body..words(2)
    end},dialogue={message=function(_,bank,id) return bank.."/"..id end}}
  function game:effect(id) log[#log+1]="se"..id end
  function game:say(text) self.dialog=text;return text end
  local events=Events.new(game)
  events.data={conditions={}}
  game.events=events
  return events,game,log
end

local fade=words(80,1067,84,0,30,81,0,82,85,6)
local ev,g,log=fixture(fade)
ev:begin(1)
T.same(log,{1067,{0,30,false}},"play Oak's cue then begin fading")
ev:update(29/Movement.rate)
T.eq(#log,2,"stop waits for fade")
ev:update(1.1/Movement.rate)
T.same(log,{1067,{0,30,false},"stop",63,{127,6,true}},"stop, restore the map and fade in")
ev:update(6/Movement.rate)
T.check(not ev.thread,"fade completes in field ticks")
ev,g,log=fixture(fade)
g.audio.muted=true
ev:begin(1)
T.check(not ev.thread and not ev.timer,"muted music creates no fade delay")

ev,g,log=fixture(words(45)..string.char(1)..words(78,1187,79,80,1066))
ev:begin(1)
T.same(log,{"jingle1187"},"starter jingle uses fanfare player")
T.eq(g.dialog,"545/1","pending reward message appears during music")
g.dialog=nil
ev:update(0)
ev:update(8)
T.eq(#log,1,"script waits while fanfare is playing")
g.audio.active=false
ev:update(0)
T.eq(log[2],1066,"resume when fanfare finishes")
T.check(not ev.thread,"no second copy of the message")

ev,g,log=fixture(words(487,1))
ev:begin(1)
T.eq(log[1],"se1533","a ball lands on the machine")
ev:update(14/Movement.rate)
T.eq(log[2],"jingle1183","Pokémon Center recovery music")
ev:update(5)
T.check(ev.thread,"healing waits for machine music")
g.audio.active=false
ev:update(0)
T.check(not ev.thread,"recovery completes")
ev,g,log=fixture(words(78,1189,79))
g.audio.muted=true
ev:begin(1)
T.check(not ev.thread and not ev.waitFanfare,"muted badge jingle has no wait")

ev,g,log=fixture(words(45)..string.char(0)..words(30,0x11B,78,1418,79))
g.audio.muted=true
ev:begin(1)
g.dialog=nil
ev:update(0)
T.eq(g.unlock.slot,3,"Bag button reveal")
T.eq(ev.timer,57/Movement.rate,"visual timing is independent of audio")

ev,g,log=fixture(words(218,43))
local sage={id=4,trainer=43,dir="right",x=5,z=8}
ev:begin(1,sage)
T.same(log,{1110,63},"Sprout Tower encounter cue then map music restored")
ev,g,log=fixture(words(218,29))
ev:begin(1)
T.eq(log[1],1108,"Bird Keeper theme for direct interaction")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  -- The standard scripts in bank 3 select the companion according to
  -- the player's gender, and share a fade/stop/reset sequence.
  for _,cue in ipairs({{2029,1161,0},{2029,1160,97},{2031,1088},{2070,1089},
      {2036,1086},{2037,1087},{2067,1164}}) do
    ev,g,log=fixture(nil,cart)
    g.player.sprite=cue[3] or 0
    Script.new(g):execute(cue[1])
    T.same(log,{"stop",cue[2]},"temporary theme "..cue[1])
  end
  for _,id in ipairs({2030,2032,2038,2068,2071}) do
    ev,g,log=fixture(nil,cart)
    local finish=coroutine.create(function() Script.new(g):execute(id) end)
    local ok,action,seconds=coroutine.resume(finish)
    T.check(ok and action=="wait" and seconds==1,"full fade "..id)
    assert(coroutine.resume(finish))
    T.same(log,{{0,30,false},"stop",63},"map music restored "..id)
  end
  -- field_bgm.c, sTrainerEncounterMusicParam (both regions agree here).
  -- Listed by trainer and checked against the class stored in the ROM.
  local cues={}
  local function theme(class,id,zone,...)
    for _,trainer in ipairs({...}) do cues[trainer]={class=class,id=id,zone=zone} end
  end
  -- Route 32, Union Cave and Route 33 ("south")
  theme(2,1108,"south",49,56)          -- Youngster
  theme(4,1108,"south",26)             -- Camper
  theme(5,1113,"south",27)             -- Picnicker
  theme(9,1115,"south",384,25,61)      -- Hiker
  theme(11,1115,"south",60,18,57)      -- Fisherman
  theme(64,1115,"south",319,390)       -- Firebreather
  theme(68,1109,"south",23)            -- Poké Maniac
  theme(69,1108,"south",383)           -- Bird Keeper
  -- Slowpoke Well B1F, Azalea Gym and Route 34 ("azalea")
  theme(55,1112,"azalea",101,12)       -- Team Rocket M
  theme(62,1112,"azalea",13)           -- Team Rocket F
  theme(6,1108,"azalea",68,67,69)      -- Bug Catcher (Azalea Gym)
  theme(8,1113,"azalea",10)            -- Twins Amy & Mimi (2 objects)
  theme(2,1108,"azalea",62,64)         -- Youngster (Route 34)
  theme(5,1113,"azalea",65)            -- Picnicker (Route 34)
  theme(38,1114,"azalea",6)            -- Policeman Keith (Route 34)
  theme(4,1108,"azalea",66)            -- Camper Todd (Route 34)
  theme(20,1115,"azalea",409)          -- Pokéfan M Brandon (Route 34)
  -- Goldenrod Gym ("goldenrod")
  theme(3,1113,"goldenrod",22,71)      -- Lass
  theme(36,1107,"goldenrod",5,70)      -- Beauty
  -- Route 35, National Park and Route 36 ("park")
  theme(5,1113,"park",77,76)           -- Picnicker
  theme(4,1108,"park",75,74)           -- Camper
  theme(69,1108,"park",72)             -- Bird Keeper
  theme(64,1115,"park",388)            -- Firebreather
  theme(6,1108,"park",78)              -- Bug Catcher
  theme(31,1109,"park",7)              -- Juggler
  theme(38,1114,"park",80)             -- Policeman
  theme(60,1108,"park",178,24)         -- Schoolboy
  theme(3,1113,"park",184)             -- Lass
  theme(20,1115,"park",181)            -- Pokéfan M
  theme(21,1107,"park",182)            -- Pokéfan F
  theme(49,1108,"park",395)            -- Psychic
  -- Route 37, the Burned Tower and Ecruteak Gym ("ecruteak")
  theme(8,1113,"ecruteak",81)          -- Twins Ann & Anne (2 objects)
  theme(49,1108,"ecruteak",386)        -- Psychic
  theme(36,1107,"ecruteak",679,680)    -- Beauty
  theme(64,1115,"ecruteak",281,282)    -- Firebreather
  theme(82,1110,"ecruteak",494,89,493,46) -- Medium
  local archive=require("src.core.game4.audio.Archive").new(cart:readSound())
  local Sequence=require("src.core.game4.audio.Sequence")
  for _,id in ipairs({1021,1022,1023,1030,1031,1032,1033,1065,1068,1073,1075,1076,1107,
      1108,1109,1110,1112,1113,1114,1115,1118,1119,1120,1124,1127,1131}) do
    local seq,left,right,peak=Sequence.new(archive,id),{},{},0
    for _=1,8 do
      for i=1,4096 do left[i],right[i]=0,0 end
      seq:render(left,right,4096)
      for i=1,4096 do peak=math.max(peak,math.abs(left[i]),math.abs(right[i])) end
    end
    T.check(peak>0.001,"sequence "..id.." is audible")
  end
  local world=require("src.core.game4.World").new(cart)
  local first=require("tests.gen4.support.regions").first
  local count,zones=0,{}
  for map in pairs(world.names) do
    for _,actor in ipairs(world:allObjects(map)) do
      if actor.trainer then
        if first(map) then count=count+1 end
        ev,g,log=fixture(nil,cart)
        g.player.map=map
        ev.eyes={{actor=actor,dir=actor.dir,distance=1},kind=0}
        ev:begin(3739,actor)
        local tower=map==110 or map==155 or map==156
        local cue=cues[actor.trainer]
        if cue then
          zones[cue.zone]=(zones[cue.zone] or 0)+1
          T.eq(cart:member("a/0/5/5",actor.trainer):byte(2),cue.class,"class of trainer "..actor.trainer)
        end
        if cue or first(map) then
          T.eq(log[1],cue and cue.id or tower and 1110 or 1108,"sight cue for trainer "..actor.trainer)
        else
          T.check(type(log[1])=="number","some sight cue for trainer "..actor.trainer.." on map "..map)
        end
      end
    end
  end
  T.eq(zones.south,14,"every trainer from Route 32 to Route 33 has a sight line")
  T.eq(zones.azalea,14,"every trainer from Slowpoke Well through Route 34 has a sight line")
  T.eq(zones.goldenrod,4,"every trainer in Goldenrod Gym has a sight line")
  T.eq(zones.park,15,"every trainer from Route 35 to Route 36 has a sight line")
  T.eq(zones.ecruteak,11,"every trainer from Route 37 to Ecruteak Gym has a sight line")
  T.eq(count-14-14-4-15-11,12,"all trainer sight lines through Violet Gym")
end
T.finish()
