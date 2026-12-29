-- The Game Corners: 668, 670 and 780.
local floor=math.floor

-- The man in Celadon can't tell for those that can't be taught Hidden Power:
-- Caterpie, Metapod, Weedle, Kakuna, Magikarp, Ditto, Wobbuffet, Smeargle,
-- Wurmple, Silcoon, Cascoon, Wynaut, Beldum, Kricketot, Burmy and Combee.
local silent={}
for _,species in ipairs({10,11,13,14,129,132,202,235,265,266,268,360,374,401,412,415}) do silent[species]=true end

-- GetHiddenPowerPowerType. Number 9 is no type of its own.
local function hiddenPower(mon)
  local ivs,bits=mon.ivs or mon.iv,0
  for i=1,6 do
    local iv=type(ivs)=="table" and ivs[i] or tonumber(ivs) or 15
    bits=bits+iv%2*2^(i-1)
  end
  local kind=floor(bits*15/63)+1
  return kind>=9 and kind+1 or kind
end

return {ops={
  [668]={"BufferTypeName","bh",run=function(s,slot,kind)
    s.buffers[slot+1]=s.game.dialogue:message(735,s:get(kind))
  end},
  [670]={"GetHiddenPowerType","hh",run=function(s,slot,to)
    local mon=s.p.party[s:get(slot)+1]
    -- An Egg is told like any other.
    s:set(to,silent[mon.species] and not mon.egg and 65535 or hiddenPower(mon))
  end},
  -- The table and the city only chose a slot machine's luck, elsewhere.
  [780]={"CasinoGame","bb",run=function(s)
    local game,over=s.game
    game.menu=require("src.core.game4.VoltorbFlip").new(game,function()
      game.menu,game.fieldPanel,over=nil,nil,true
    end)
    game.fieldPanel=true
    coroutine.yield("task",{update=function() return over end})
  end},
}}
