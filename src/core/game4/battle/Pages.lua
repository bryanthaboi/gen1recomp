-- An attack told in the order of the cartridge (battle_controller_player.c,
-- from UseMove to FaintAfterMove). The rules work it all out at once. Here the
-- screen goes from one message to the next, and before each comes what it is
-- about: a hit with its pictures and the HP bar, a burn, the recoil. Held
-- items follow, and whoever has fallen sinks last.
-- Turn:_attack writes it down as `told`:
--   user, target, move, outcome, look   as Animation.action has them
--   before, after      how everyone looks then: {hp=,status=,doll=} by Pokémon
--   dealt, shields     the damage of each hit; which ones a substitute took
--   struck, last       how the attack left the user and the target, and how
--                      they are after Destiny Bond
--   pages              number, mon and at for each message. at has the hits so
--                      far and how the user and the target were by then. false
--                      is the rest of a long message
--   pictures           whether the move is seen at all
--   bare               a move that goes on to its next target, or one that
--                      says something else first, as Fly does as it takes off.
--                      It has no "X used Y!". Its pictures are seen once, with
--                      the first target they get to
--   gone               the user gives up its HP before anything is said, and
--                      stands until the last target has been hit
-- battle.held is what the screen shows of everyone meanwhile.
local Ailments = require("src.core.game4.battle.Ailments")
local Animation = require("src.core.game4.battle.Animation")
local Forms = require("src.core.game4.Forms")
local Show = require("src.core.game4.battle.anim.Show")
local Pages = {}
local max = math.max

-- Moves whose user loses all its HP first: Explosion, Memento, Healing Wish,
-- Lunar Dance.
local sacrifices = {[7]=true,[168]=true,[220]=true,[270]=true}
-- Messages that come before the HP they are about: a crash, Rest and Destiny Bond.
local early = {[205]=true,[208]=true,[268]=true,[391]=true}
-- "Super effective" and the like wait a little when something else was said.
local late = {[445]=true,[779]=true,[780]=true}
-- Abilities that did it to the attacker. The message is about their owner.
local touched = {[50]=true,[66]=true,[88]=true,[123]=true,[672]=true,[1099]=true,[1150]=true}

-- Nothing is seen of a move that was kept off (subscript_0007_Miss).
local unseen = {[15]=true,[1036]=true}

-- Magic Coat and Snatch turn a move around.
local turned = {[574]=true,[580]=true,[724]=true}

local function look(mon)
  return {hp=mon.hp,status=Ailments.shown(mon),doll=mon.volatile~=nil and mon.volatile.substitute~=nil,
    body={species=mon.species,female=mon.female,form=Forms.of(mon),pid=mon.volatile.spots or mon.pid}}
end
function Pages.look(battle)
  local all={}
  for _,place in ipairs(battle:places()) do all[place.mon]=look(place.mon) end
  return all
end

-- Before the rules are asked. Whoever is on screen with nothing left stays
-- that way, and whoever has sunk is not there any more.
function Pages.open(battle,user,target,move,action)
  local before,held=Pages.look(battle),battle.held or {}
  if not action.spreadFollowup then battle.pictured=nil end
  for mon in pairs(before) do
    if held[mon] and not mon.fainted then before[mon]=held[mon]
    elseif mon.hp==0 then before[mon]=nil end
  end
  return {user=user,target=target,move=move,before=before,shields={},gone=action.deferSelfKO}
end

