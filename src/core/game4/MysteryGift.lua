-- Mystery Gifts: what can be received, the Wonder Cards and presents that a
-- save keeps, and what the deliveryman hands over.
-- Reference: pokeheartgold's mystery_gift.c, scrcmd_mystery_gift.c and
-- lock_capsule_card.c (MysteryGift_CheckCanReceive).
local Cart = require("src.import.gen4.Cart")
local Egg = require("src.core.game4.field.Egg")
local EventMons = require("src.core.game4.EventMons")
local Identity = require("src.core.game4.Identity")
local Inventory = require("src.core.game4.Inventory")
local Memo = require("src.core.game4.summary.Memo")
local Shiny = require("src.core.game4.battle.Shiny")
local MysteryGift = {}

local GIFTS, CARDS = 8, 3
local MON, ITEM, EGG = 1, 3, 7
local CLASSIC, PREMIER = "78", "79" -- ribbons
local bank = 209
local ENIGMA_STONE, ARCEUS, CHERISH_BALL = 536, 493, 16
local HEARTGOLD = 7
-- Var 0x4043 with this number in it opens the scene of the Enigma Stone.
local enigmaVar, enigmaKey = 0x4043, 0x06F2
local arceusVar = 0x404C
MysteryGift.slots, MysteryGift.cards = GIFTS, CARDS

