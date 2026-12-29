-- The Battle Castle's screen for the player's own Pokémon: healing, Berries
-- and items for Castle Points, and better ranks of both
-- (battle_castle_party_app.c).
local Binary = require("src.import.gen5.Binary")
local Screen = require("src.core.game4.frontier.CastleScreen")
local Party = setmetatable({},Screen)
Party.__index = Party
local floor = math.floor
local HEAL, RENTAL = 0, 1
local select, decide, page, healed, given = 1500, 1501, 1504, 1516, 1571
local PAGE, RETURN = 6, 6

function Party.new(app,challenge)
  local self=Screen.new(Party,app,challenge,31)
  self.mons={}
  for i=1,3 do self:refresh(i) end
  return self
end

-- After anything has changed.
function Party:refresh(i) self.mons[i]=self.challenge:fighter(i) end

local function costs(self,name,index) return Binary.reader(self.cart:table("castle."..name)).u16(index*2) end
local function nickname(self,i)
  local record=self.challenge.party[i]
  return record.nickname or self.text:message(237,record.species)
end

-- ------- a rank up

-- texts are what the new rank can do, by the old one. Answers with whether it
-- was bought.
function Party:better(kind,texts)
  local c=self.challenge
  local rank=c:rank(kind)
  local cost=costs(self,"rankCosts",kind*3+rank)
  self:say(38,{cost})
  if not self:asks() then return false end
  if c:points()<cost then
    self:tell(41)
    return false
  end
  c:spend(cost)
  c:setRank(kind,rank+1)
  self:say(texts[rank],{[6]=self.p.name})
  self:advance()
  return true
end

-- ------- healing

-- Which of the three does something for a Pokémon: HP, PP, both.
local function helps(self,i,what)
  local mon=self.mons[i]
  local used
  for _,move in ipairs(mon.moves) do if mon.pp[move.key]<move.maxPP then used=true end end
  return what~=1 and mon.hp<mon.maxHp or what~=0 and used or false
end

local function heal(self,i,what)
  local record,mon=self.challenge.party[i],self.mons[i]
  if what~=1 then record.hp=mon.maxHp end
  if what~=0 then record.pp={} end
  self:say(34+what,{nickname(self,i)})
  self:effect(healed)
  self:sparkle(8,64*i,62)
  self:refresh(i)
  self:advance()
end

-- True once somebody is healed.
function Party:healing()
  local c,i=self.challenge,self.at+1
  while true do
    local rank,items=c:rank(HEAL),{{19,0,24},{20,1,24},{21,2,24}}
    for n=3,rank+1,-1 do items[n]=nil end
    if rank<3 then items[#items+1]={22,3,rank==1 and 25 or 26} end
    items[#items+1]={23,nil,28}
    local what=self:pick(items)
    if not what then return false end
    if what==3 then
      if self:better(HEAL,{42,43}) then self:grown(204,100) end
    else
      local cost=costs(self,"healCosts",what)
      self:say(55,{cost})
      if self:asks() then
        if c:points()<cost then self:tell(32)
        elseif not helps(self,i,what) then self:tell(37)
        else
          c:spend(cost)
          heal(self,i,what)
          return true
        end
      end
    end
  end
end

-- ------- Berries and items

-- Each place has where up, down, left and right lead. RETURN goes back to
-- where one came from.
local ways={[0]={0,2,0,1},{1,3,0,1},{0,4,2,3},{1,5,2,3},{2,6,4,5},{3,6,4,5},{5,6,6,6}}

-- What is on the page, from 0, or nil for an empty place.
function Party:offer(place)
  local shop=self.shop
  local index=shop.page*PAGE+place
  if place>=PAGE or index>=shop.count then return end
  return costs(self,shop.berries and "berries" or "items",index),costs(self,shop.berries and "berryCosts" or "itemCosts",index)
end

-- BattleCastlePartyApp_AnimatePressedButton: button is a place, "back" or
-- "next".
local function press(self,button)
  local shop=self.shop
  shop.pressed={button=button,bank=6}
  self:wait(4)
  shop.pressed.bank=5
  self:wait(2)
  shop.pressed=nil
end

local function point(self,to,from)
  self.shop.at,self.shop.from,self.since=to,from,self.time
  self:effect(select)
end

-- BattleCastle_HandleItemGridInput: a place, "back", "next" or nil.
local function browse(self)
  self:wait()
  local keys,shop=self.keys,self.shop
  local at=shop.at
  if keys.touch then
    local x,y=keys.touch[1],keys.touch[2]
    local place
    if y>=32 and y<152 then place=floor((y-32)/40)*2+(x>=128 and 1 or 0)
    elseif y>=160 and x>=200 then place=RETURN
    elseif y>=160 and x<40 then return "back"
    elseif y>=160 and x<80 then return "next" end
    if place then point(self,place) else self:turn() end
    return place
  end
  for i,way in ipairs({"up","down","left","right"}) do
    if keys[way] then
      local to=ways[at][i]
      if at==RETURN and i==1 and shop.from then to=shop.from end
      if to~=at then point(self,to,to==RETURN and at or nil)
      elseif i==3 and at%2==0 and at<PAGE then return "back"
      elseif i==4 and at%2==1 then return "next" end
      return
    end
  end
  if keys.a then return at elseif keys.b then return RETURN end
end

-- True once the Pokémon holds something new. The grid opens on the first page
-- each time, but stays as it is while something on it is considered.
function Party:shopping(berries)
  local c,i=self.challenge,self.at+1
  local record=c.party[i]
  local ranks=berries and {8,8,32} or {12,12,27}
  self.message=nil
  self.shop={berries=berries,count=ranks[c:rank(RENTAL)],page=0,at=0}
  self.since=self.time
  local shop=self.shop
  local last=floor((shop.count-1)/PAGE)
  while true do
    local did=browse(self)
    if did=="back" or did=="next" then
      self:effect(page)
      press(self,did)
      shop.page=(shop.page+(did=="back" and -1 or 1))%(last+1)
    elseif did==RETURN then
      self:effect(decide)
      press(self,RETURN)
      self.shop=nil
      return false
    elseif did and self:offer(did) then
      self:effect(decide)
      press(self,did)
      shop.chosen=did
      local item,cost=self:offer(did)
      self:say(55,{cost})
      local sure=self:asks()
      if sure and c:points()<cost then
        self:tell(32)
        sure=false
      elseif sure and record.item then
        self:tell(60,{nickname(self,i),self.text:message(223,record.item)})
        self:say(61)
        sure=self:asks()
      end
      if sure then
        self.shop=nil
        c:spend(cost)
        record.item=item
        self:refresh(i)
        self:say(59,{nickname(self,i),self.text:message(222,item)})
        self:effect(given)
        self:sparkle(16,64*i,62)
        self:advance()
        return true
      end
      self.message,shop.chosen=nil,nil
    end
  end
end

function Party:renting()
  while true do
    local rank=self.challenge:rank(RENTAL)
    local items={{44,1,48}}
    if rank>1 then items[2]={45,2,49} end
    if rank<3 then items[#items+1]={46,3,rank==1 and 50 or 51} end
    items[#items+1]={47,nil,53}
    local what=self:pick(items)
    if not what then return false end
    if what==3 then
      if self:better(RENTAL,{68,69}) then self:grown(211,106) end
    elseif self:shopping(what==1) then return true end
  end
end

-- HEAL, RENTAL or CANCEL
function Party:open()
  local done
  repeat
    local what=self:pick({{9,1,14},{10,2,15},{13,nil,18}})
    if not what then return end
    if what==1 then done=self:healing() else done=self:renting() end
  until done
end

return Party
