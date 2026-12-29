-- Plays the screens that teach and forget moves (MoveRelearner, ForgetMove).
-- Each key, or {x,y} on the lower screen, comes once everything has settled.
return function(menu,keys,look)
  for i,key in ipairs(keys) do
    menu:update(30)
    if look then look(menu,i) end
    if type(key)=="table" then menu:mousepressed(key[1]*2,key[2]*2,1) else menu:keypressed(key) end
    menu:update(1/30)
  end
  menu:update(30)
end
