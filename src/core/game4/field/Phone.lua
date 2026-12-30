-- Calls that come in by themselves, after gear_phone_ring_manager.c and
-- gear_phone_calls.c. A pending call is p.calls[trigger] and stays until it is
-- answered or its reason is gone. The phone tries every ten minutes of real
-- time, or within a minute after a trigger, and rings for half a minute. With
-- nothing pending somebody from the list may call for a chat.
local Binary = require("src.import.gen5.Binary")
local Calls = require("src.core.game4.Calls")
local Maps = require("src.core.game4.Maps")
local BugContest = require("src.core.game4.field.BugContest")
local Phone = {now=os.time}
local interval, patience, ringTone = 10, 30, 2169

Phone.hatched, Phone.pokerus, Phone.bicycle, Phone.boxesFull, Phone.oak, Phone.eggFound,
  Phone.safari, Phone.present = 0, 1, 2, 3, 4, 5, 6, 12
local triggers, nextTest = 13, 7

-- sPhoneCallTriggers: who calls, with which script. Forced calls don't ring in
-- the menu, the player picks up at once.
function Phone.caller(cart,trigger)
  local r=Binary.reader(cart:table("phone.calls"))
  local contact=r.u8(6*trigger)
  return {contact=contact,script=r.u16(6*trigger+2),forced=r.u8(6*trigger+4)~=0,
    home=Calls.entry(cart,contact).map}
end

local function manager(game)
  if not game.phone or game.phone.player~=game.player then
    game.phone={player=game.player,minutes=0}
  end
  return game.phone
end

function Phone.trigger(game,id)
  game.player.calls[tostring(id)]=1
  Phone.soon(game)
end

function Phone.soon(game)
  local phone=manager(game)
  phone.minutes=math.max(phone.minutes,interval-1)
end

-- The call that is ringing now, or nil.
function Phone.ringing(game)
  return game.phone and game.phone.player==game.player and game.phone.ring or nil
end

-- Doing anything but walking, saving or opening the Pokégear ends the
-- ringing. The call stays pending for another time.
function Phone.stop(game)
  if not Phone.ringing(game) then return end
  game.phone.ring,game.phone.minutes=nil,0
  if game.audio and game.audio.stopEffect then game.audio:stopEffect(ringTone) end
end