-- Straight after them. dealt is the damage of each hit.
-- shown is who really used the move, if someone else did (Rules.attack).
function Pages.struck(battle,told,dealt,shown)
  if shown then told.user,told.target,told.move=shown.user,shown.target,shown.move or told.move end
  local user,target,before=told.user,told.target,told.before
  local after=Pages.look(battle)
  local lost=before[target] and before[target].hp-target.hp or 0
  told.dealt=dealt or target~=user and told.move.category~=2 and lost>0 and {lost} or {}
  if told.gone then after[user].hp=0
  else told.gone=sacrifices[told.move.effect] and user.hp==0 and before[user]~=nil and before[user].hp>0 end
  told.struck={hits=#told.dealt,user=after[user],target=after[target]}
end

-- Once it is known what is said. lines has each message with its `at`, if the
-- rules noted that, and counts how many windows it fills.
function Pages.write(battle,told,lines,counts)
  local user,target=told.user,told.target
  told.outcome,told.look=battle.outcome,battle.look
  -- An explosion is seen even if it hurts nobody.
  told.pictures=not battle.pictured and not (told.move.effect==7 and told.outcome==628)
    and (told.move.effect==7 or not unseen[told.outcome] and not Show.fails(told.move,told.outcome))
  battle.pictured=battle.pictured or told.pictures
  told.after=Pages.look(battle)
  if told.gone then told.after[user].hp=0 end
  told.last={hits=told.struck.hits,user=told.after[user],target=told.after[target]}
  told.pages={}
  local function before(mon)
    local was=told.before[mon] or look(mon)
    return {hp=was.hp,status=was.status}
  end
  for i,line in ipairs(lines) do
    local id,at=line[2],line.at
    local message=type(id)=="table" and id or {id=id}
    local mon=line[3] or message.of and message.of.hp and message.of or nil
    if touched[message.id] then mon=message.on or user end
    -- Whoever wasn't in it yet is as they were before.
    if at then at.user,at.target=at.seen[user] or before(user),at.seen[target] or before(target) end
    if at and told.gone then at.user.hp=0 end
    -- Both are said while the hit is still being worked out.
    if at and (message.id==354 or message.id==357 or message.id==1131) then
      at.hits=at.hits+1
      told.shields[at.hits]=message.id~=1131 or nil
    end
    told.pages[#told.pages+1]={number=message.id,mon=mon,at=at or line.last and told.last or told.struck}
    for _=2,counts[i] do told.pages[#told.pages+1]=false end
  end
  return told
end

-- What leads up to a page, or to the end without one. opening is whether that
-- runs along with "X used Y!". Returns whether anything started.
local function lead(battle,told,page,opening)
  local state=page or told.last
  -- Magnitude tells its strength before it is seen.
  if told.reached==state or page and page.number==448 then return false end
  told.reached=state
  local held,user,target=battle.held,told.user,told.target
  local number,at=page and page.number,page and page.at or told.last
  local part={user=user,target=target,move=told.move,outcome=told.outcome,look=told.look,
    opening=opening,blows={},bars={}}
  -- What is said before the first hit comes before its pictures too, as when
  -- Bide lets go or Magic Coat turns a move around.
  -- A barrier is only broken once the move has been seen.
  local ahead=page and number~=606 and at.hits==0 and (told.last.hits>0 or turned[number])
  part.pictures=told.pictures and not ahead and (not told.shown or at.hits>told.hits)
  told.shown=told.shown or not ahead
  local effect=number and (Show.after[number] or number==1093 and 12)
  -- What the target held has only helped once the last hit has been seen. A
  -- Berry that weakens the hit (1131) comes before the HP bar goes down.
  local mends=effect==10 and page.mon==target and number~=1131
  local hp=held[target] and held[target].hp or 0
  for i=told.hits+1,at.hits do
    hp=i==at.hits and not mends and at.target.hp or max(0,hp-(told.dealt[i] or 0))
    part.blows[#part.blows+1]={hp=hp,dealt=told.dealt[i] or 0,shielded=told.shields[i],again=i>1}
  end
  told.hits=max(told.hits,at.hits)
  local function bar(mon,goal)
    if held[mon] and held[mon].hp~=goal then part.bars[#part.bars+1]={mon=mon,hp=goal} end
  end
  if not early[number] then bar(user,at.user.hp) end
  if target~=user and (#part.blows==0 or mends) then bar(target,at.target.hp) end
  if not page then
    for mon,now in pairs(told.after) do
      if mon~=user and mon~=target then bar(mon,now.hp) end
    end
  end
  part.fades=number==357
  local stat=effect==12 or effect==13
  -- Several stats in a row share the first one's arrows.
  if effect==10 then part.item={effect,page.mon or target}
  elseif effect and not (stat and told.stat) then part.effect={effect,page.mon or target} end
  told.stat=stat
  if not Animation.part(battle,part) then return false end
  -- Transform's pictures end with the new looks.
  if part.pictures then
    local last=0
    for _,show in ipairs(battle.anim.shows or {}) do last=max(last,show.at+show.length) end
    battle.anim.bodies={untilFrame=last}
    for mon,now in pairs(held) do battle.anim.bodies[mon],now.body=now.body,nil end
  end
  return true
end

-- Turn:_show with everything between the messages. The text is the same.
function Pages.tell(battle,told,message,detail,after)
  local held=told.before
  battle.held,told.hits=held,0
  battle.look,battle.hits=nil,nil
  local pages=told.pages
  -- Goes on to a page once the screen is ready for it, or past the last one.
  local function reach(page,go)
    local function on()
      for mon,now in pairs(held) do
        now.was=now.status
        if page and mon==told.user then now.status=page.at.user.status
        elseif page and mon==told.target then now.status=page.at.target.status
        elseif page~=false then now.status=told.after[mon] and told.after[mon].status end
        if not page then now.was=now.status end
      end
      go()
    end
    if page==false then return on() end
    if lead(battle,told,page) then battle.resume=on
    elseif page and told.talked and late[page.number] then
      battle.resume,battle.timer=on,.5
    else on() end
    told.talked=page~=nil
  end
  -- After every message that was started: the next one waits for its part.
  local n=0
  local function follow()
    local go=battle.resume
    battle.resume=function()
      n=n+1
      local page=pages[n]
      reach(page,function()
        if go then go() else battle:_advance() end
        if page~=nil then follow() end
      end)
    end
  end
  local function begin()
    battle:_display(message,detail and function() battle:_display(detail,after) end or after)
    lead(battle,told,pages[1],true)
    follow()
  end
  local function clear()
    battle.phase,battle.actor,battle.panel,battle.message,battle.printer="action",nil,nil,"",nil
  end
  if told.bare then
    clear()
    n=1
    return reach(pages[1],function()
      if not message then return after() end
      battle:_display(message,after)
      follow()
    end)
  end
  if told.gone and held[told.user].hp>0 then
    clear()
    if Animation.part(battle,{user=told.user,bars={{mon=told.user,hp=0}},blows={}}) then
      battle.resume=begin
      return
    end
  end
  begin()
end

-- Turn:_checkBerries, and who each message is about.
function Pages.check(battle)
  local places,before,audio=battle:places(),{},battle.audio
  for i,place in ipairs(places) do before[i]={look(place.mon),place.mon.volatile.confused} end
  -- The sound is part of the picture that comes later.
  if battle.animated then battle.audio=nil end
  local lines,mons=battle:_checkBerries()
  battle.audio=audio
  if mons then return lines,mons end
  local eaters={}
  for i,place in ipairs(places) do
    local mon,was=place.mon,before[i][1]
    if mon.hp~=was.hp or Ailments.shown(mon)~=was.status or mon.volatile.confused~=before[i][2] then eaters[#eaters+1]=mon end
  end
  return lines,eaters
end

-- Berries and the like, one after the other: lines are the messages, eaters
-- who each is about.
function Pages.items(battle,lines,eaters,after)
  if not battle.held or #eaters~=#lines then return battle:_messages(lines,after) end
  local i=0
  local function nextLine()
    i=i+1
    local mon=eaters[i]
    if not mon then return after() end
    local held=battle.held[mon]
    local function say()
      if held then held.was,held.status=held.status,Ailments.shown(mon) end
      battle:_display(lines[i],nextLine)
    end
    local bars=held and held.hp~=mon.hp and {{mon=mon,hp=mon.hp}} or {}
    if Animation.part(battle,{user=mon,bars=bars,blows={},item={10,mon}}) then battle.resume=say else say() end
  end
  nextLine()
end

-- Who sinks now goes on afterwards. Returns whether there is anything to see.
function Pages.fall(battle,mon,after)
  if not Animation.fall(battle,mon) then return false end
  battle.resume=after
  return true
end

-- The end of an attack. The first to be counted out sinks here, the others
-- each before their own message (see Upkeep:_casualties). waits is whether
-- something else comes first.
function Pages.close(battle,told,after,waits)
  local held=battle.held
  for mon in pairs(held) do
    if mon.hp>0 and not (told.gone and mon==told.user) then held[mon]=nil end
  end
  Animation.settle(battle)
  if waits then return after() end
  local first
  for _,mon in ipairs(battle.falls) do
    if not first and mon.hp==0 and held[mon] then first=mon end
  end
  first=first or told.user.hp==0 and told.user
  if not (first and Pages.fall(battle,first,after)) then after() end
end

return Pages
