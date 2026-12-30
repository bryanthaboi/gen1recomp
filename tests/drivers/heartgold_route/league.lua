-- Phases: elite champion
-- The Pokémon League: the Elite Four one after the other, then Lance, up to
-- the door of the Hall of Fame. Starts in the lobby and leaves a save in
-- Lance's room, before the battle. A loss to the four starts it all over.
local THREE,LOBBY,LANCE,HALL=179,300,305,306
local Inventory=require("src.core.game4.Inventory")
-- What there is to drink, from the smallest up, and how much it gives back.
local drinks={{17,20},{26,50},{30,50},{31,60},{32,80},{33,100},{25,200},{24,999},{23,999}}
local four={
  {map=301,trainer=245,z=11,name="will"},
  {map=302,trainer=247,z=12,name="koga"},
  {map=303,trainer=418,z=11,name="bruno"},
  {map=304,trainer=246,z=11,name="karen"},
}

return function(game,P)
  local p,walk=P.player,P.walk
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function flag(id) return p.flags[tostring(id)]==true end
  local function rest() walk(LOBBY,6,21,"up") end
  -- One Pokémon alone runs out of PP long before Lance does. Sudowoodo from
  -- Route 36 takes its share, and its rocks are what his team fears.
  local function second()
    for i,mon in ipairs(p.party) do if mon.species==185 then return i end end
  end
  local function train(first,other)
    P.train(first,THREE,38,15,60,rest)
    local member=second()
    if not member or p.party[member].level>=other then return end
    P.lead(member)
    P.train(other,THREE,38,15,60,rest)
    P.lead(member)
  end
  -- There is no nurse between the rooms: drink until no more than a fifth of
  -- the HP is missing. One drink that does it all is best.
  local function treat(member)
    local mon=p.party[member]
    if mon.hp<=0 and Inventory.count(p,28)>0 then P.treat(28,member) end
    for _=1,8 do
      local missing=mon.maxHp-mon.hp
      if mon.hp<=0 or missing*5<=mon.maxHp then return end
      local pick
      for _,d in ipairs(drinks) do
        if Inventory.count(p,d[1])>0 then
          pick=d[1]
          if d[2]>=missing then break end
        end
      end
      if not pick then return end
      P.treat(pick,member)
    end
  end
  local function drink()
    treat(1)
    if second() then treat(second()) end
  end
  -- Through the door ahead. The steps behind it are part of the scene.
  local function on(x,z)
    walk(p.map,x,z)
    local map=p.map
    P.press("up")
    assert(p.map==map+1,"The door leads to map "..p.map)
  end
  local function prepare()
    rest()
    P.stock(LOBBY,16,21,"up",{drinks=16,cures={},revive=true})
    rest()
  end
  -- Through the four rooms. Returns false after a loss.
  local function gauntlet()
    walk(LOBBY,11,9,"up")
    P.shot("door")
    on(11,8)
    for _,room in ipairs(four) do
      assert(P.at(room.map,6,16),"Inside "..room.name.."'s room")
      P.shot(room.name)
      drink()
      P.losing=true
      walk(room.map,6,room.z,"up")
      P.losing=nil
      assert(P.log[#P.log]==room.trainer,"The battle with "..room.name)
      if P.lost then return false end
      P.shot(room.name.."_beaten")
      on(6,3)
    end
    return true
  end
  -- Stronger next time, on what lives in Victory Road.
  local function again(try)
    print("lost to",P.log[#P.log],"try",try)
    assert(try<5 and P.at(LOBBY,6,21),"The Pokémon League is too strong")
    train(p.level+3,second() and p.party[second()].level+3)
    prepare()
  end
  local function climb()
    for try=1,5 do
      if gauntlet() then return end
      again(try)
    end
  end
  -- Lance, up to the door of the Hall of Fame: what comes behind it ends the
  -- game's day. Stops with the player there and the scene still going on.
  function P.champion()
    for try=1,5 do
      P.losing=true
      local fight=coroutine.create(function() P.trigger(LANCE,6,10) end)
      while p.map~=HALL and coroutine.status(fight)~="dead" do
        local ok,why=coroutine.resume(fight)
        assert(ok,why)
        P.tick()
      end
      P.losing=nil
      assert(P.log[#P.log]==244,"Lance")
      if p.map==HALL then return end
      again(try)
      climb()
      walk(LANCE,6,11)
      drink()
    end
  end
  -- Earthquake, Rock Slide and what else beats most of them (P.keep in pilot).
  for _,move in ipairs({157,53,284}) do P.keep[move]=true end
  local phases={}
  phases.elite={needs=function()
    assert(p.map==LOBBY and p.badges>=8,"In the lobby of the Pokémon League")
  end,run=function()
    train(64,54)
    prepare()
    climb()
  end,after=function()
    assert(P.at(LANCE,6,22),"In Lance's room")
  end}
  -- Nobody can save behind that door by hand, so this saves before the battle.
  phases.champion={unsaved=true,needs=phases.elite.after,run=function()
    walk(LANCE,6,11)
    drink()
    P.shot("throne")
    P.save()
    P.champion()
  end,after=function()
    assert(var(0x411A)==1 and not flag(593),"Professor Oak waits at the harbour")
  end}
  return phases
end
