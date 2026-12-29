-- What is said on the phone (application/pokegear/phone). Who says what and
-- when comes from the tables of the player's own cartridge. A call runs as a
-- coroutine that hands over one thing at a time:
--   {text=...}   a message, words filled in. sound is a jingle that goes with it
--   {menu=name}  a question. Call:next takes the answer, counted from 1
local Wild = require("src.core.game4.battle.Wild")
local Actors = require("src.core.game4.Actors")
local Binary = require("src.import.gen5.Binary")
local DayCare = require("src.core.game4.field.DayCare")
local Maps = require("src.core.game4.Maps")
local Calls = {}
Calls.__index = Calls
local floor,max,min = math.floor,math.max,math.min

-- 0 to n-1. Tests choose for themselves.
Calls.roll = function(n) return math.random(n)-1 end
local function roll(n) return Calls.roll(n) end

local books = setmetatable({},{__mode="k"})
local function tables(cart)
  local t = books[cart]
  if not t then
    t = {phone=Binary.reader(cart:readPhoneBook())}
    t.phone.bounds(4,20*t.phone.u32(0))
    for _,name in ipairs({"messages","scripts","greetings","generic","friend"}) do
      t[name] = Binary.reader(cart:table("phone."..name))
    end
    t.count,t.entries = min(75,t.phone.u32(0)),{}
    books[cart] = t
  end
  return t
end

function Calls.count(cart) return tables(cart).count end

-- PhoneBookEntry, and the message bank that belongs to the number.
function Calls.entry(cart,id)
  local t = tables(cart)
  if id < 0 or id >= t.count then return end
  if not t.entries[id] then
    local r,at = t.phone,4+20*id
    assert(r.u8(at) == id,"Invalid phonebook entry")
    t.entries[id] = {id=id,type=r.u8(at+1),class=r.u8(at+3),trainer=r.u16(at+4),map=r.u16(at+6),
      gift=r.u16(at+8),here=r.u16(at+10),greeting=r.u8(at+12),day=r.u8(at+13),time=r.u8(at+14),
      group=r.u8(at+15),order={r.u8(at+16),r.u8(at+17),r.u8(at+18)},bank=t.messages.u16(2*id)}
  end
  return t.entries[id]
end

-- LoadPhoneDat: whose number a trainer can give, or nil.
function Calls.trainer(cart,trainer)
  for id=0,Calls.count(cart)-1 do
    local entry = Calls.entry(cart,id)
    if trainer > 0 and entry.trainer == trainer then return entry end
  end
end

-- 0 morning, 1 day, 2 night, as wild Pokémon see it.
function Calls.time(hour) return (hour < 4 or hour >= 20) and 2 or hour < 10 and 0 or 1 end
function Calls.onAir(hour) return hour%3 == 2 end -- Buena's password

local rocketsBeaten,gameClear,contest = 0xC6,0x964,0x996
local nationalPark = 96
local function flag(p,id) return p.flags[tostring(id)] == true end
local function badge(p,id) return p.badgeSet ~= nil and p.badgeSet[tostring(id)] == true end
local function var(p,id) return p.vars and p.vars[tostring(id)] or 0 end
function Calls.takeover(p)
  local scene = var(p,0x4077)
  return scene >= 2 and scene <= 4
end
function Calls.contest(p) return flag(p,contest) end

-- Everything the phone remembers, in p.phone:
--   seeking  who waits for a rematch, by contact
--   gifts    the item someone has ready, by contact
--   recent   the last callers of each group, "0" to "2"
--   kenji    wait: days until he is back, active: he has been asked today
--   mom      given: her presents by number, queue: up to five {item,count}
-- It isn't there before the first of these.
function Calls.memory(p,write)
  if type(p.phone) ~= "table" then
    if not write then return {} end
    p.phone = {}
  end
  return p.phone
end
local function part(p,name)
  local memory = Calls.memory(p,true)
  if type(memory[name]) ~= "table" then memory[name] = {} end
  return memory[name]
end
Calls.part = part
local function recall(p,name,id)
  local list = Calls.memory(p)[name]
  return type(list) == "table" and list[tostring(id)] or nil
end

function Calls.seeking(p,id) return recall(p,"seeking",id) == true end
function Calls.seek(p,id,on)
  if on or Calls.seeking(p,id) then part(p,"seeking")[tostring(id)] = on and true or nil end
end
function Calls.gift(p,id)
  local item = recall(p,"gifts",id)
  return type(item) == "number" and item or 0
