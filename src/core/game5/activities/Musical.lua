-- Solo rehearsal and appeal records. The supplied control trace establishes
-- the two hand props on Pignite, the four shows and their BGM order. The
-- appeal count is independent of the full stage's judging/photo system.
local Musical={}
local shows={"Stardom","Forest Stroll","A Sweet Soirée","Exciting Nimbasa"}
local props={31,66}

function Musical.play(g,state,practice)
  if require("src.core.game5.Inventory").count(g.player,578)==0 then
    return g:say("You need the Prop Case.")
  end
  local choose=require("src.core.game5.menu.Services").choose
  local names={}
  for i,mon in ipairs(g.player.party) do names[i]=g.battle:label(mon) end
  local index=choose(g,"Choose a performer",names)
  if not index then return end
  local mon=g.player.party[index]
  if mon.egg or mon.id~=499 then return g:say("Only Pignite has a verified outfit here.") end
  local show
  if not practice then
    show=choose(g,"Choose a Musical",shows)
    if not show then return end
  end
  local track=g.track
  g:music(1108)
  local hands={}
  for _,id in ipairs(props) do
    local name=g.text:get(79,id)
    if g:ask("Equip "..name.."?") then hands[#hands+1]=name end
  end
  if practice then
    g:say(#hands.." hand Props equipped.")
  elseif g:ask("Begin "..shows[show].."?") then
    g:music(1109+show)
    local appeals=0
    while #hands>0 do
      local slot=choose(g,"Appeal",hands)
      if not slot then break end
      table.remove(hands,slot)
      appeals=appeals+1
    end
    state.shows[show]=math.max(state.shows[show] or 0,appeals)
    g:say("Appeals used "..appeals.."\nBest "..state.shows[show])
  end
  g:music(track)
end

return Musical
