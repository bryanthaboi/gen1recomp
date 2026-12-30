-- Chooses the entering Pokémon from plain lists, one answer for each.
-- test_black_entry.lua covers the screen itself.
require("src.core.game5.menu.Entry").pick=function(g,count)
  local names,slots={},{}
  for i,mon in ipairs(g.player.party) do names[i]=g.battle:label(mon) end
  for i=1,count do
    slots[i]=require("src.core.game5.menu.Services").choose(g,"Choose",names)
    if not slots[i] then return end
  end
  return slots
end