end
function Calls.setGift(p,id,item)
  if item > 0 or Calls.gift(p,id) > 0 then part(p,"gifts")[tostring(id)] = item > 0 and item or nil end
end
-- A Cheri Berry in the tables stands for any of the first ten Berries, and in
-- a call a Poké Ball for an Ultra, Great or Poké Ball.
function Calls.present(item,balls)
  if item == 149 then return 149+roll(10) end
  if item == 4 and balls then return 2+roll(3) end
  return item
end

-- BlackBeltKenji: a week at first.
function Calls.kenji(p)
  local kenji = Calls.memory(p).kenji
  kenji = type(kenji) == "table" and kenji or {}
  return type(kenji.wait) == "number" and kenji.wait or 7,kenji.active == true
end
function Calls.days(p,days)
  local wait = Calls.kenji(p)
  local kenji = part(p,"kenji")
  kenji.active = nil
  Calls.setGift(p,16,0)
  Calls.seek(p,16,false)
  kenji.wait = days > 0 and wait >= days and wait-days or roll(6)+1
end

-- ------- saying things

local function word(self,slot,value) self.vars[slot+1] = value end
local function text(self,bank,index) return self.text:message(bank,index,self.vars,true) end
local function show(self,bank,index,sound)
  local line = text(self,bank,index)
  if not line then error(("Unknown phone message %d/%d"):format(bank,index)) end
  coroutine.yield({text=line,bank=bank,index=index,sound=sound})
end
-- Some lines have one version for a boy and one for a girl.
local function say(self,boy,girl,sound)
  show(self,self.entry.bank,girl and self.female and girl or boy,sound)
end
local function ask(menu) return coroutine.yield({menu=menu}) end

local function greet(self)
  if self.entry.greeting == 255 then return end
  local at = 12*self.entry.greeting+2*self.time+(self.incoming and 6 or 0)
  local r = tables(self.cart).greetings
  show(self,640,r.u8(at+(self.female and 1 or 0)))
end

local kinds = {flag={[1]=true,[2]=true},rematch=3,item=4,word=5}
local function script(self,id)
  local r = tables(self.cart).scripts
  local packed = r.u16(6*id+2)
  return {boy=r.u8(6*id),girl=r.u8(6*id+1),kind=packed%16,a=floor(packed/16),b=r.u16(6*id+4)}
end

local function sideEffect(self,s)
  local p,id = self.player,self.entry.id
  if s.kind == kinds.rematch then Calls.seek(p,id,true)
  elseif s.kind == kinds.item then Calls.setGift(p,id,Calls.present(s.b,true))
  elseif kinds.flag[s.kind] then p.flags[tostring(s.b)] = s.a > 0 or nil
  elseif s.kind == kinds.word then word(self,4,text(self,self.entry.bank,s.b+roll(s.a))) end
end

local function simple(self,id)
  local s = script(self,id)
  sideEffect(self,s)
  greet(self)
  say(self,s.boy,s.girl)
end

-- ------- ordinary trainers

-- MTRandom ^ MTRandom, folded and % 100: as good as one even roll. The chance
-- itself still counts, one percent more than the table says.
local function chance(percent) return roll(100) <= percent end

local tests = {
  [2]=function(self,row)
    local p,id = self.player,self.entry.id
    if Calls.seeking(p,id) or Calls.gift(p,id) > 0 then return false end
    return flag(p,rocketsBeaten) or row.type ~= 0 or script(self,row.script).kind ~= kinds.rematch
  end,
  [3]=function(self)
    return flag(self.player,rocketsBeaten) and self.day == self.entry.day and self.time == self.entry.time
  end,
  [4]=function(self) return self.day == 2 or self.day == 4 or self.day == 6 end,
  [5]=function(self) return Calls.takeover(self.player) end,
  [7]=function(self)
    local p = self.player
    return flag(p,rocketsBeaten) and not (self.entry.map == nationalPark and Calls.contest(p))
      and Calls.seeking(p,self.entry.id)
  end,
  [8]=function(self)
    local p = self.player
    return not (self.entry.map == nationalPark and Calls.contest(p)) and Calls.gift(p,self.entry.id) > 0
  end,
}

