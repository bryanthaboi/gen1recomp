-- FieldSystem_FollowMonInteract. Pick an interaction from the cartridge's
-- rule tables, then run its movements, dialogue and optional yes/no branch
-- on the same event coroutine as regular map scripts.
local DSHooks=require("src.mods.DSHooks")
local Binary = require("src.import.gen5.Binary")
local Inventory = require("src.core.game4.Inventory")
local Aprijuice = require("src.core.game4.Aprijuice")
local Actors = require("src.core.game4.Actors")
local Forms = require("src.core.game4.Forms")
local Maps = require("src.core.game4.Maps")
local Species = require("src.core.game4.Species")
local Stats = require("src.core.game4.pokeathlon.Stats")
local Roster = require("src.core.game4.battle.Roster")
local bit = require("bit")
local Sound = require("src.core.game4.field.Sound")
local Runtime=require("src.mods.Runtime")
local DSWorld=require("src.mods.DSWorld")
local Follower = {}
local floor, min, max = math.floor, math.min, math.max
local dirs = {"up","down","left","right"}
local facing = {right=1,left=2,up=3,down=4}
local status = {poison=5,toxic=5,sleep=8,burn=2,freeze=3,paralyze=4}
local types = {[0]=1,7,10,8,9,13,12,14,17,0,2,3,5,4,11,6,15,16}
local pockets = {4,2,1,7,6,5,3,0}
local natureGroup = {[0]=4,5,4,4,1,4,3,2,1,2,5,6,3,1,1,3,6,3,5,6,2,2,1,3,6}
-- MetatileBehavior_CanGenerateWalkingEncounters, also those kinds no map has.
local ground = {[2]=true,[3]=true,[5]=true,[8]=true,[11]=true,[16]=true,[18]=true,[21]=true,[37]=true,[42]=true,
  [114]=true,[119]=true,[123]=true,[166]=true,[167]=true}
-- The place name, also used by the rules.
local function section(map) return Maps[map] and Maps[map].section end

local function signed(b) return b < 128 and b or b-256 end

local function lead(game)
  local p = game.player
  local i = p.party and Roster.first(p)
  if not i then return end
  local mon = p.party[i]
  if game.followingMon ~= mon then
    game.followingMon = mon
    mon.mood = 0
    -- Older party records lack a personality. Roll a nature only once,
    -- preserving the personality of a traded Pokémon.
    mon.nature = mon.nature or (mon.pid and mon.pid%25) or math.random(25)-1
  end
  return mon
end

-- Its record in a/1/4/1: byte 2 says whether it is a very big one, and byte 3
-- has a high half for those that don't leave the ground. Women have none of
-- their own, and what a map lets in goes by the species alone.
local function size(game,mon,byte,form)
  return game.cart:member("a/1/4/1",Actors.follower(mon.species,form)-427):byte(byte)
end

-- FollowMon_GetPermissionBySpeciesAndMap. Some maps let no partner out, most
-- buildings none of the very big ones (the second byte of a/1/4/1), and
-- Diglett and Dugtrio can't dig through the floors of the Bell Tower.
local BELL_TOWER=205
-- FollowMonObject_IsLarge, for the Pokémon that walks behind the player.
function Follower.large(game)
  local mon=game.player.party[Roster.first(game.player) or 0]
  return mon~=nil and size(game,mon,2,mon.form)~=0
end

local function fits(game,map)
  local p,row=game.player,Maps.all[map]
  local mon=p.party and p.party[Roster.first(p) or 1]
  if not row or row.noPartner then return false end
  if not mon then return true end
  if (mon.species==50 or mon.species==51) and row.section==BELL_TOWER then return false end
  return row.tallPartner or size(game,mon,2)==0
end