-- The last callers of a group don't call again soon: four of the first, two of
-- the others. Once everybody else is on the list it starts over.
local lengths={[0]=4,2,2}
local function remember(p,ring)
  local recent,key=Calls.part(p,"recent"),tostring(ring.group)
  local list=type(recent[key])=="table" and recent[key] or {}
  if #list>=lengths[ring.group] then
    if ring.among==lengths[ring.group]+1 then list={} else table.remove(list,1) end
  end
  list[#list+1]=ring.contact
  recent[key]=list
end

-- Hands over the ringing call. It is no longer pending from here on.
function Phone.answer(game)
  local ring=Phone.ringing(game)
  if not ring then return end
  if ring.trigger then game.player.calls[tostring(ring.trigger)]=nil
  else remember(game.player,ring) end
  Phone.stop(game)
  return ring
end

-- What to give Calls.new for a call that came in.
function Phone.incoming(ring)
  return {contact=ring.contact,incoming=true,scripted=ring.trigger and 3 or 0,script=ring.script}
end

-- GearPhoneRingManager_CheckSafariCalls: Baoba has news after three hours of
-- play each. The first is the next test, then objects for the Safari Zone.
local function safariNews(game)
  local p=game.player
  for trigger=nextTest,nextTest+4 do if p.calls[tostring(trigger)] then return end end
  local stage,safari=p.vars and p.vars[tostring(0x4057)] or 0,p.safari or {}
  local level=safari.unlock or 0
  if stage<3 or level>=4 or not safari.told then return end
  local minutes=Calls.minutes(p)
  local waited=minutes-safari.told>=180
  -- At 999 hours the clock stands still.
  if not waited and minutes<59999 then return end
  if stage==3 then return Phone.trigger(game,nextTest) end
  if stage<6 or not p.nationalDex then return end
  if not waited then return Phone.trigger(game,nextTest+(level<3 and 4 or 3)) end
  Phone.trigger(game,nextTest+(level==0 and 1 or level==3 and 3 or 2))
end

-- Real time passes in whole minutes. p.clock is when the last one was
-- counted, so a short break between saving and Continue counts as well.
function Phone.update(game)
  local p,phone=game.player,manager(game)
  local now=Phone.now()
  p.clock=p.clock or now
  if now<p.clock then p.clock=now;return end
  local ring=phone.ring
  if ring and now>p.clock then
    ring.since=ring.since or now
    if now<ring.since or now-ring.since>patience then Phone.stop(game) end
  end
  local minutes=math.floor((now-p.clock)/60)
  if minutes<=0 then return end
  p.clock=now
  BugContest.pass(p,minutes)
  require("src.core.game4.field.Shaymin").pass(game,minutes,os.date("*t",now))
  if not phone.started then
    phone.started=true
    if minutes>=interval then return end
  end
  phone.minutes=phone.minutes+minutes
  safariNews(game)
end

-- GearPhoneRingManager_PickCallTrigger. The man of the Day Care only calls with
-- his number in the phone, the others from anywhere but next door.
local function pending(game)
  local p,list=game.player,{}
  for trigger=0,triggers-1 do
    if p.calls[tostring(trigger)] then
      local caller=Phone.caller(game.cart,trigger)
      if trigger==Phone.eggFound and p.contacts[tostring(caller.contact)]
          or trigger~=Phone.eggFound and caller.home~=p.map then
        caller.trigger,list[#list+1]=trigger,caller
      end
    end
  end
  return list[1] and list[Calls.roll(#list)+1]
end

-- GearPhoneRingManager_TryRandomCall: one of the three groups in the phone
-- book, and from it someone who hasn't called lately. Bill, Mom and the others
-- with news of their own never call for a chat.
local chatty={[0]=true,[10]=true,[11]=true,[12]=true,[14]=true}
local nationalPark=96
local function chat(game)
  local p,cart=game.player,game.cart
  local pick=Calls.roll(1000)
  local group=pick<500 and 0 or pick<800 and 1 or 2
  local among={}
  for id=0,Calls.count(cart)-1 do
    if p.contacts[tostring(id)] then
      local entry=Calls.entry(cart,id)
      if entry.group==group and chatty[entry.type] then among[#among+1]=entry end
    end
  end
  if #among==0 then return end
  local recent=Calls.memory(p).recent
  local last,latest=type(recent)=="table" and recent[tostring(group)] or {},{}
  if #last==#among then
    recent[tostring(group)]=nil
    last={}
  end
  for _,id in ipairs(last) do latest[id]=true end
  local hour=os.date("*t").hour
  local free={}
  for _,entry in ipairs(among) do
    if entry.map~=p.map and not latest[entry.id]
        and not (entry.type==10 and (Calls.onAir(hour) or Calls.takeover(p)))
        and not (entry.map==nationalPark and Calls.contest(p)) then free[#free+1]=entry end
  end
  if #free==0 then return end
  return {contact=free[Calls.roll(#free)+1].id,group=group,among=#among}
end

-- For a moment when the player could also take a step.
function Phone.try(game)
  local p,phone=game.player,manager(game)
  if phone.ring or phone.minutes<interval or not p.gear or not Maps.all[p.map].callIn then return end
  phone.minutes=0
  local ring=pending(game)
  if ring and ring.forced then
    phone.forced=ring
    return game.events:begin(2047)
  end
  if not ring and Calls.roll(100)<=50 then ring=chat(game) end
  if not ring then return end
  ring.ticks=0
  phone.ring=ring
end

-- The forced call that the script for them is about, or the Bike Shop's.
function Phone.forced(game)
  local phone=manager(game)
  local ring=phone.forced
  phone.forced=nil
  if not ring then
    ring=Phone.caller(game.cart,Phone.bicycle)
    ring.trigger=Phone.bicycle
  end
  game.player.calls[tostring(ring.trigger)]=nil
  return ring
end

-- After every battle, with what Mom had saved before it. Once there is enough
-- she buys a present, and calls.
function Phone.fought(game,savings,wild)
  local p=game.player
  if p.saveMoney and Calls.shop(game.cart,p,savings or 0) then Phone.trigger(game,Phone.present) end
  if wild then
    Phone.checkBoxes(game)
    Phone.checkDex(game)
  end
end

-- FieldSystem_TryTriggerBillPCFullCall, after a wild Pokémon and the PC.
function Phone.checkBoxes(game)
  local p=game.player
  if p.contacts["9"] and not p.flags[tostring(0x985)] and Calls.boxSpace(p)==0 then
    Phone.trigger(game,Phone.boxesFull)
  end
end

-- FieldSystem_TryTriggerOakDexProgressCall, once for every fifty owned. He is
-- in no hurry.
function Phone.checkDex(game)
  local p=game.player
  local fifties=math.min(9,math.floor(Calls.caught(p)/50))
  if p.contacts["2"] and fifties>=1 and not p.flags[tostring(0x988+fifties)] then
    p.calls[tostring(Phone.oak)]=1
  end
end

-- GetPhoneBookTrainerRematchInfo. The team a contact brings: the first that
-- isn't beaten, as far as the story has opened them.
function Phone.rematch(cart,p,contact)
  if not Calls.seeking(p,contact) then return 0 end
  local r=Binary.reader(cart:table("phone.rematches"))
  local trainer=Calls.entry(cart,contact).trainer
  for row=0,r.size/12-1 do
    if r.u16(12*row)==trainer then
      local function team(i) return r.u16(12*row+2*i) end
      local i=1
      while i<=5 and team(i)~=0 and (team(i)==0xFFFF or p.trainers and p.trainers[tostring(team(i))]) do i=i+1 end
      if i>5 or team(i)==0 then i=i-1 end
      if i>0 and not p.flags[tostring(0x97B+i)] then
        repeat i=i-1 until team(i)~=0xFFFF
      end
      while team(i)==0xFFFF do i=i-1 end
      return team(i)
    end
  end
  return 0
end

-- SysTask_RingGearPhone, 30 times a second: the tone every second, or half a
-- second later if it is still playing.
function Phone.sound(game,dt)
  local ring=Phone.ringing(game)
  if not ring then return end
  ring.ticks=ring.ticks+dt*30
  ring.counter=ring.counter or 0
  local audio=game.audio
  while ring.ticks>=1 do
    ring.ticks=ring.ticks-1
    if ring.counter==0 then
      if audio and audio.effectPlaying and audio:effectPlaying(ringTone) then ring.counter=14
      else game:effect(ringTone) end
    end
    ring.counter=(ring.counter+1)%30
  end
end

return Phone
