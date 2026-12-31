-- The two key items that work from the field without opening the Bag
-- (field_use_item.c, bag.c). They are in p.registered by item number, and the
-- second moves up when the first is taken away.
local ItemList = require("src.core.game4.ItemList")
local Profile = require("src.core.game4.Profile")
local Inventory = require("src.core.game4.Inventory")
local Travel = require("src.core.game4.field.Travel")
local Fishing = require("src.core.game4.field.Fishing")
local DSMenus = require("src.mods.DSMenus")
local Registered = {}

function Registered.list(p) return Profile.get(p,"registered") end

-- 1 or 2, or nil.
function Registered.slot(p,id)
  for i,had in ipairs(Registered.list(p)) do if had==id then return i end end
end

-- Whether an item can have a button at all: bit 6 of the flags at byte 8.
function Registered.can(cart,id)
  return Inventory.pocket(id)==8 and math.floor(ItemList.data(cart,id):byte(9)/64)%2==1
end

-- False when both buttons are taken.
function Registered.add(p,id)
  local list=Registered.list(p)
  if #list>=2 then return false end
  list[#list+1]=id
  return true
end

function Registered.remove(p,id)
  local slot=Registered.slot(p,id)
  if slot then table.remove(Registered.list(p),slot) end
end

-- TryFormatRegisteredKeyItemUseMessage. Some cases only say what is in them.
local counts={
  [432]={100,function(p) return {tostring(Profile.get(p,"frontier").points)} end},
  [434]={95,function(p)
    local case,total=Profile.get(p,"seals"),0
    for _,count in pairs(case.owned) do total=total+count end
    for _,capsule in pairs(case.capsules) do total=total+#capsule end
    return {tostring(total)}
  end},
  [435]={96,function(p)
    local total=0
    for _,count in pairs(Profile.get(p,"accessories")) do total=total+count end
    return {tostring(total),tostring(#Profile.get(p,"fashion").backdrops)}
  end},
  [444]={58,function(p) return {tostring(Profile.get(p,"coins"))} end},
}
function Registered.inside(p,id)
  local entry=counts[id]
  if entry then return 10,entry[1],entry[2](p) end
end

-- GB Sounds turns on or off, for as long as the game runs: the cartridge
-- doesn't save it either. 136 songs have two versions. True when it is on.
function Registered.gameBoy(audio,cart)
  if not audio or not audio.setGameBoy then return true end
  if audio.gameBoy then audio:setGameBoy(nil);return false end
  local data,songs=cart:tableAt("arm9",0xF5730,544),{}
  for at=1,#data-3,4 do
    songs[data:byte(at)+256*data:byte(at+1)]=data:byte(at+2)+256*data:byte(at+3)
  end
  audio:setGameBoy(songs)
  return true
end

-- Any direction puts these away too.
local function say(game,text)
  game:say(text)
  game.loose=true
end

-- What else an item does, by number. They get the game.
local function cover(game,open)
  game.fieldPanel=true
  game.menu=open(function() game.menu,game.fieldPanel=nil,nil end)
end
Registered.uses={
  [437]=function(game) require("src.core.game4.PalPad").open(game) end,
  [465]=function(game) require("src.core.game4.recorder.App").open(game) end,
  [466]=function(game)
    cover(game,function(close) return require("src.core.game4.FormChange").flower(game,close) end)
  end,
  [469]=function(game)
    cover(game,function(close) return require("src.core.game4.UnownReport").new(game,close) end)
  end,
  [470]=function(game) require("src.core.game4.mail.Pots").open(game) end,
  [471]=function(game) require("src.core.game4.field.Dowsing").start(game) end,
  [502]=function(game)
    say(game,game.dialogue:message(10,Registered.gameBoy(game.audio,game.cart) and 104 or 105))
  end,
  [468]=function(game) require("src.core.game4.Aprijuice").open(game) end,
}
local function refused(game,bank,line) say(game,game.dialogue:message(bank,line,game.player.name)) end

local function start(game,id)
  local p=game.player
  id=ItemList.base(id)
  local rod=Fishing.rods[id]
  if id==Travel.item or rod then
    local bank,line=(rod and Fishing or Travel).refusal(game)
    if bank then refused(game,bank,line)
    elseif rod then Fishing.start(game,id)
    else Travel.set(game,not Travel.riding(p) and "bike" or nil) end
  elseif counts[id] then say(game,game.dialogue:message(Registered.inside(p,id)))
  elseif Registered.uses[id] then Registered.uses[id](game)
  else return false end
  return true
end

-- UseRegisteredItemButtonInField. Slot 1 without an item explains itself. True
-- when something happened. Nothing does in the Pal Park (0x971), in the Bug
-- Contest (0x996) and where a partner for the Battle Tower is picked.
function Registered.use(game,slot)
  local p=game.player
  local id=Registered.list(p)[slot]
  if not p.bag or p.flags["2417"] or p.flags["2454"] or p.map==271 or not id and slot~=1 then return false end
  if not id then say(game,game.dialogue:message(10,102));return true end
  local done,claimed=DSMenus.useItem(game,nil,id,nil,function(item) return start(game,item) end)
  if not done and not claimed then return false end
  if claimed then return true end
  -- Its picture hops on the touch screen.
  game.itemHop={slot=slot,start=game.time}
  return true
end

-- The buttons on the touch screen: top, bottom, left and right.
local boxes={{8,39,203,255},{46,77,203,255}}
function Registered.hit(p,x,y)
  for i=1,#Registered.list(p) do
    local b=boxes[i]
    if y>=b[1] and y<=b[2] and x>=b[3] and x<=b[4] then return i end
  end
end

return Registered
