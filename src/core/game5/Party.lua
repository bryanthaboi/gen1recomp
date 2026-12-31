-- Slot numbers are one-based in both the user interface and the profile.
local Species = require("src.core.game5.Species")
local bit = require("bit")
local Party = {}

function Party.swap(p,i,j)
  local team=p.party
  if not team[i] or not team[j] then return false,"Invalid slot." end
  team[i],team[j]=team[j],team[i]
  return true
end

function Party.heal(data,p)
  for _,mon in ipairs(p.party) do
    mon.hp,mon.status,mon.sleepTurns=mon.egg and 0 or mon.maxHp,nil,nil
    for _,move in ipairs(mon.moves) do move.pp=data:pp(move) end
  end
end

-- 0x0200c7f4
Party.forms={[201]=28,[351]=4,[386]=4,[412]=3,[413]=3,[421]=2,[422]=2,[423]=2,[479]=6,[487]=2,
  [492]=2,[550]=2,[555]=2,[585]=4,[586]=4,[648]=2}
local together={[351]=true,[421]=true,[555]=true,[648]=true}

-- 0x0200c914, 0x0200ca98
function Party.sight(p,mon)
  local id=Species.key(mon.id)
  local form=require("src.core.game5.battle.Data").formIndex(mon.id,mon.form)
  -- A page of another species has only that one's forms.
  if id~=tostring(mon.id) then form=0 end
  local look=(mon.gender==1 and 2 or 1)*(mon.shiny and 4 or 1)
  if not p.seen[id] then
    p.dexShown=p.dexShown or {}
    p.dexShown[id]={form=form,look=look}
  end
  p.seen[id]=true
  p.seenLooks=p.seenLooks or {}
  p.seenLooks[id]=bit.bor(p.seenLooks[id] or 0,look)
  local count=Party.forms[mon.id]
  local mask=together[mon.id] and 2^count-1 or 2^form
  local function mark(key)
    p[key]=p[key] or {}
    p[key][id]=bit.bor(p[key][id] or 0,mask)
  end
  if mon.shiny then mark("seenShinyForms") end
  if not (mon.shiny and count) then mark("seenForms") end
end

-- 0x0200c738
local languages={1,2,4,8,16,[7]=32,[8]=64}

function Party.register(p,mon)
  if mon.egg then return end
  Party.sight(p,mon)
  local id=Species.key(mon.id)
  p.caught[id]=true
  local language=languages[mon.language or 2]
  if mon.id>493 or not language then return end
  p.dexLanguages=p.dexLanguages or {}
  p.dexLanguages[id]=bit.bor(p.dexLanguages[id] or 0,language)
end

return Party
