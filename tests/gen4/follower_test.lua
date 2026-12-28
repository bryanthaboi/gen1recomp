local T = require("tests.harness").suite("HeartGold follower")
local Events = require("src.core.game4.field.Events")
local Follower = require("src.core.game4.field.Follower")
local Dialogue = require("src.core.game4.Dialogue")
local function noop() end
local f = {x=10, z=10, dir="right"}
local egg = {egg=true, species=175, hp=1}
local mon = {species=155, nickname="Sparky", level=5, hp=20, maxHp=20, friendship=70}
local p = {
  name="ETHAN", x=11, z=10, map=33, dir="left", starter=155, flags={}, vars={},
  party={{species=16,hp=0,friendship=255}, egg, mon},
}
local tile,cry = 0,nil
local game = {
  player=p, follower=f, effect=noop,
  world={tile=function() return tile end,objects=function() return {} end},
  audio={play=noop,cry=function(_,id) cry=id end},
}
local events=Events.new(game)
events.data={background={},conditions={}}
game.events=events
local rng = math.random
math.random = T.rng.fixed(1)
Follower.step(game)
T.eq(game.followingMon,mon,"lead skips fainted Pokémon and Eggs")
T.eq(mon.nature,0,"nature chosen for a legacy party record")
mon.pid,mon.nature,game.followingMon=77,nil,nil
Follower.step(game)
T.eq(mon.nature,2,"traded Pokémon keep their personality")
mon.mood,p.friendshipSteps = -4,127
Follower.step(game)
T.eq(mon.mood,-3,"walking settles mood")
T.eq(mon.friendship,71,"walking friendship check after 128 steps")
T.eq(p.party[1].friendship,255,"friendship capped")
T.eq(egg.friendship,nil,"Egg excluded")
mon.mood=4
Follower.step(game)
T.eq(mon.mood,3,"positive mood also returns toward neutral")
math.random = rng

local path = os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  game.cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  game.dialogue=Dialogue.new(game.cart)
  local function interact(answer)
    local messages,prompt,emote={},false,nil
    function game:say(msg,done,ask)
      assert(msg and #msg>0,"empty follower dialogue")
      messages[#messages+1]=msg
      self.dialog,self.after=msg,done
      prompt=prompt or ask
    end
    assert(events:talk())
    local id = events.id
    for _=1,512 do
      if game.dialog then
        game.dialog=nil
        game.after(answer)
      end
      emote=f.emote or emote
      events:update(1/60)
      if not events.thread then break end
    end
    assert(#messages>0 and not events.thread and not f.talking and not f.emote)
    assert(f.x==10 and f.z==10 and not f.facing and not f.jump)
    return id, prompt, messages, emote
  end
  math.random=T.rng.fixed(1)
  mon.status="poison"
  local id,prompt,lines,emote=interact(true)
  T.eq(id,472,"status overrides local reactions")
  T.check(lines[1]:find(mon.nickname,1,true),"uses nickname")
  T.eq(emote,12,"poison bubble")
  T.eq(cry,mon.species,"cry of the visible lead")
  mon.status,mon.friendship,mon.mood=nil,100,0
  id,prompt,lines=interact(true)
  T.check(id==60 and prompt and #lines==2 and mon.mood==80,"yes answer applies follow-up")
  mon.mood=0
  local _,_,other=interact(false)
  T.check(lines[2]~=other[2] and mon.mood==0,"no answer runs a different script")
  tile,mon.friendship=2,70
  T.eq(interact(false),449,"tall grass reaction")
  p.map,mon.nature=35,4
  local function forceRule(index)
    local count=0
    math.random=function() count=count+1;return count==index and 1 or 100 end
    return interact(true)
  end
  id,prompt,lines=forceRule(41)
  T.check(id==1018 and #lines==2 and mon.shinyLeaves==1 and p.flags["2460"],"Route 31 Shiny Leaf")
  mon.mood=0
  T.neq(forceRule(41),1018,"no duplicate leaves")
  p.map,p.flags["332"],tile=67,true,0
  mon.friendship,mon.mood=100,0
  id,prompt,lines=forceRule(34)
  T.check(id==934 and prompt and #lines==3 and p.accessories["26"]==1,"accept accessory")
  p.accessories["26"],mon.mood=9,0
  local _,_,full=forceRule(34)
  T.check(full[3]~=lines[3] and p.accessories["26"]==9,"full Fashion Case")
  math.random=rng
  local count=0
  for map in pairs(require("src.core.game4.World").names) do
    p.map=map
    for i=1,12 do
      tile=i%2==0 and 0 or 2
      mon.mood,mon.friendship=i*20-120,i*20
      interact(i%3==0)
    end
    count=count+1
  end
  T.check(count>=34,"event loop resumes on every supported map")
  -- Where the partner may come out. 60 is New Bark Town, 61 the lab, 111 to
  -- 340 the Bell Tower and its roof.
  local species=mon.species
  for _,row in ipairs({{155,60,true},{155,61,true},{155,111,true},{155,340,false},{155,341,true},
      {208,60,true},{208,61,false},{208,111,true},{50,60,true},{50,111,false},{51,341,false},{249,216,false}}) do
    mon.species=row[1]
    T.eq(Follower.allowed(game,row[2]),row[3],"species "..row[1].." on map "..row[2])
  end
  mon.species=species
end
T.finish()
