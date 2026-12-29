-- Use a private subway-* copy of the six-member Gear Station checkpoint.
-- Boarding the Double Train saves the party in the game.
local ui=require("tests.black.single_battle_view")
local station=ui.scenario("subway_station")
station.board(true,{6,5,1,3})
assert(f.battle_rule==1)
for i=1,2 do
  local command=ui.capture("command"..i,1)
  assert(command.base==1 and #command>=5)
  ui.touch(command,34,176,46)
  local moves=ui.capture("moves"..i,2)
  assert(moves.base==1 and ui.point(moves,241,14)==2)
  if i==1 then
    ui.touch(moves,241,14,46)
    ui.touch(ui.capture("back",1),34,176,46)
    moves=ui.capture("reopen",2)
  end
  ui.touch(moves,i==1 and 62 or 193,i==1 and 144 or 176,46)
  local target=ui.capture("target"..i,3)
  assert(target.base==2)
  ui.touch(target,i==1 and 58 or 187,59,46)
end
assert(M(4000,"B",16,function()return station.command() or f.battle_screen==198 end),
       "no second turn")
F(22)
ui.capture("second-turn",f.battle_screen)
print("Single-screen Double Train commands, back, moves and targets passed")
