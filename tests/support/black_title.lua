return function(game)
  local function wait(seconds)
    for _=1,math.ceil(seconds*20) do game:update(0.05) end
  end
  assert(game.mode=="opening")
  wait(6.5)
  game:press("a")
  wait(2)
  assert(game.mode=="title","A did not skip the first clip")
  game:press("a")
  wait(game.opening.cryDuration+0.08)
  assert(game.mode=="titlesave","A did not open the menu")
end
