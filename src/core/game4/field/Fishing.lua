-- The three rods, after fishing.c and ItemCheckUseFunc_FishingRod. Whether
-- something bites is settled before the cast; the rest is what the player sees
-- and how fast they press A. All times are field updates.
local Records = require("src.core.game4.Records")
local Input = require("src.core.Input")
local Maps = require("src.core.game4.Maps")
local Actors = require("src.core.game4.Actors")
local Roster = require("src.core.game4.battle.Roster")
local Swarm = require("src.core.game4.field.Swarm")
local Wild = require("src.core.game4.battle.Wild")
local Movement = require("src.core.game4.field.Movement")
local Zone = require("src.core.game4.safari.Zone")
local Ids = require("src.mods.gen4.Ids")
local Bites = require("src.mods.gen4.Fishing")
local Fishing = {}
Fishing.__index = Fishing
local floor, min, max = math.floor, math.min, math.max

-- Items 445 to 447: the Old, the Good and the Super Rod.
Fishing.rods = {[445]=1,[446]=2,[447]=3}
-- How long the player has to press A once something bites, for each rod, and
-- what the mood of the Pokémon walking behind adds to it.
local window = {45,30,15}
local moods = {{100,{30,24,12}},{50,{21,18,9}},{10,{15,12,6}},{-9,{9,6,3}}}
-- Its friendship brings more bites, and it may be the one to notice them.
local bonds = {{250,50},{200,40},{150,30},{100,20}}
local mark, bite, cast = 9, 1501, 1615 -- "!", SEQ_SE_DP_DECIDE, SEQ_SE_DP_FW104

-- MetatileBehavior_IsSurfableWater, with the bridge that has water below it.
local water = {}
for _,kind in ipairs({16,17,18,19,20,21,25,42,80,81,82,83,115,120,124}) do water[kind]=true end
local ahead = {up={0,-1},down={0,1},left={-1,0},right={1,0}}

local function band(list,value)
  for _,row in ipairs(list) do if value>=row[1] then return row[2] end end
end

-- Whether the player stands up on a bridge, whose ends are 112, and not on the
-- ground or the water below it.
local function onBridge(world,p)
  local kind=(world:tile(p.map,p.x,p.z) or 0)%256
  if kind==112 then return true end
  if kind<113 or kind>115 or p.travel=="surf" then return false end
  local low=world:height(p.map,p.x,p.z,-0x10000)
  return low==world:height(p.map,p.x,p.z,0x10000) or world:height(p.map,p.x,p.z,p.y)~=low
end

-- What the Bag says when a rod can't be used here (bank and message), or nil.
-- The flags: someone walks along, and the Rocket disguise.
function Fishing.refusal(game)
  local p,world=game.player,game.world
  if p.flags["2401"] then return 10,118 end
  if p.flags["2409"] then return 10,119 end
  local d=ahead[p.dir]
  if not water[(world:tile(p.map,p.x+d[1],p.z+d[2]) or 0)%256] or onBridge(world,p) then return 40,37 end
end

-- The Pokémon that walks behind. On the Bicycle and on the water it is only out
-- of sight, and counts the same.
local function partner(game)
  local p=game.player
  local mon=p.party[Roster.first(p) or 0]
  if not mon or Maps[p.map].noPartner then return end
  return {friendship=mon.friendship or game.cart:member("a/0/0/2",mon.species):byte(19),
    mood=game.followingMon==mon and mon.mood or 0}
end

local rodIds={"OLD_ROD","GOOD_ROD","SUPER_ROD"}
-- What bites, as species and level, or nil.
function Fishing.roll(game,rod,random)
  local p=game.player
  local land=Maps[p.map].land
  if not land then return end
  local with=partner(game)
  local table,hour=Swarm.table(game.cart,p,p.map,Wild.table(game.cart,land)),os.date("*t").hour
  local context={lead=Wild.lead(game),bonus=with and band(bonds,with.friendship),
    safari=Zone.active(p) and p or nil}
  return Bites.cast(game,rodIds[rod],Ids.map(p.map),context.safari and {} or Wild.pool(table,hour,rod),random,
    function() return Wild.fish(game.cart,table,random,hour,rod,context) end,
    function() return Wild.bites(table,random,rod,context) end)