-- WHAT CAN BE RECEIVED COMES FROM THE SERVER, see offers. This list is for saves
-- that hold only the number of a gift. It is not on the cartridge. Each row is
-- one American distribution, checked against the public records: Serebii's
-- event pages and the first line of the original cards in Project Pokémon's
-- EventsGallery. The two agreed wherever both had a fact.
--
-- On record: the species, its level, moves, item and ribbon, its Trainer's name
-- and number with the hidden half, its personality where that is fixed, its
-- friendship and how it was given out. Without a pid the personality is random
-- and never shiny, as on the card. Not known, and the same for all rows:
--   * the Trainer's gender, which counts as male here. The server knows it,
--   * whether a card with a fixed personality also fixes the six values it is
--     born with. They are random here,
--   * the words and the icons of the cards, which are our own.
-- guess names what else isn't known of a row.
--
-- Those with older went to Diamond, Pearl or Platinum before HeartGold was out
-- in America. They came to it by a trade then, and here by themselves.
--
-- id is the number of the original card, and counts among the cartridge's 2048
-- marks for what has been received. EGG_MARK is ours: the Egg had no card.
-- route is how one was received: wireless in a shop or from a Wii, friend from a Pokémon
-- Ranger game nearby, or wfc over the server.
-- place is a landmark number of bank 280, EVENT without one.
local EVENT, RANGER, WIFI = 60, 1, 73
local EGG_MARK = 2001
local list = {
  {id=19, route="wireless", kind=MON, species=ARCEUS, level=100, ot="TRU", otId=11079, otSecret=62276, older=true,
    moves={449,459,460,467}, item=212, friendship=0, title="TOYS “R” US ARCEUS", guess={"title"},
    about="Arceus, Lv. 100, from November 2009.\nA legend waits at the Ruins of Alph.",
    text="An Arceus that was given away in\nNorth American toy shops.\nLet it lead your party to the\nRuins of Alph and speak to the\nresearchers there."},
  {id=21, route="wireless", kind=MON, species=172, level=30, ot="GAMESTP", otId=1300, otSecret=52721, older=true,
    pid=0x450E8DEA, shiny=true, moves={268,344,283,203}, item=229, friendship=70,
    title="PIKACHU-COLORED PICHU!", guess={},
    about="A shiny Pichu, Lv. 30, from early 2010.\nTake it to the shrine in Ilex Forest.",
    text="A Pichu in the colors of Pikachu,\ngiven away in North American\ngame shops.\nLet it walk behind you to the\nshrine in Ilex Forest."},
  {id=62, route="wireless", kind=MON, species=251, level=50, ot="WIN2011", otId=2211, otSecret=20073,
    moves={437,105,417,361}, item=211, friendship=100, title="Time to travel with CELEBI!", guess={},
    about="Celebi, Lv. 50, from early 2011.\nTake it to the shrine in Ilex Forest.",
    text="A Celebi that was given away in\nNorth American game shops.\nLet it walk behind you to the\nshrine in Ilex Forest, and it may\nshow you another time."},
  {id=65, route="wireless", kind=MON, species=25, level=50, ot="Ash", otId=1301, otSecret=35254,
    pid=0x37A47A8A, moves={344,231,98,85}, item=236, friendship=70, title="Ash’s PIKACHU!", guess={"place"},
    about="Pikachu, Lv. 50, from early 2011.\nIts Trainer is known from television.",
    text="A Pikachu that was given away in\nNorth American toy shops.\nIt has seen many places with\nits Trainer."},
  {id=52, route="wireless", kind=MON, species=133, level=50, ot="VGC10", otId=5080, otSecret=49497,
    pid=0x5FEF8D69, shiny=true, moves={231,376,175,98}, item=275, friendship=70, title="Shiny EEVEE!", guess={},
    about="A shiny Eevee, Lv. 50, from 2010.\nThe championships gave it away.",
    text="An Eevee in unusual colors.\nIt was given away at the Video\nGame Championships of 2010."},
  {id=68, route="wireless", kind=MON, species=169, level=30, ot="WORLD10", otId=8150, otSecret=15269,
    pid=0x65490588, moves={257,403,188,162}, item=270, friendship=70, title="WORLD10 CROBAT", guess={"title"},
    about="Crobat, Lv. 30, from August 2010.\nThe World Championships gave it away.",
    text="A Crobat that was given away at\nthe World Championships of 2010."},
  -- Prizes of Pokémon Battle Revolution. The Pikachu is from its card alone.
  {id=150, route="wireless", kind=MON, species=25, level=10, ot="PKTOPIA", otId=6257, otSecret=44870, ball=4,
    pid=0x19D97C13, moves={344,57,39,86}, item=236, friendship=70, ribbon=false, place=0, metGame=10, title="Secret Gift", guess={"route"},
    about="Pikachu, Lv. 10, from June 2007.\nIt can surf. A prize of Poketopia.",
    text="A Pikachu that was a prize in\nPoketopia.\nIt has learned to surf."},
  {id=151, route="wireless", kind=MON, species=466, level=50, ot="PKTOPIA", otId=6257, otSecret=47618, ball=4,
    pid=0x0D7345A6, moves={9,8,238,89}, item=242, friendship=70, ribbon=false, place=0, metGame=10, title="Shocking Secret Gift", guess={"route"},
    about="Electivire, Lv. 50, from June 2007.\nA prize of Poketopia.",
    text="An Electivire that was a prize in\nPoketopia."},
  {id=152, route="wireless", kind=MON, species=467, level=50, ot="PKTOPIA", otId=6257, otSecret=2565, ball=4,
    pid=0x0D71BF12, moves={53,94,63,76}, item=249, friendship=70, ribbon=false, place=0, metGame=10, title="Heated Secret Gift", guess={"route"},
    about="Magmortar, Lv. 50, from June 2007.\nA prize of Poketopia.",
    text="A Magmortar that was a prize in\nPoketopia."},
  {id=EGG_MARK, route="friend", kind=EGG, species=490, title="POKéMON RANGER EGG", guess={"title"},
    about="An Egg from a Pokémon Ranger game.\nIt comes without a Wonder Card."},
  {id=22, route="friend", kind=MON, species=491, level=50, ot="Almia", otId=3208, otSecret=46999, ball=4,
    place=RANGER, metGame=10, moves={464,399,247,104}, friendship=0, title="ALMIA DARKRAI", guess={"title"},
    about="Darkrai, Lv. 50, from December 2008.\nA mission of Shadows of Almia.",
    text="A Darkrai that Rangers met in\nthe Almia region."},
  {id=23, route="friend", kind=MON, species=447, level=30, ot="Kyle", otId=3208, otSecret=64847, ball=4,
    pid=0x06A6D188, place=RANGER, metGame=10, moves={396,421,418,409}, friendship=70, title="ALMIA RIOLU", guess={"title"},
    about="Riolu, Lv. 30, from November 2008.\nA mission of Shadows of Almia.",
    text="A Riolu that Rangers met in\nthe Almia region."},
  {id=182, route="friend", kind=MON, species=386, level=50, ot="Oblivia", otId=3060, otSecret=31003, ball=4,
    place=RANGER, moves={354,43,35,101}, friendship=0, title="OBLIVIA DEOXYS", guess={"title"},
    about="Deoxys, Lv. 50, from October 2010.\nMeteorites change its form.",
    text="A Deoxys that Rangers met in\nthe Oblivia region.\nMeteorites from space are said to\nchange its form."},
  {id=183, route="friend", kind=MON, species=485, level=50, ot="Oblivia", otId=3060, otSecret=4100, ball=4,
    pid=0x3F89B3E4, place=RANGER, moves={284,463,414,246}, friendship=100, title="OBLIVIA HEATRAN", guess={"title"},
    about="Heatran, Lv. 50, from October 2010.\nA mission of Guardian Signs.",
    text="A Heatran that Rangers met in\nthe Oblivia region."},
  {id=184, route="friend", kind=MON, species=492, level=30, ot="Oblivia", otId=3060, otSecret=15911, ball=4,
    place=RANGER, moves={74,345,73,235}, friendship=100, title="OBLIVIA SHAYMIN", guess={"title"},
    about="Shaymin, Lv. 30, from November 2010.\nA flower in Goldenrod changes its form.",
    text="A Shaymin that Rangers met in\nthe Oblivia region.\nIf you love flowers, show it to\nsomeone who loves them too in\nGoldenrod City."},
  {id=24, route="wfc", kind=MON, species=385, level=5, ot="SMR2010", otId=6260, otSecret=48628,
    moves={273,93,156,434}, item=201, friendship=100, title="Make a Wish with JIRACHI!", guess={},
    about="Jirachi, Lv. 5, from summer 2010.",
    text="A Jirachi that could be received\nover the Nintendo Wi-Fi\nConnection."},
  {id=54, route="wfc", kind=ITEM, item=ENIGMA_STONE, icons={380,381}, title="The Enigma Stone!", guess={},
    about="A strange stone, from summer 2010.\nThe museum in Pewter City knows more.",
    text="A mysterious stone. Something\nseems to be hidden in it.\nThe scientist in the museum of\nPewter City might know more\nabout it."},
  {id=53, route="wfc", kind=MON, species=151, level=5, ot="FAL2010", otId=10160, otSecret=39598, ribbon=PREMIER,
    place=WIFI, moves={1}, friendship=100, title="FALL 2010 MEW", guess={"title"},
    about="Mew, Lv. 5, from October 2010.",
    text="A Mew that could be received\nover the Nintendo Wi-Fi\nConnection."},
  {id=59, route="wfc", kind=MON, species=243, level=30, ot="WIN2011", otId=2071, otSecret=31693,
    pid=0x74550788, shiny=true, moves={192,396,245,311}, item=209, friendship=35, title="SHINY RAIKOU", guess={"title"},
    about="A shiny Raikou, Lv. 30, from 2011.\nThe first of the legendary trio.",
    text="A Raikou in unusual colors that\ncould be received over the\nNintendo Wi-Fi Connection."},
  {id=60, route="wfc", kind=MON, species=244, level=30, ot="WIN2011", otId=2141, otSecret=3136,
    pid=0x1382179C, shiny=true, moves={394,336,245,306}, item=210, friendship=35, title="SHINY ENTEI", guess={"title"},
    about="A shiny Entei, Lv. 30, from 2011.\nThe second of the legendary trio.",
    text="An Entei in unusual colors that\ncould be received over the\nNintendo Wi-Fi Connection."},
  {id=61, route="wfc", kind=MON, species=245, level=30, ot="WIN2011", otId=2211, otSecret=1980,
    pid=0x7AE975F0, shiny=true, moves={329,403,245,392}, item=212, friendship=35, title="SHINY SUICUNE", guess={"title"},
    about="A shiny Suicune, Lv. 30, from 2011.\nThe last of the legendary trio.",
    text="A Suicune in unusual colors that\ncould be received over the\nNintendo Wi-Fi Connection."},
}
MysteryGift.list = list
local byId = {}
for _, gift in ipairs(list) do byId[gift.id] = gift end
function MysteryGift.of(id) return byId[id] end

