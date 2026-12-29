-- The Battle Castle's screen for the next opponent's Pokémon: who they are,
-- their stats and moves, and their level, all for Castle Points
-- (battle_castle_opponent_app.c).
local Screen = require("src.core.game4.frontier.CastleScreen")
local Foes = setmetatable({foes=true},Screen)
Foes.__index = Foes
local INFO = 2
local bought, higher, lower = 1571, 1586, 1587
local UP, DOWN = 1, 2
local cost = {check=1,stats=2,moves=5,rank=50,[UP]=1,[DOWN]=15}

function Foes.new(app,challenge)
  local self=Screen.new(Foes,app,challenge,33)
  self.mons={}
  for i=1,3 do self:refresh(i) end
  return self
end

function Foes:refresh(i) self.mons[i]=self.challenge:foe(i) end
function Foes:rank() return self.challenge:rank(INFO) end

local function name(self,i) return self.text:message(237,self.challenge.foes[i].species) end

-- Asks for a price. nil if there are too few points, after the player read
-- so, and false for NO.
local function pay(self,id,price,short)
  self:say(id,{price})
  if not self:asks() then return false end
  if self.challenge:points()<price then
    self:tell(short)
    return
  end
  self.challenge:spend(price)
  return true
end

-- True if the menu of the Pokémon is over with it.
local function check(self,i)
  local paid=pay(self,16,cost.check,28)
  if paid==false then return false end
  if paid then
    self.challenge.known[i].checked=true
    self:say(20,{name(self,i)})
    self:effect(bought)
    self:wait()
    self:advance()
  end
  return true
end

local function level(self,i)
  local known=self.challenge.known[i]
  self:say(21)
  local way=self:pick({{22,UP},{23,DOWN},{24}})
  if not way then return false end
  if known.level==way then
    self:tell(way==UP and 29 or 30)
    return true
  end
  local paid=pay(self,25,cost[way],28)
  if paid==false then return false end
  if paid then
    self:say(way==UP and 31 or 32)
    self:effect(way==UP and higher or lower)
    -- The other way leads back to 50.
    known.level=known.level==0 and way or 0
    self:refresh(i)
    self:sparkle(way==UP and 9 or 10,16+64*i,50)
    self:advance()
  end
  return true
end

-- "menu" for the first menu, "over" for none.
local function summary(self,i)
  local c=self.challenge
  local known=c.known[i]
  while true do
    local rank,items=self:rank(),{}
    if not known.stats then items[1]={33,"stats",37} end
    if rank~=1 and not known.moves then items[#items+1]={34,"moves",38} end
    if rank~=2 then items[#items+1]={35,"rank",39} end
    items[#items+1]={36,nil,41}
    local what=self:pick(items)
    if not what then return "menu" end
    if what=="rank" then
      local paid=pay(self,91,cost.rank,82)
      if paid then
        c:setRank(INFO,rank+1)
        self:say(95,{[6]=self.p.name})
        self:advance(true)
        self:grown(200,105)
      end
    else
      local paid=pay(self,what=="stats" and 43 or 79,cost[what],what=="stats" and 46 or 82)
      if paid==nil then return "over" end
      if paid then
        known[what]=true
        self:say(what=="stats" and 47 or 83)
        self:effect(bought)
        self:wait(2)
        self:advance()
        return "menu"
      end
    end
  end
end

-- CHECK until it is done, LEVEL, SUMMARY until all is bought, and CANCEL
function Foes:open()
  local i=self.at+1
  local known=self.challenge.known[i]
  while true do
    local items={}
    if not known.checked then items[1]={8,"check",12} end
    items[#items+1]={9,"level",13}
    if not known.stats or not known.moves or self:rank()~=2 then items[#items+1]={10,"summary",14} end
    items[#items+1]={11,nil,15}
    local what=self:pick(items)
    if not what then return end
    if what=="check" then if check(self,i) then return end
    elseif what=="level" then if level(self,i) then return end
    elseif summary(self,i)=="over" then return end
  end
end

return Foes
