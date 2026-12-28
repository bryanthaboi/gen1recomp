-- ov173 runs the Move Reminder and tutors. Move stats, rows, questions
-- and the two-choice task menu all live on the lower LCD. The upper LCD
-- shows the Pokémon and moves it already knows.
local M={}

local function info(game,_,_,p)
  game.options.buttons:draw("i",p.dx,p.dy,p.dw,false)
end

-- IRBO cursor table 021B83A8 reserves x0..79 for scrolling. Temporary
-- task windows start at tile 13 (x104), leaving exactly three tiles.
local list={base=2,{draw=info,dx=80,dy=168,dw=24,dh=24,action="other"}}

function M.layout(_,f,view)
  if f.overlay~=173 then return end
  if f.sub==1 then -- POKE_SUMMARY_MAIN_HandleInput
    view.state.relearnList=true
    return list
  end
  -- The game can change state via physical controls while Info is up.
  -- Text window 7 spans the footer, including the Info button position.
  if view.state.relearnList then
    view.state.relearnList=nil
    view.manual=nil
  end
  return 2
end
return M
