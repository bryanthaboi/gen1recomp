-- Ground with rules of its own: a module per kind, listed here. Each may have
--
--   step(world,p,dir,attr,state)  before World:step's own rules. attr is the
--       tile ahead, p the place the step starts from. Answers with a
--       destination, false (and a reason) to block, or nil for no opinion.
--       With play(game) in it the way there is a Show of its own, which counts
--       as no step
--       Route tries out steps with it, so it must not change anything
--   bump(game,object,dir,from)  someone stands in the way. True if that is
--       dealt with. from is "turn" if this press turned the player around, and
--       "slide" when the ground moves them
--   arrive(game,dest)       the player has come to rest on dest, and its
--       triggers and warps are still to come. Answers with the direction of a
--       step that must follow, and how to take it (see Game4:walk)
--   action(world,p)         the shared script for the A button in front of p
--   enter(game,via,warp)    a map has been entered and its actors are in place
--
-- The first module with an answer decides. World is loaded with these, so a
-- module must not require World or Game4 at the top.
local Tiles={}
for i,name in ipairs({"Ice","Spin","Boulder","Whirlpool","Waterfall","Climb","Cycling","Platforms","UnionRoom","Safari"}) do
  Tiles[i]=require("src.core.game4.field.tiles."..name)
end
-- The pictures on the floor of the Mystri Stage are only something to look at.
Tiles[#Tiles+1]=require("src.core.game4.field.Legend.Mystri")

local function ask(hook)
  return function(...)
    for _,tile in ipairs(Tiles) do
      if tile[hook] then
        local answer,more=tile[hook](...)
        if answer~=nil then return answer,more end
      end
    end
  end
end
for _,hook in ipairs({"step","bump","arrive","action"}) do Tiles[hook]=ask(hook) end

function Tiles.enter(...)
  for _,tile in ipairs(Tiles) do
    if tile.enter then tile.enter(...) end
  end
end

return Tiles