local answers=setmetatable({},{__mode="k"})
function Follower.allowed(game,map)
  local allowed=fits(game,map)
  if not (allowed and Runtime.wantsHook("world.follower.spawn") and DSWorld.live(game)) then return allowed end
  local p=game.player
  local key=table.concat({map,p.map,p.x,p.z},"/")
  local known=answers[game]
  if not known or known.key~=key then
    known={key=key}
    answers[game]=known
    known.result=Runtime.call("world.follower.spawn",function() return true end,game,
      {player=p,map={id=DSWorld.mapId(game,map)}})
  end
  return known.result and true or false
end

-- FollowMon_GetHopHeight: down a ledge it takes two quick hops during the
-- player's next step, which lasts so many ticks. Some never leave the ground.
local hops={[4]={0,8,12,8},[8]={0,6,8,10,12,10,8,6},[16]={0,6,8,8,10,10,12,12,12,12,12,10,10,8,8,6}}
function Follower.hop(game,mon,tick,ticks)
  local row=hops[floor(ticks+0.5)]
  if not row or size(game,mon,3,mon.form)>=16 then return nil end
  return row[min(#row,floor(tick+1e-6)+1)]
end

-- ScrCmd_FollowMonFacePlayer: it turns to whoever speaks to it. A very big one
-- stays as it is where it has no room to turn.
local ahead={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local back={up="down",down="up",left="right",right="left"}
local function facePlayer(game)
  local p,f=game.player,game.follower
  local d=ahead[p.dir]
  if Follower.large(game) and not game.world:canStand(p.map,p.x+2*d[1],p.z+2*d[2],p.liftUp,{y=p.y}) then return end
  f.dir=back[p.dir]
end

function Follower.step(game)
  local p, mon = game.player, lead(game)
  if not mon then return end
  if mon.mood < 0 then mon.mood = mon.mood+1
  elseif mon.mood > 0 then mon.mood = mon.mood-1 end
  p.friendshipSteps = ((p.friendshipSteps or 0)+1)%128
  if p.friendshipSteps ~= 0 then return end
  for _, r in ipairs(p.party) do
    if not r.egg and math.random(2)==1 then
      Roster.befriend(game.cart,p,r,1,nil,"walk")
    end
  end
end

-- FollowMonSituation_SetWeather: 1 clear, 3 rain and 0 for any other. Mist is
-- gone once Defog has cleared it.
local function weather(game)
  local p=game.player
  local kind=game.world.weather and game.world:weather(p.map) or 0
  if kind==9 and p.flags["2420"] then kind=0 end
  return kind==0 and 1 or kind==1 and 3 or 0
end

-- FollowMonSituation_SetBestPokeathlonStat: what it is best at today. Of equals
-- the first one counts, in the order of a course (power, stamina, jump, skill,
-- speed), but the rules number skill before jump.
local numbers={1,2,4,3,5}
local function talent(game,mon)
  local stars=Stats.course(Stats.today(game.cart,mon,Aprijuice.left(mon)))
  local best=1
  for i=2,5 do if stars[i]>stars[best] then best=i end end
  return numbers[best]
end

local function situation(game, mon)
  local p, f = game.player, game.follower
  local hp = floor(100*mon.hp/mon.maxHp)
  local personal = Forms.personal(game.cart,mon)
  local nearby, hidden = 0, 0
  for _, o in ipairs(game.world:objects(p.map)) do
    if (o.sprite < 84 or o.sprite > 86) and math.abs(p.x-o.x)<=1 and math.abs(p.z-o.z)<=1 then
      nearby=nearby+1
    end
  end
  for _, ev in ipairs(game.events.data.background) do
    if ev.kind==2 and not p.flags[tostring(ev.id-7200)] then hidden=hidden+1 end
  end
  local tile = (game.world:tile(p.map,f.x,f.z) or 0)%256
  local hour = os.date("*t").hour
  local gender = mon.gender
  return {
    map=p.map, flags=p.flags, section=section(p.map),
    hp=hp==100 and 1 or hp>=75 and 2 or hp>=50 and 3 or hp>=25 and 4 or 5,
    status=status[mon.status] or 1, mood=mon.mood, friendship=Roster.friendship(game.cart,mon),
    item=pockets[Inventory.pocket(mon.item)] or 8,
    nature=natureGroup[mon.nature], gender=(gender==1 or gender=="female" or gender==2) and 2 or 1,
    primary=types[personal:byte(7)], secondary=types[personal:byte(8)],
    attr=game.cart:member("a/2/3/1",0):byte(Species.base(mon.species)), leaves=mon.shinyLeaves or 0,
    nearby=min(5,nearby), hidden=min(4,hidden), tile=tile, encounter=ground[tile] and 1 or 2,
    weather=weather(game), talent=talent(game,mon),
    facing=facing[f.dir], time=hour<4 and 5 or hour<10 and 1 or hour<17 and 2 or hour<20 and 3 or 4,
  }
end

local friendshipBands = {255,200,150,90,60,30,1,0}
local moodBands = {127,100,50,30,-29,-49,-126,-127}
local function band(test, value, ranges)
  if test==0 then return true end
  if test==9 then return value >= (ranges==moodBands and 0 or 90) end
  if test==10 then return value < (ranges==moodBands and 0 or 60) end
  return ranges[test] and value>=ranges[test] and (test==1 or value<ranges[test-1])
end

local function attr(test, value)
  return test==0 or test==value or test==250 and value<=19 or test==251 and value<=130
    or test==252 and value>=140 and value<=149 or test==253 and value>=160 or test==254 and value>=220
end

local function matches(test, value) return test==0 or test==value end

-- FollowMonRule is 20 bytes, including bit-packed conditions. The type shares
-- its byte with what the Pokémon must be best at in the Pokéathlon.
local function match(r, off, s)
  local flag = r.u16(off+18)
  if flag~=0 and not s.flags[tostring(flag)] then return false end
  local hp, ranges, traits, held, kind, tile, species, leaf = r.sub(off,8):byte(1,8)
  local state = floor(traits/32)
  if not matches(hp,s.hp) or not (matches(state,s.status) or state==7 and s.status~=1) then return false end
  if not (matches(held%32,s.item) or held%32==9 and s.item~=8) then return false end
  if not band(ranges%16,s.mood,moodBands) or not band(floor(ranges/16),s.friendship,friendshipBands) then return false end
  if not matches(traits%8,s.nature) or not matches(floor(traits/8)%4,s.gender) then return false end
  local sort=kind%32
  if not (matches(sort,s.primary) or sort==s.secondary) or not matches(floor(kind/32),s.talent) then return false end
  if not attr(species,s.attr) or leaf>0 and bit.band(s.leaves,2^(leaf-1))~=0 then return false end
  local conditions, extra = r.u8(off+10),r.u8(off+16)
  return matches(tile,s.encounter) and matches(r.u16(off+14),s.tile)
    and matches(r.u16(off+12),s.map+1) and matches(r.u8(off+8)%8,s.weather)
    and matches(floor(r.u8(off+9)/32),s.facing) and matches(floor(conditions/8)%8,s.time)
    and matches(conditions%8,s.nearby) and matches(floor(extra/32),s.hidden)
    and extra%32<2 -- level and nearby rock tests never match in the DS routine
end

local function scan(r,s,first,last)
  for i=first,last do
    local off = i*20
    local id = floor(r.u16(off+10)/64)
    if id~=0 and math.random(100)<=r.u8(off+17) and match(r,off,s) then return id end
  end
end

local function pick(cart,s)
  local common = Binary.reader(cart:member("a/2/2/0",0))
  return scan(common,s,0,11)
    or s.section and scan(Binary.reader(cart:member("a/2/2/0",s.section+1)),s,0,29)
    or scan(common,s,12,69)
end

local function move(game,mon,id,sound)
  local f = game.follower
  local x,z = f.x,f.z
  local r = Binary.reader(game.cart:member("a/2/2/2",id-1))
  for pos=0,72,8 do
    local dir,duration,dx,dy,dz,play = r.sub(pos,6):byte(1,6)
    if dir==255 then break end
    f.x, f.z = f.x+signed(dx)/16, f.z+signed(dz)/16
    if mon.species~=50 and mon.species~=51 then f.jump=(f.jump or 0)+signed(dy) end
    if dir>0 then f.facing=dirs[dir] end
    if play~=0 and sound~=0 then
      if sound>2378 then Sound.cry(game,mon,sound~=2379 and "weak" or nil,127)
      else game:effect(sound) end
    end
    coroutine.yield("wait",max(1,duration)/60)
  end
  f.x,f.z,f.facing,f.jump = x,z,nil,nil
end

local function gift(game,mon,accessory,leaf)
  local p = game.player
  local msg,name,new
  if accessory>0 then
    local key = tostring(accessory-1)
    p.accessories=p.accessories or {}
    local count = p.accessories[key] or 0
    new = count < (accessory<=61 and 9 or 1)
    if new then p.accessories[key]=count+1 end
    msg,name = new and 32 or 95, game.dialogue:message(new and 216 or 217,accessory-1)
  elseif leaf>0 then
    local mask = 2^(leaf-1)
    new = bit.band(mon.shinyLeaves or 0,mask)==0
    if new then
      mon.shinyLeaves=(mon.shinyLeaves or 0)+mask
      p.flags[tostring(0x99C)]=true
    end
    msg,name = new and 97 or 98, mon.nickname or game.dialogue:message(237,mon.species)
  else return end
  if new then
    if game.audio and game.audio.fanfare then game.audio:fanfare(1191)
    else game:effect(1191) end
  end
  coroutine.yield("text",game.dialogue:message(40,msg,{p.name,name},true))
end

local function execute(game,mon,s,id)
  local f,d = game.follower,game.dialogue
  local species = d:message(237,mon.species)
  local args = {mon.nickname or species,species,game.player.name,d:message(279,s.section),
    mon.item and Inventory.name(game.cart,mon.item)}
  while id~=0 do
    local r = Binary.reader(game.cart:member("a/2/2/1",id-1))
    local choice = r.u32(40)~=0
    local answer
    for pos=0,32,8 do
      local movement,message,sound,emote,wait = r.u16(pos),r.u16(pos+2),r.u16(pos+4),r.u8(pos+6),r.u8(pos+7)
      if movement==65535 then break end
      if movement~=0 then move(game,mon,movement,sound) end
      if emote>0 and emote<=14 and s.tile~=113 and s.tile~=114 and s.tile~=46 then
        f.emote=emote
        game:effect(1501)
        coroutine.yield("wait",33/60)
        f.emote=nil
      end
      if message>0 then
        local prompt = choice and (pos==32 or r.u16(pos+8)==65535)
        local layout = {plain=true}
        local text = d:message(265,message-1,args,layout)
        answer = coroutine.yield("text",text,prompt,nil,layout.focus)
      end
      if wait>0 then coroutine.yield("wait",wait/60) end
    end
    local friendship=Roster.friendship(game.cart,mon)
    mon.friendship=max(0,min(255,friendship+signed(r.u8(48))))
    DSHooks.befriended(game,mon,"talk",friendship,mon.friendship)
    mon.mood=max(-127,min(127,mon.mood+signed(r.u8(49))))
    if not choice then return gift(game,mon,r.u8(50),r.u8(51)) end
    id=r.u16(answer and 44 or 46)
  end
end

function Follower.talk(game)
  local events, f = game.events, game.follower
  if not f or events.thread then return end
  local mon = lead(game)
  if not mon then return end
  facePlayer(game)
  local s = situation(game,mon)
  local id = pick(game.cart,s)
  if not id then return end
  game.buffer, f.talking = nil, true
  events.id = id
  events.thread=coroutine.create(function()
    execute(game,mon,s,id)
    f.talking=nil
  end)
  events:update(0)
  return true
end

return Follower