end

-- Lasts until the next field update. Returns whether A has been pressed.
function Fishing:tick()
  local pressed
  coroutine.yield("task",{update=function(_,dt)
    pressed=pressed or Input:wasPressed("a") or self.tapped
      or self.game.player.settings[5]==1 and Input:wasPressed("l")
    self.tapped=nil
    self.clock=self.clock+dt
    if self.clock+1e-8<1/Movement.rate then return false end
    self.clock=self.clock-1/Movement.rate
    return true
  end})
  return pressed
end

-- A touch counts as the A button, like the one on the lower screen.
function Fishing:tap() self.tapped=true end

function Fishing:play(anim) self.anim,self.since=anim,self.game.time end

-- Where the picture is, 0 to 15, some updates after an animation began. The rod
-- goes out with a cast, bobs while something bites and comes back with any end.
function Fishing.frame(anim,ticks)
  if anim=="cast" then return min(15,ticks) end
  if anim=="reel" then return max(0,14-ticks) end
  local n=ticks%40
  return n<5 and 14-n or n<10 and n+6 or 15
end

-- PlayerDraw_UpdateFishing: how the player looks. The pictures with the rod out
-- are drawn off the middle of the tile.
function Fishing:pose(hero)
  if not self.anim or self.game.events.thread~=self.thread then return end
  local frame=Fishing.frame(self.anim,floor((self.game.time-self.since)*Movement.rate+1e-6))
  hero.sprite=self.game.player.sprite==Actors.female and 189 or 188
  hero.frame,hero.runTick=0,frame
  local out=frame>=8
  if hero.dir=="left" then hero.shiftX=out and -5 or 1
  elseif hero.dir=="right" then hero.shiftX=out and 5 or -1
  elseif hero.dir=="down" then hero.shiftZ=out and 6 or 0 end
end

-- From the cast to a message that ends it. Returns the line of bank 40, and
-- true if the Pokémon is on the hook.
function Fishing:cast(found)
  local game,p,random=self.game,self.game.player,self.random
  local pressed
  self:play("cast")
  for n=1,34 do
    pressed=self:tick()
    if n==10 then game:effect(cast) end
  end
  -- The last update of the cast is the first one of the wait.
  local wait=found and random(4)*30 or 120
  while true do
    wait=wait-1
    if pressed then return 51 end
    if wait<=0 then break end
    pressed=self:tick()
  end
  if not found then return 49 end
  local with=partner(game)
  local left=window[self.rod]+(with and band(moods,with.mood) or {0,0,0})[self.rod]
  local odds=with and p.travel~="surf" and band(bonds,with.friendship)
  self:play("bite")
  self.noticed=odds and random(100)<=odds and game:followerVisible() and game.follower or p
  self.noticed.emote=mark
  game:effect(bite)
  while true do
    left=left-1
    if pressed then break end
    if left<=0 then self:tick(); return 50 end
    pressed=self:tick()
  end
  self.noticed.emote=nil
  self:play("reel")
  for _=1,16 do self:tick() end
  return 52,true
end

function Fishing.start(game,item)
  local self=setmetatable({game=game,rod=Fishing.rods[item],clock=0,
    random=game.world.random or math.random},Fishing)
  local events=game.events
  local species,level=Fishing.roll(game,self.rod,self.random)
  game.buffer,game.fishing=nil,self
  events.id=item
  self.thread=coroutine.create(function()
    local line,hooked=self:cast(species~=nil)
    if not hooked then self:play("reel") end
    coroutine.yield("text",game.dialogue:message(40,line))
    if self.noticed then self.noticed.emote=nil end
    self.anim=nil
    for _=1,3 do self:tick() end
    game.fishing=nil
    if hooked then Records.add(game.player,11) end -- src/field/fishing.c:213
    if hooked then game.hooked,events.wild=true,{species,level} end
  end)
  events.thread=self.thread
  events:update(0)
end

return Fishing
