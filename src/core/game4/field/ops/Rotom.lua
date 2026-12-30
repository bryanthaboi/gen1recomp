-- Pokémon with forms in scripts: the machines of the Rotom room in Silph Co.
-- (scr_seq_0838, scrcmd_c.c), and what others ask about forms: 398, 659, 673
-- to 676, 696, 806 and 827. The party counts from 0.
local Forms=require("src.core.game4.Forms")
local Roster=require("src.core.game4.battle.Roster")
local Seen=require("src.core.game4.dex.Seen")
local ROTOM,GIRATINA=479,487

local function member(s,slot) return s.p.party[s:get(slot)+1] end
local function formOf(s,slot,to)
  local record=member(s,slot)
  s:set(to,record and record.form or 0)
end

-- Heat, Wash, Frost, Fan and Mow: whether one of the player's is in it, here,
-- in the Day Care or in a Box. The machines of the others stand empty.
local function owned(s,...)
  local p,has=s.p,{}
  for _,list in ipairs({p.party,p.daycare and p.daycare.mons or {},p.box or {}}) do
    for _,record in pairs(list) do
      if record.species==ROTOM and not record.egg then has[record.form or 0]=true end
    end
  end
  for form,to in ipairs({...}) do s:set(to,has[form]==true) end
end

return {ops={
  [398]={"MonGetMove","hhh",run=function(s,to,slot,move)
    local record=member(s,slot)
    s:set(to,record and record.moves[s:get(move)+1] or 0)
  end},
  -- Only the number: ability and stats stay (SetMonData).
  [659]={"SetMonForm","hh",run=function(s,slot,form)
    local record=member(s,slot)
    form=Forms.valid(record.species,s:get(form))
    record.form=form>0 and form or nil
    Roster.sync(s.p)
  end},
  [673]={"GetOwnedRotomForms","hhhhh",run=owned},
  [674]={"CountTranformedRotomsInParty","hh",run=function(s,to,first)
    local count,at=0,255
    for i,record in ipairs(s.p.party) do
      if record.species==ROTOM and (record.form or 0)>0 and not record.egg then
        count,at=count+1,at==255 and i-1 or at
      end
    end
    s:set(first,at)
    s:set(to,count)
  end},
  -- slot is the move that goes if there are four without one of a machine.
  [675]={"UpdateRotomForm","hhhh",run=function(s,who,slot,_,form)
    local record=member(s,who)
    Forms.rotom(s.cart,record,s:get(form),s:get(slot))
    Seen.catch(s.p,record)
    Roster.sync(s.p)
  end},
  [676]={"GetPartyMonForm","hh",run=formOf},
  [827]={"GetPartyMonForm2","hh",run=formOf},
  [806]={"ShayminRevertToLandForm","",run=function(s)
    coroutine.yield("task",require("src.core.game4.field.Shaymin").whirl(s.game))
  end},
  -- The Distortion World holds every Giratina in its Origin Forme.
  [696]={"UpdatePartyGiratinaFormsAndCaughtFlags","h",run=function(s,origin)
    for _,record in ipairs(s.p.party) do
      if record.species==GIRATINA and not record.egg then
        if s:get(origin)>0 then Forms.set(s.cart,record,1) else Forms.held(s.cart,record) end
      end
      if not record.egg then Seen.catch(s.p,record) end
    end
    Roster.sync(s.p)
  end},
}}
