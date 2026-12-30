-- A real press on the touch screen in every one of the ten events, the way
-- the game passes it on. Three of them kept what the finger does under the
-- name of the method that a press looks for, and ended the game.
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("pokeathlon_touch_test: skipped, set HEARTGOLD_ROM");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Data=require("src.core.game4.pokeathlon.Data")
Throw.cart=cart
for event=0,9 do
  local run=Throw.start(Data.events[event],3)
  local ui=run.ui
  for _=1,400 do
    ui:update(1/30)
    if not next(ui.fades) and ui.scene.hud and ui.scene.hud.started then break end
  end
  assert(ui.scene.hud.started,Data.events[event].." has begun")
  for _,at in ipairs({{128,96},{40,150},{200,40}}) do
    ui:mousepressed(at[1]+128,at[2]+192)
    ui.finger=function() return at[1],at[2] end
    assert(ui.touching,Data.events[event].." feels the finger")
    for _=1,3 do ui:update(1/30) end
    ui.touching,ui.finger=false,nil
    for _=1,3 do ui:update(1/30) end
  end
end
print("pokeathlon_touch_test: ok")
