-- Small questions the events ask about the player's money, Bag and Pokémon,
-- and Goldenrod's daily lottery.
local Inventory=require("src.core.game4.Inventory")
local Checks={}

-- Today's number. It is worked out from the day instead of being rolled, so
-- continuing an older save can't change it.
local function lottery(p)
  local day=tonumber(p.lottery or p.day) or 0
  return math.floor(((day%2^20+p.trainerId)*1103515245+12345)%2^32/65536)
end

-- LotoId_CountDigitsMatched compares from the last digit.
local function matching(a,b)
  local count=0
  while count<5 and a%10==b%10 do
    a,b,count=math.floor(a/10),math.floor(b/10),count+1
  end
  return count
end

-- The best match in a list and its position. The first of equals wins.
local function best(p,number,list)
  local digits,at=0,0
  for i,mon in ipairs(list) do
    local n=mon.egg and 0 or matching(number,(mon.otId or p.trainerId)%65536)
    if n>digits then digits,at=n,i-1 end
  end
  return digits,at
end

function Checks.command(s,op,a,b,c,d)
  local p=s.p
  if op==111 then p.money=math.max(0,p.money-a)
  elseif op==112 then s:set(a,p.money>=b)
  elseif op==503 then s:set(a,lottery(p))
  elseif op==504 then
    local number=s:get(d)
    local digits,at=best(p,number,p.party)
    local boxed,slot=best(p,number,p.box)
    -- The party goes first when both match as well.
    local inBox=boxed>digits
    s:set(a,inBox and slot or at);s:set(b,inBox and boxed or digits);s:set(c,inBox)
  elseif op==506 then
    local mon=p.box[s:get(b)+1]
    s.buffers[a+1]=mon and (mon.nickname or s.game.dialogue:message(237,mon.species))
  elseif op==522 then s:set(a,os.date("*t").hour)
  elseif op==541 then
    -- c is the alignment: 0 left, 1 right, 2 with leading zeros.
    s.buffers[a+1]=(c==0 and "%d" or c==2 and "%0"..d.."d" or "%"..d.."d"):format(s:get(b))
  elseif op==669 then s:set(b,Inventory.count(p,s:get(a)))
  elseif op==688 then
    -- Only Pokémon from a special event carry the mark.
    local slot,species=255,s:get(b)
    for i=#p.party,1,-1 do
      local mon=p.party[i]
      if mon.fateful and mon.species==species and not mon.egg then slot=i-1 end
    end
    s:set(a,slot)
  end
end

return Checks
