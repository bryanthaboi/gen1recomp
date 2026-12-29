-- Share the same party record between the field and the PC. Never rebuild a
-- move from its ID when switching slots: its remaining PP travels with it.
local Gear=require("src.core.game5.battle.Gear")
local Summary={}
local status={"PAR","SLP","FRZ","BRN","PSN","TOX"}

function Summary.open(g,mon)
  if not mon then return end
  if mon.egg then return g:say("It looks like this Egg may take a little while to hatch.") end
  local choose=require("src.core.game5.menu.Services").choose
  local data,text=g.battle.data,g.text
  local species=data:personal(mon.id,mon.form)
  local types=text:get(199,species.kind)
  if species.secondary~=species.kind then types=types.." / "..text:get(199,species.secondary) end
  local held=mon.item and mon.item~=0 and text:get(54,mon.item) or "None"
  local ability=Gear.ability(g.battle,mon)
  local state=mon.hp==0 and "FNT" or status[mon.status]
  local nature=mon.nature and text:get(24,mon.nature)
  local rows={
    ("Lv. %d  %s%s"):format(mon.level,types,state and ("  "..state) or ""),
    ("HP %d/%d   Exp. %d"):format(mon.hp,mon.maxHp,mon.exp),
    ("Attack %d   Defense %d"):format(data:stat(mon,2),data:stat(mon,3)),
    ("Sp. Atk %d   Sp. Def %d"):format(data:stat(mon,5),data:stat(mon,6)),
    ("Speed %d   %s"):format(data:stat(mon,4),text:get(182,ability)),
    nature and ("Item   "..held.."   "..nature) or ("Item   "..held),
  }
  local cursor=1
  while true do
    local moves={}
    for i,slot in ipairs(mon.moves) do
      local move=data:move(slot.id)
      moves[i]=("%s   %d/%d PP"):format(move.name,slot.pp,data:pp(slot))
      rows[6+i]=moves[i]
    end
    cursor=choose(g,g.battle:label(mon),rows,cursor)
    if not cursor then return end
    if cursor>6 then
      local i=cursor-6
      local move=data:move(mon.moves[i].id)
      local power=move.power>0 and move.power or "--"
      local accuracy=(move.accuracy>0 and move.accuracy<=100) and move.accuracy or "--"
      g:say(("%s  %s\nPower %s  Accuracy %s\n%s"):format(move.name,move.typeName,
        power,accuracy,text:get(202,move.id):gsub("\n"," ")))
      if #moves>1 and g:ask("Switch the move order?") then
        local other=choose(g,"Switch with which move?",moves,i)
        if other and other~=i then mon.moves[i],mon.moves[other]=mon.moves[other],mon.moves[i] end
      end
    elseif cursor==5 and ability>0 then
      g:say(text:get(182,ability).."\n"..text:get(183,ability))
    else
      g:say(species.name.."   "..types..(nature and ("   "..nature) or "")
        .."\nAbility   "..text:get(182,ability).."\nItem   "..held)
    end
  end
end

return Summary
