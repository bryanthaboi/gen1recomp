-- Where and when a Pokémon joined, as its record keeps it, and the Trainer
-- Memo that tells it (trainer_memo.c). Places are landmark numbers. From 2000
-- on they are people and from 3000 on places off the map.
local Maps = require("src.core.game4.Maps")
local Actors = require("src.core.game4.Actors")
local Identity = require("src.core.game4.Identity")
local Memo = {}
local bank = 302
local linkTrade,mystery,ranger,faraway,park = 2001,2012,3001,3002,55
-- By the number of the game a Pokémon in the Pal Park was met in: Hoenn,
-- Kanto, Johto, the distant land, and dashes for all others.
local regions={2005,2005,2005,2003,2003,[7]=2004,[8]=2004,[15]=2008}
-- The Day-Care Couple, a trade, the traveling man, Riley, Cynthia, Mr.
-- Pokémon and Primo give Eggs away. All others are found.
local givers = {[2000]=true,[2001]=true,[2009]=true,[2010]=true,[2011]=true,[2013]=true,[2014]=true}

local function today() return os.date("%Y-%m-%d") end
local function here(p) return Maps[p.map] and Maps[p.map].section end

-- For one that was caught, given or hatched here, and for an Egg.
function Memo.met(p,record)
  record.metLocation,record.metLevel,record.metDate=here(p),record.level,today()
end
function Memo.egg(record) record.eggDate=record.eggDate or today() end

-- Whether the player is its first Trainer. A record without one is the
-- player's own.
function Memo.mine(player,record)
  local gender=player.sprite==Actors.female and 1 or 0
  -- Loaded late: a Profile needs the party, which needs this.
  return require("src.core.game4.Profile").owns(player,record) and (record.otGender==nil or record.otGender==gender)
end

local function place(text,id)
  if not id or id==0 then return text:message(281,mystery%1000) end
  local from=id<2000 and 279 or id<3000 and 281 or 280
  return text:message(from,id<2000 and id or id%1000) or text:message(280,faraway%1000)
end

-- Saves from before this have no dates, and Pokémon that were caught then not
-- even a place. Dashes stand for what isn't known.
local function date(text,when)
  local year,month,day=tostring(when or ""):match("^%d%d(%d%d)%-(%d%d)%-(%d%d)$")
  if not year then return "--","---","--" end
  return year,text:message(239,math.max(1,math.min(12,tonumber(month)))-1),tostring(tonumber(day))
end

-- Its first line and its text, from the highest of its six values. The search
-- for that begins at another one for each personality.
local traits={71,76,81,86,91,96}
local function characteristic(record)
  local ivs=record.ivs or {}
  local first=(record.pid or 0)%6
  local best,index=-1,0
  for i=0,5 do
    local at=(first+i)%6
    local iv=ivs[at+1] or record.iv or 15
    if iv>best then best,index=iv,at end
  end
  return traits[index+1]+best%5
end
-- By the stat that its nature raises: Attack, Defense, Speed, and the two
-- special ones.
local tastes={[0]=65,69,67,66,68}
local function taste(record)
  local nature=Identity.nature(record)
  local up,down=math.floor(nature/5),nature%5
  return up==down and 70 or tastes[up]
end

-- The message about its past and the lines the other two start on. Nil for the
-- last when it isn't shown.
local function past(record,mine)
  local at,met=record.eggLocation or 0,record.metLocation or 0
  if at==0 then
    if met==park then return 64,6,7 end
    if record.fateful then return mine and 56 or 57,7,8 end
    if met==linkTrade then return 51,6,7 end
    return mine and 49 or 50,6,7
  end
  local other=mine and 0 or 1
  if record.fateful then return (at==2002 and 62 or at==ranger and 60 or 58)+other,9 end
  return (givers[at] and 54 or 52)+other,8,9
end

-- Pairs of a line, from 1, and the text that starts there.
function Memo.lines(text,player,record)
  local mine=Memo.mine(player,record)
  local year,month,day=date(text,record.metDate)
  local location=place(text,record.metLocation)
  local starter=record.isStarter and not record.metLocation
  if starter then location=place(text,126) end -- New Bark Town
  local level=record.metLevel and tostring(record.metLevel) or starter and "5" or "--"
  local eggYear,eggMonth,eggDay=date(text,record.eggDate)
  local origin=place(text,record.eggLocation)
  local function say(id,vars) return text:message(bank,id,vars,{plain=true,inks=true}) or "" end
  if record.egg then
    local id=record.fateful and (mine and record.eggLocation==ranger and 104 or 103) or mine and 101 or 102
    if not mine then eggYear,eggMonth,eggDay,origin=year,month,day,location end
    local left=record.eggCycles or 0
    return {{1,say(id,{"","","","","",eggYear,eggMonth,eggDay,origin})},
      {6,say(left<=5 and 105 or left<=10 and 106 or left<=40 and 107 or 108)}}
  end
  local id,trait,food=past(record,mine)
  if id==64 then location=place(text,regions[record.metGame] or 2007) end
  local lines={{1,say(24+Identity.nature(record))},
    {2,say(id,{year,month,day,level,location,eggYear,eggMonth,eggDay,origin})},
    {trait,say(characteristic(record))}}
  if food then lines[4]={food,say(taste(record))} end
  return lines
end

return Memo
