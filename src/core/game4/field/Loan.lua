-- Pokémon with a Trainer of their own, from the in-game trade table
-- (npc_trade.c): trades, and Kenya the Spearow, who only comes along to
-- deliver the letter it holds to Route 31.
local Binary = require("src.import.gen5.Binary")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Memo = require("src.core.game4.summary.Memo")
local Seen = require("src.core.game4.dex.Seen")
local Language = require("src.core.game4.dex.Language")
local Loan = {}

function Loan.record(cart,dialogue,index,level)
  local t=Binary.reader(cart:member("a/1/1/2",index))
  local ivs={}
  for i=1,6 do ivs[i]=t.u32(4*i) end
  local mon={species=t.u32(0),level=level or t.u32(76),ivs=ivs,
    nickname=dialogue:message(200,index),ot=dialogue:message(200,13+index),
    otId=t.u32(32),otGender=t.u32(64),pid=t.u32(56),item=t.u32(60),ability=t.u32(28)}
  -- Lt. Surge's Pikachu is French. English needs no note.
  if t.u32(72)~=2 then mon.language=t.u32(72) end
  Identity.prepare(cart,mon)
  -- A trade counts as a link trade.
  mon.metLocation,mon.metLevel,mon.metDate=2001,mon.level,os.date("%Y-%m-%d")
  return mon
end

-- A foreign Pokémon in a save from before its language was kept. Only what
-- came by a trade is worth a look at the table.
function Loan.recognize(cart,p)
  local traded={}
  for _,records in ipairs({p.party or {},p.box or {},p.daycare and p.daycare.mons or {}}) do
    for _,record in ipairs(records) do
      if record.metLocation==2001 and not record.language then traded[#traded+1]=record end
    end
  end
  if not traded[1] then return end
  for index=0,12 do
    local t=Binary.reader(cart:member("a/1/1/2",index))
    local language=t.u32(72)
    for _,record in ipairs(language~=2 and traded or {}) do
      if record.otId==t.u32(32) and record.pid==t.u32(56) then
        record.language=language
        Language.note(p,t.u32(0),language)
        Language.note(p,record.species,language)
      end
    end
  end
end

function Loan.command(s,op,a,b,c)
  local p=s.p
  if op==362 then
    if #p.party>=6 then return end
    p.party[#p.party+1]=Loan.record(s.cart,s.game.dialogue,a,b)
    Memo.met(p,p.party[#p.party])
    Roster.prepare(s.cart,p)
    Seen.catch(p,p.party[#p.party])
  elseif op==363 then
    local t=Binary.reader(s.cart:member("a/1/1/2",a))
    local mon=p.party[s:get(b)+1]
    local healthy=0
    for _,other in ipairs(p.party) do
      if not other.egg and (other.hp or 0)>0 then healthy=healthy+1 end
    end
    s:set(c,not (mon and mon.species==t.u32(0) and mon.otId==t.u32(32) and mon.pid==t.u32(56)) and 1
      or mon.capsule and 3 or healthy<2 and 4 or mon.item and 2 or 0)
  elseif op==364 then
    table.remove(p.party,s:get(a)+1)
    Roster.prepare(s.cart,p)
  end
end

return Loan
