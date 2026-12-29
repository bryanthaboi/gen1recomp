-- The Pokégear's strip with keys, for tests that need one of its cards.
local M={}
function M.wait(gear) for _=1,30 do gear:update(1/30) end end
-- Into a card, from wherever the cursor is.
function M.to(gear,card)
  gear:update(0)
  if gear.tuning or gear.settings and gear.settings.inside then
    gear:keypressed("x")
    gear:update(1/30)
  end
  for _=1,5 do if gear.picked==card then break end;gear:keypressed("right") end
  assert(gear.picked==card,"No button for "..card)
  gear:keypressed("z")
  M.wait(gear)
end
return M
