-- The 32 events of the Battle Arcade's board and what they do
-- (battle_arcade_data.c). 0 to 8 befall the opponent, 9 to 17 the same things
-- the player, 18 to 26 are for both and 27 to 31 are special.
local Abilities = require("src.core.game4.battle.Abilities")
local Binary = require("src.import.gen5.Binary")
local Events = {SWAP=27,ONE=28,SKIP=29,NOTHING=30,THREE=31,LEVEL=17,NONE=32}
local floor, max, min = math.floor, math.max, math.min

-- BattleArcade_GetEventColor, for the odds and for who is named.
function Events.color(id) return id<9 and 0 or id<18 and 1 or id<27 and 2 or 3 end

local POISON,GROUND,STEEL,FIRE,ICE=3,4,8,10,15
-- Which types and abilities a condition has no hold on.
local spared={
  poison={[POISON]=true,[STEEL]=true,abilities={[Abilities.IMMUNITY]=true}},
  paralyze={[GROUND]=true,abilities={[Abilities.LIMBER]=true}},
  burn={[FIRE]=true,abilities={[Abilities.WATER_VEIL]=true}},
  sleep={abilities={[Abilities.INSOMNIA]=true,[Abilities.VITAL_SPIRIT]=true}},
  freeze={[ICE]=true,abilities={[Abilities.MAGMA_ARMOR]=true}},
}
local function immune(mon,kind)
  local list=spared[kind]
  return list[mon.primary] or list[mon.secondary] or list.abilities[mon.ability] or false
end

-- self is a challenge, list the team in question, and one:fighter what its
-- member i is in numbers. eventNoEffect in the original is self.failed.
local function hurt(self,list,mons)
  for i,one in ipairs(list) do
    local all=mons[i].maxHp
    one.hp=all-(floor(all*1.2)-all)
  end
end
local function all(kind)
  return function(self,list,mons)
    local safe=0
    for i,one in ipairs(list) do
      if immune(mons[i],kind) then safe=safe+1 else one.status=kind end
    end
    if safe>=#list then self.failed=true end
  end
end
-- Only one falls asleep or is frozen: the first that can be, from a chosen one.
local function single(kind)
  return function(self,list,mons)
    local at=self.number%#list
    for _=1,#list do
      if not immune(mons[at+1],kind) then
        local one=list[at+1]
        one.status=kind
        -- The original counts the turn in which it wakes up.
        if kind=="sleep" then one.sleep=self.roll()%4+1 end
        return
      end
      at=(at+1)%#list
    end
    self.failed=true
  end
end
-- Offset and count by round: below 3, below 6 and from then on.
local function present(tables)
  return function(self,list)
    local row=tables[self.round<3 and 1 or self.round<6 and 2 or 3]
    local item=Binary.reader(self.cart:tableAt(80,row[1],row[2]*2)).u16(self.number%row[2]*2)
    for _,one in ipairs(list) do one.item=item end
  end
end
local function grow(self,list)
  for _,one in ipairs(list) do self:raise(one,3) end
end
local befall={[0]=hurt,all("poison"),all("paralyze"),all("burn"),single("sleep"),single("freeze"),
  present({{0x11FC8,8},{0x12052,20},{0x11FF8,10}}),present({{0x1200C,11},{0x12038,13},{0x12022,11}}),grow}

local shared={
  [18]=function(self) self.weather="sun" end,
  [19]=function(self) self.weather="rain" end,
  [20]=function(self) self.weather="sand" end,
  [21]=function(self) self.weather="hail" end,
  [22]=function(self) self.weather="fog" end,
  [23]=function(self) self.twisted=true end, -- Trick Room
  [24]=function(self) self.speed=min(7,self.speed+1) end,
  [25]=function(self) self.speed=max(0,self.speed-1) end,
  [26]=function(self) self.random=true end,
}

-- BattleArcade_ApplyEvent. What is left does its work in the scripts.
function Events.apply(self,id)
  if id>=18 then
    if shared[id] then shared[id](self) end
    return
  end
  local own=id>=9
  local list,mons=own and self.party or self.foes,{}
  for i in ipairs(list) do mons[i]=own and self:fighter(i) or self:foe(i) end
  befall[id%9](self,list,mons)
end

return Events