-- PhoneScriptGeneric_GetScriptIdInternal: the first of up to eight rows that
-- fits and is lucky. If none is, the last one looked at.
local function choose(self)
  local r = tables(self.cart).generic
  local last
  for i=0,7 do
    local at = 6*(16*self.entry.id+(self.incoming and 8 or 0)+i)
    local row = {test=r.u8(at),chance=r.u8(at+1),type=r.u16(at+2),script=r.u16(at+4)}
    if row.test == 0 or row.test == 255 then break end
    last = row
    local test = tests[row.test]
    if (not test or test(self,row)) and chance(row.chance) then return row end
  end
  return last
end

local fisher,rattata = 11,19
-- One of the trainer's own Pokémon. Held items and moves make a record longer.
local function ownSpecies(self)
  local info = Binary.reader(self.cart:member("a/0/5/5",self.entry.trainer))
  local team = Binary.reader(self.cart:member("a/0/5/6",self.entry.trainer))
  local flags = info.u8(0)
  local size = 8+(flags%2)*8+(floor(flags/2)%2)*2
  return team.u16(roll(info.u8(3))*size+4)%1024
end

-- One of the wild Pokémon where the trainer stands. Fishermen name what bites
-- a Good Rod.
local function wildSpecies(self)
  local land = Maps.all[self.entry.map].land
  if not land then return rattata end
  local r = Wild.table(self.cart, land)
  if self.entry.class == fisher then
    local slot = roll(5)
    return r.u16(slot == 3 and self.time == 2 and 0xC0 or 0x94+4*slot+2)
  end
  return r.u16(20+24*self.time+2*roll(12))
end

-- Two of the kinds: a line of its own, or one of eleven that go together.
local function generic(self,row)
  local s = script(self,row.script)
  if row.type == 1 then
    sideEffect(self,s)
    word(self,10,self.text:message(237,ownSpecies(self)))
    word(self,11,self.text:message(237,wildSpecies(self)))
    greet(self)
    return say(self,s.boy,s.girl)
  end
  sideEffect(self,s)
  greet(self)
  local pick = roll(11)
  if s.boy == s.girl then say(self,s.boy+pick) else say(self,s.boy+2*pick,s.girl+2*pick+1) end
end

-- ------- the others, by the type in the phone book

local function badges(p) return p.badges or 0 end

local function savings(self)
  local p = self.player
  local balance = p.savings or 0
  word(self,10,tostring(balance))
  if self.scripted ~= 2 then
    say(self,7+Maps.all[p.map].mom)
    if Calls.giftsFull(p) then return say(self,21) end
  end
  if self.scripted == 2 then say(self,22)
  elseif p.saveMoney then say(self,balance > 0 and 23 or 27)
  else say(self,balance > 0 and 24 or 28) end
  local yes = ask("savings") == 1
  p.saveMoney = yes
  p.flags[tostring(0x986)] = yes
  say(self,yes and 25 or 26)
end

-- MomGift: up to five parcels wait at a Poké Mart.
function Calls.parcels(p)
  local queue = recall(p,"mom","queue")
  return type(queue) == "table" and queue or {}
end
function Calls.giftsFull(p) return #Calls.parcels(p) >= 5 end

