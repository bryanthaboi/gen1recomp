-- The town map on the wall of a Pokémon Center.
local T=require("tests.harness").suite("HeartGold map on the wall")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Profile=require("src.core.game4.Profile")
local Run=require("tests.gen4.support.field_run")
local p=Profile.new(0,"Ethan")
p.party={{species=155,level=20,moves={33,43},isStarter=true}}
p.box,p.starter,p.towerCleared={},155,true
p.map,p.x,p.z,p.dir=185,8,14,"down"
local r=Run.new(cart,p)
local at
for z=0,31 do for x=0,31 do
  if (r.w:tile(185,x,z) or 0)%256==133 and r.w:canStand(185,x,z+1) then at=at or {x,z+1} end
end end
T.check(at,"there is one in Violet City")
local seen
local function shut(menu)
  for _=1,8 do menu:update(1/30) end
  menu:keypressed("x")
  for _=1,8 do if r.game.menu then menu:update(1/30) end end
end
r.menu=function(_,menu)
  if seen then return end
  seen=menu
  local before=menu.x..","..menu.y
  menu:keypressed("right")
  menu:update(1/30)
  T.eq(menu.x..","..menu.y,before,"it is dark at first")
  for _=1,6 do menu:update(1/30) end
  local x=menu.x
  menu:keypressed("right")
  for _=1,3 do menu:update(1/30) end
  T.eq(menu.x,x+1,"the cursor moves")
  T.check(menu.wall and not menu:destination(),"but there is nowhere to fly")
  menu:keypressed("z")
  T.check(not menu.menu and not menu.fade,"and nothing to choose")
  p.flags["2480"]=true
  -- Violet City, in the middle of the screen.
  for _,place in ipairs(menu.places) do if place.map==73 then
    menu:mousepressed((32+(place.x-menu.left)*8+4)*2,(8+(place.y-menu.top)*8+4)*2,1)
    T.check(menu.anchor and menu:place().map==73,"a touch chooses a place and holds the map")
    T.check(place.cols>0 and place.rows>0,"which lights up")
  end end
  menu:update(1/30)
  menu:mousepressed(2*220,2*170,1)
  T.check(menu.fade and menu.fade.out,"the button closes it")
  for _=1,8 do if r.game.menu then menu:update(1/30) end end
  T.check(not r.game.menu,"after a fade")
end
r:walk(185,at[1],at[2],"up")
T.check(seen,"A opens it")
T.check(r:at(185,at[1],at[2]) and not r.ev.thread,"and the player goes on")
seen=nil
r.menu=function(_,menu) seen=menu;shut(menu) end
r:talk("up")
T.check(seen and not r.game.menu,"B closes it too")
T.finish()