local function whole(v, low, high)
  return type(v) == "number" and v % 1 == 0 and v >= low and v <= high
end
local function words(v) return type(v) == "string" and v ~= "" end
local routes = {wireless=true, friend=true, wfc=true}

-- Whether a gift of the server or of a save can be shown and handed over.
function MysteryGift.sound(gift)
  if type(gift) ~= "table" or not whole(gift.id, 0, 2047) or not routes[gift.route]
    or not words(gift.title) or not words(gift.about) then return false end
  if gift.kind == EGG then return whole(gift.species, 1, ARCEUS) end
  if not words(gift.text) then return false end
  if gift.icons ~= nil then
    if type(gift.icons) ~= "table" then return false end
    for _, icon in ipairs(gift.icons) do if not whole(icon, 1, ARCEUS) then return false end end
  end
  if gift.kind == ITEM then return whole(gift.item, 1, ENIGMA_STONE) end
  if gift.kind ~= MON or not whole(gift.species, 1, ARCEUS) or not whole(gift.level, 1, 100) or not words(gift.ot)
    or not whole(gift.otId, 0, 65535) or not whole(gift.otSecret, 0, 65535) or not whole(gift.friendship, 0, 255)
    or type(gift.moves) ~= "table" or not whole(#gift.moves, 1, 4) then return false end
  for _, move in ipairs(gift.moves) do if not whole(move, 1, 467) then return false end end
  return (gift.pid == nil or whole(gift.pid, 1, 4294967295)) and (gift.item == nil or whole(gift.item, 1, ENIGMA_STONE))
    and (gift.ball == nil or whole(gift.ball, 1, 24)) and (gift.place == nil or whole(gift.place, 0, 111))
    and (gift.otGender == nil or whole(gift.otGender, 0, 1)) and (gift.metGame == nil or whole(gift.metGame, 1, 15))
    and (gift.ribbon == nil or gift.ribbon == false or gift.ribbon == CLASSIC or gift.ribbon == PREMIER)
end

-- ------- what the save keeps

-- received has the ids of all cards that came, cards the slots 1 to 3 with the
-- card's id and its date, and gifts the slots 1 to 8 with what the deliveryman
-- still has, and the slot of the card it came with. Both hold the gift itself,
-- so that it stays when the server no longer has it.
local function store(p) return require("src.core.game4.Profile").get(p, "mysteryGift") end

-- A gift that this version doesn't know (from a later one) stays in the save,
-- keeps its slot and is passed over.
local function entry(row, slot)
  local kept = row[tostring(slot)]
  return kept, kept and (MysteryGift.sound(kept.gift) and kept.gift or byId[kept.id])
end

local function free(row, count)
  for slot = 1, count do if not row[tostring(slot)] then return slot end end
end

function MysteryGift.card(p, slot) return entry(store(p).cards, slot) end
function MysteryGift.hasCard(p)
  for slot = 1, CARDS do if select(2, MysteryGift.card(p, slot)) then return true end end
  return false
end

-- Whether the present that came with a card still waits at the Poké Mart.
function MysteryGift.waiting(p, slot)
  for _, gift in pairs(store(p).gifts) do if gift.card == slot then return true end end
  return false
end

-- The first present the deliveryman has, and its slot.
function MysteryGift.next(p)
  local gifts = store(p).gifts
  for slot = 1, GIFTS do
    local _, gift = entry(gifts, slot)
    if gift then return gift, slot end
  end
end

-- A copy for when the save can't be written, and back to it.
local function copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copy(v) end
  return out
end
function MysteryGift.keep(p) return copy(store(p)) end
function MysteryGift.restore(p, kept) p.mysteryGift = kept end

-- ------- receiving

-- Those of the server's list that were never received, or thrown away before
-- the deliveryman was seen. Nintendo WFC finds all of them, the other two ways
-- only what was given out that way.
function MysteryGift.offers(p, route, gifts)
  local received, out = store(p).received, {}
  for _, gift in ipairs(gifts) do
    if MysteryGift.sound(gift) and (route == "wfc" or gift.route == route) and not received[tostring(gift.id)] then out[#out+1] = gift end
  end
  return out
end

-- Nil, or the message of bank 247 that says why it can't be received.
function MysteryGift.refusal(p, gift)
  local mine = store(p)
  if mine.received[tostring(gift.id)] then return 23 end
  if gift.kind ~= EGG and not free(mine.cards, CARDS) then return 26 end
  if not free(mine.gifts, GIFTS) then return 22 end
end

-- Answers with the slot of its card, or 0 for the Egg, which has none.
function MysteryGift.receive(p, gift)
  if MysteryGift.refusal(p, gift) then return false end
  local mine = store(p)
  local card = gift.kind ~= EGG and free(mine.cards, CARDS) or nil
  mine.received[tostring(gift.id)] = true
  if card then mine.cards[tostring(card)] = {id=gift.id, date=os.date("%Y-%m-%d"), gift=copy(gift)} end
  mine.gifts[tostring(free(mine.gifts, GIFTS))] = {id=gift.id, card=card, gift=copy(gift)}
  return card or 0
end

-- With its card a present that was never fetched goes too. It can be received
-- again then.
function MysteryGift.trash(p, slot)
  local mine = store(p)
  local card = mine.cards[tostring(slot)]
  if not card then return end
  if MysteryGift.waiting(p, slot) then
    mine.received[tostring(card.id)] = nil
    for key, gift in pairs(mine.gifts) do if gift.card == slot then mine.gifts[key] = nil end end
  end
  mine.cards[tostring(slot)] = nil
end

-- MysteryGiftApp_IsSpecialCard: whether it comes with the big show, from the
-- landmark. Films have those from 3 to 14 and events from 2010 on 65 to 71. The
-- American cards say only "Pokémon Event", so none of the list has it.
function MysteryGift.special(gift)
  local place = gift.kind == MON and gift.place or EVENT
  return place >= 3 and place <= 14 or place >= 65 and place <= 71
end

-- ------- the deliveryman

function MysteryGift.fits(p, gift)
  if gift.kind == ITEM then return Inventory.space(p, gift.item) >= 1 end
  return #p.party < 6
end

-- The Pokémon as it is handed over, apart from where it goes.
function MysteryGift.mon(cart, p, gift, random)
  random = random or math.random
  local mon = Identity.new(cart, gift.species, random)
  mon.species, mon.level, mon.item, mon.ball = gift.species, gift.level, gift.item, gift.ball or CHERISH_BALL
  mon.ot, mon.otId, mon.otSecret, mon.otGender, mon.fateful = gift.ot, gift.otId, gift.otSecret, gift.otGender or 0, true
  mon.pid = gift.pid or mon.pid
  while not gift.pid and Shiny.native(p, mon) do mon.pid = random(0,65535)*65536 + random(0,65535) end
  mon.gender = Identity.decide(cart, gift.species, mon.pid, gift.level)
  mon.friendship, mon.moves = gift.friendship, {unpack(gift.moves)}
  mon.ribbons = gift.ribbon ~= false and {[gift.ribbon or CLASSIC]=true} or nil
  Memo.met(p, mon)
  mon.metLocation = 3000 + (gift.place or EVENT)
  local origin = gift.metGame or gift.older and 10 or HEARTGOLD
  mon.metGame = origin ~= Cart.gameVersionId(cart) and origin or nil
  return mon
end

-- Hands over what is in a slot. set(var, value) stores a variable.
function MysteryGift.give(cart, p, slot, set, random)
  local kept, gift = entry(store(p).gifts, slot)
  if not gift then return end
  if gift.kind == ITEM then
    if gift.item == ENIGMA_STONE then set(enigmaVar, enigmaKey) end
    Inventory.add(p, gift.item, 1)
  elseif gift.kind == EGG then
    Egg.receive(cart, p, {species=gift.species, eggLocation=3000+RANGER, fateful=true})
  else
    if gift.species == ARCEUS and (p.vars[tostring(arceusVar)] or 0) == 0 then set(arceusVar, 1) end
    EventMons.join(cart, p, MysteryGift.mon(cart, p, gift, random))
  end
  store(p).gifts[tostring(slot)] = nil
  return kept
end

-- What the deliveryman says about it, with the words that go in: the bank and
-- the message. text is a Dialogue.
function MysteryGift.message(text, p, gift, given)
  if gift.kind == ITEM then
    local name = text:message(222, gift.item)
    if given then return bank, 9, {p.name, name} end
    return bank, 5, {name}
  end
  if given and gift.kind == EGG then return bank, 13, {p.name} end
  if given then return bank, 7, {p.name, text:message(238, gift.species)} end
  return bank, 4, {}
end

return MysteryGift