-- MomGift_TryEnqueueGiftOnBalanceChange. Her own list comes first, in order.
-- Once the balance is short of the next one, each 3000 brings Berries.
function Calls.shop(cart,p,before)
  if Calls.giftsFull(p) then return false end
  local function buy(item,count,cost)
    local mom = part(p,"mom")
    if type(mom.queue) ~= "table" then mom.queue = {} end
    mom.queue[#mom.queue+1] = {item,count}
    p.savings = max(0,(p.savings or 0)-cost)
  end
  local gifts,bought = Binary.reader(cart:table("mom.gifts")),false
  local balance = p.savings or 0
  for i=0,8 do
    local given = recall(p,"mom","given")
    if type(given) ~= "table" or not given[tostring(i)] then
      if p.savings == nil or p.savings < gifts.u16(6*i+2) then break end
      buy(gifts.u16(6*i),1,gifts.u16(6*i+4))
      local mom = part(p,"mom")
      if type(mom.given) ~= "table" then mom.given = {} end
      mom.given[tostring(i)],bought = true,true
      if Calls.giftsFull(p) then break end
    end
  end
  if bought then return true end
  if floor(balance/3000) <= floor(before/3000) then return false end
  local berries,at = Binary.reader(cart:table("mom.berries")),3*roll(17)
  buy(149+berries.u8(at),berries.u8(at+1),berries.u8(at+2))
  return true
end

local function mother(self)
  local p = self.player
  if self.scripted == 2 then
    p.flags[tostring(0xA7)] = true
    return savings(self)
  end
  if p.map == self.entry.map then return simple(self,23) end
  if self.incoming then return simple(self,self.script) end
  -- Saves from before these flags know it from the Egg.
  if not flag(p,0x79) and not p.eggReturned then return simple(self,25) end
  if not flag(p,0xA7) then return simple(self,26) end
  return savings(self)
end

local function elm(self)
  local p,n = self.player,badges(self.player)
  if self.scripted == 2 then return simple(self,2+self.script) end
  if self.incoming then return simple(self,self.script) end
  if p.map == self.entry.map then return simple(self,1) end
  if not flag(p,0xEE) and not p.eggReturned then return simple(self,8) end
  if not flag(p,0x79) and not p.eggReturned then return simple(self,9) end
  if not flag(p,0x9F) then return simple(self,10) end
  if not flag(p,0x70) then return simple(self,11) end
  local hatched,thanked = flag(p,0x983),flag(p,0x11A)
  if n < 7 then return simple(self,not hatched and 12 or thanked and 14+roll(2) or 13) end
  if Calls.takeover(p) then return simple(self,16) end
  if n < 8 then return simple(self,17) end
  if not flag(p,gameClear) then return simple(self,18) end
  if not flag(p,0xF2) then return simple(self,19) end
  if not thanked then return simple(self,hatched and 13 or 12) end
  return simple(self,20+roll(flag(p,0x65) and 3 or 2))
end

-- GetOakJohtoDexRating and GetOakNationalDexRating: the most caught for each
-- line. Past the last one it is complete.
local johtoRatings = {9,19,34,49,64,79,94,109,124,139,154,169,184,199,214,229,244,253}
local nationalRatings = {100,150,200,250,300,350,400,435,465,475,483}
local mythical = {[151]=true,[251]=true,[385]=true,[386]=true,[489]=true,[490]=true,[491]=true,
  [492]=true,[493]=true}

-- How many of a kind (p.seen or p.caught) are in a Pokédex. Without the
-- mythical ones, as far as a rating goes.
local function counted(self,national,kind,rated)
  local johto = Binary.reader(self.cart:member("a/1/3/8",0))
  local count = 0
  for id=1,493 do
    if self.player[kind][tostring(id)] and (national or johto.u16(2*id) > 0)
        and not (rated and mythical[id]) then count = count+1 end
  end
  return count
end
function Calls.caught(p)
  local count = 0
  for id=1,493 do if p.caught[tostring(id)] then count = count+1 end end
  return count
end

local function oak(self)
  local p = self.player
  local johtoDone,nationalDone = 0x987,0x988
  if self.scripted == 2 then return simple(self,82) end
  if self.incoming then return simple(self,68+max(1,min(9,floor(Calls.caught(p)/50)))) end
  if p.map == self.entry.map then return simple(self,68) end
  if flag(p,nationalDone) then return simple(self,81) end
  if not p.nationalDex and flag(p,johtoDone) then return simple(self,80) end
  say(self,13,14)
  say(self,15)
  local menu = not p.nationalDex and "dex" or flag(p,johtoDone) and "nationalDex" or "bothDex"
  local answer = ask(menu)
  local national = menu == "nationalDex" and answer == 1 or menu == "bothDex" and answer == 2
  if not national and (answer ~= 1 or menu == "nationalDex") then return say(self,21) end
  word(self,5,tostring(counted(self,national,"seen")))
  word(self,6,tostring(counted(self,national,"caught")))
  say(self,20)
  local caught = counted(self,national,"caught",true)
  local line,done = national and 24 or 22,true
  for i,most in ipairs(national and nationalRatings or johtoRatings) do
    if caught <= most then line,done = (national and 45 or 27)+i,false;break end
  end
  if done then
    p.flags[tostring(national and nationalDone or johtoDone)] = true
    return say(self,line,line+1,1199)
  end
  say(self,line,nil,1194)
  say(self,21)
end

local kurtBalls = {[0]=493,498,494,497,496,492,495}
local function kurt(self)
  local p = self.player
  if p.map == self.entry.map then return simple(self,83) end
  say(self,flag(p,0x127) and 6 or 2)
  if not p.kurt then return say(self,5) end
  if flag(p,0xAA2) then return say(self,4) end
  word(self,10,self.text:message(222,kurtBalls[p.kurt.apricorn]))
  word(self,11,tostring(p.kurt.quantity))
  say(self,3)
end

local function bikeShop(self) simple(self,self.player.map == self.entry.map and 84 or 85) end

local function kenji(self)
  local p = self.player
  if p.map == self.entry.map then return simple(self,86) end
  local wait,active = Calls.kenji(p)
  if wait > 1 then return simple(self,87) elseif wait == 1 then return simple(self,88) end
  if active and not Calls.seeking(p,16) then return simple(self,87) end
  -- From five in the afternoon to midnight. After that he trains again.
  if self.hour >= 17 then return simple(self,91) end
  if not active then
    part(p,"kenji").active = true
    Calls.seek(p,16,true)
  end
  simple(self,self.time == 1 and 90 or 89)
end

local boxes,boxSize = 18,30
function Calls.boxSpace(p) return max(0,boxes*boxSize-#p.box) end
local function bill(self)
  local p = self.player
  if self.incoming then return simple(self,93) end
  if p.map == self.entry.map then return simple(self,92) end
  greet(self)
  say(self,3,4)
  local space = Calls.boxSpace(p)
  local box = p.activeBox or 1
  word(self,10,p.boxNames and p.boxNames[tostring(box)] or self.text:message(24,5+box))
  word(self,11,tostring(space))
  say(self,space == 0 and 9 or 5+roll(3))
  say(self,8)
end

local function dayCare(self)
  local p,id = self.player,self.entry.id
  if id == 6 and self.incoming then return simple(self,flag(p,0x992) and 96 or 95) end
  if not p.daycare then p = setmetatable({daycare={mons={}}},{__index=p}) end
  for _,line in ipairs(DayCare.phone(self.cart,p,id,self.female,id == 7 and p.map == self.entry.map)) do
    word(self,10,line[2])
    word(self,11,line[3])
    say(self,line[1])
  end
end

local function buena(self)
  local p = self.player
  if Calls.takeover(p) then return simple(self,99) end
  local onAir = Calls.onAir(self.hour)
  if self.incoming then
    say(self,15+2*self.time,16+2*self.time)
    if onAir then return say(self,36) end
    local pick = roll(flag(p,gameClear) and 14 or 11)
    return say(self,pick == 13 and 34 or 21+pick,pick == 13 and 35 or nil)
  end
  if onAir then return simple(self,100) end
  if p.map == self.entry.map then return simple(self,98) end
  say(self,3+2*self.time,4+2*self.time)
  say(self,10+roll(3))
end

-- GearPhoneCall_GetEthanLyraMessage: a line for each of these places.
local places = {}
for i,map in ipairs({9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,91,92,93,27,28,29,30,31,
  32,33,34,35,36,37,38,39,40,41,42,43,94,95,44,45,46,47,48,151,152,49,50,51,52,53,54,55,56,57,58,59,
  60,67,73,74,75,76,77,78,87,88,89,90,96,113,174}) do places[map] = i-1 end
local function friend(self)
  local p = self.player
  if self.incoming then
    say(self,7+self.time)
    if roll(1000) < 500 then return say(self,10+floor(roll(900)/300)) end
    -- Places the player can't know yet are left out.
    local unlock,list = p.mapUnlock or 0,{}
    local known = {[0]=true,flag(p,0x9C9),unlock > 0,unlock > 1}
    local r = tables(self.cart).friend
    for i=0,72 do if known[r.u8(i)] then list[#list+1] = i end end
    return say(self,86+list[roll(#list)+1])
  end
  if p.map == self.entry.map then return simple(self,self.female and 101 or 102) end
  say(self,4+self.time)
  local place = places[p.map]
  say(self,place and 13+place or 10+roll(3))
end

local function leader(self)
  local p,id = self.player,self.entry.id
  local seeking = Calls.seeking(p,id)
  if self.incoming then
    say(self,10)
    return say(self,seeking and 11 or 12+roll(3))
  end
  if p.map == self.entry.map then return say(self,1) end
  say(self,2)
  if badges(p) < 16 then return say(self,3) end
  if seeking then return say(self,9) end
  if self.day ~= self.entry.day or self.time ~= self.entry.time then return say(self,4) end
  say(self,5)
  -- isDojoFull only looks at Falkner, so the Dojo is never full.
  if ask("yesNo") ~= 1 then return say(self,7) end
  Calls.seek(p,id,true)
  say(self,6)
end

local function baoba(self)
  local p = self.player
  if self.scripted == 2 then return simple(self,141) end
  if self.incoming then
    local id = self.script
    if id == 0 then
      -- Which areas have new Pokémon today.
      local areas = Calls.memory(p).areas
      areas = type(areas) == "table" and areas or {}
      if #areas == 0 then return say(self,38,39) end
      if #areas >= 6 then return say(self,24,25) end
      for i,area in ipairs(areas) do word(self,9+i,self.text:message(428,area)) end
      return say(self,12+2*#areas,13+2*#areas)
    end
    if id == 142 then p.vars[tostring(0x4057)] = 4;return simple(self,id) end
    if id < 143 or id > 146 then return simple(self,154) end
    Calls.arrange(p,id <= 144 and 1 or 4,id <= 144)
    p.vars[tostring(0x4057)] = 7
    return simple(self,id)
  end
  if p.map == self.entry.map then return simple(self,140) end
  simple(self,147+var(p,0x4057))
end

-- The Safari Zone's object level, 0 to 4, and the minute of play when Baoba
-- last had news: p.safari.unlock and p.safari.told.
function Calls.minutes(p) return min(59999,floor((p.playtime or 0)/60)) end
function Calls.arrange(p,more,now)
  if type(p.safari) ~= "table" then p.safari = {} end
  local safari = p.safari
  safari.unlock = min(4,(safari.unlock or 0)+more)
  if now then safari.told = Calls.minutes(p) end
end

-- Irwin has news once after each of these, the latest first: whether it has
-- happened, the script and the flag that he has said it. Three have none.
local news = {
  {function(p) return badges(p) >= 16 end,168,0x9A4},
  {function(p) return badge(p,13) end,167,0x9A3},
  {function(p) return flag(p,0xF9) end,166,0x9A2},
  {function(p) return flag(p,0x87) end,165,0x9A1},
  {function(p) return flag(p,0x9B5) end,164},
  {function(p) return flag(p,gameClear) end,163,0x9A5},
  {function(p) return badge(p,7) end,162},
  {function(p) return flag(p,rocketsBeaten) end,161},
  {function(p) return flag(p,0xCA) end,160,0x9A0},
  {function(p) return flag(p,0x96A) end,159,0x99F},
  {function(p) return badge(p,3) end,158},
  {function(p) return badge(p,2) end,157},
}
local function irwin(self)
  local p = self.player
  if not self.incoming then return simple(self,Calls.takeover(p) and 156 or 172+roll(3)) end
  -- 0x998 says that something has happened since his last call.
  if flag(p,0x998) then
    p.flags[tostring(0x998)] = nil
    for _,row in ipairs(news) do
      if row[1](p) then
        if row[3] and flag(p,row[3]) then break end
        if row[3] then p.flags[tostring(row[3])] = true end
        return simple(self,row[2])
      end
    end
  end
  simple(self,not badge(p,2) and 169 or badges(p) < 16 and 170 or 171)
end

local function ordinary(self)
  if not self.incoming and self.player.map == self.entry.map then return simple(self,self.entry.here) end
  local row = choose(self)
  if not row then return simple(self,0) end
  if row.type == 0 then return simple(self,row.script) end
  generic(self,row)
end

local types = {[0]=ordinary,mother,elm,oak,kurt,bikeShop,kenji,bill,dayCare,dayCare,buena,friend,leader,baoba,irwin}
Calls.types = types

-- how: contact, incoming, scripted (2: a map's script calls, 3: a trigger) and
-- script, the number that goes with it. text is a Dialogue.
function Calls.new(cart,p,how,text)
  local entry = assert(Calls.entry(cart,how.contact),"Unknown phone contact")
  local date = os.date("*t")
  p.flags,p.vars = p.flags or {},p.vars or {}
  local self = setmetatable({cart=cart,player=p,entry=entry,text=text,incoming=how.incoming,
    scripted=how.scripted or 0,script=how.script or 0,female=p.sprite == Actors.female,
    hour=date.hour,day=date.wday-1,time=Calls.time(date.hour)},Calls)
  local function place(map) return text:message(279,Maps.all[map] and Maps.all[map].section or 0) end
  self.vars = {p.name or "",text:message(entry.bank,0),place(p.map),place(entry.map)}
  self.thread = coroutine.create(types[entry.type] or function() simple(self,0) end)
  return self
end

-- The next thing, or nil when the call is over.
function Calls:next(answer)
  if coroutine.status(self.thread) == "dead" then return end
  local first = not self.begun
  self.begun = true
  local ok,event = coroutine.resume(self.thread,first and self or answer)
  if not ok then error(debug.traceback(self.thread,event),0) end
  return event
end

return Calls
