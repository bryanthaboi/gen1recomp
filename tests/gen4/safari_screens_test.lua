-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/safari_screens_test.lua
-- The machine that sorts the areas, the list of objects, and both from the
-- scripts that open them, with keys and with touches.
local T=require("tests.harness").suite("HeartGold Safari Zone screens")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Safari=require("tests.gen4.support.safari_run")
local Customizer=require("src.core.game4.safari.Customizer")
local Decoration=require("src.core.game4.safari.Decoration")
local Zone=require("src.core.game4.safari.Zone")
local Dialogue=require("src.core.game4.Dialogue")
local check,eq=T.check,T.eq
math.randomseed(3)

local heard={}
local function game(unlock)
  heard={}
  local p={sprite=0,trainerId=0,flags={},vars={},settings={},party={},
    safari={levels={},unlock=unlock,sets={{}}}}
  for i=1,6 do p.safari.sets[1][i]={area=i-1,objects={}} end
  return {cart=cart,player=p,dualScreen=true,dialogue=Dialogue.new(cart),
    audio={effect=function(_,id) heard[#heard+1]=id end}}
end
local function run(screen,ticks) for _=1,ticks do screen:update(1/30+1e-6) end end
-- Keys, and touches written as {x,y}, with time for whatever moves.
local function press(screen,...)
  for _,key in ipairs({...}) do
    if type(key)=="table" then screen:mousepressed(key[1]*2,key[2]*2,1) else screen:keypressed(key) end
    run(screen,45)
  end
end
local function areas(g)
  local list={}
  for i,place in ipairs(g.player.safari.sets[1]) do list[i]=place.area end
  return table.concat(list," ")
end
local function customize(g)
  local out={}
  local screen=Customizer.new(g,function(value) out.done,out.value=true,value end)
  run(screen,10)
  return screen,out
end

-- Change with the keys, before there are objects: no question.
local g=game(0)
local screen,out=customize(g)
press(screen,"z","z")
eq(screen.mode,"cards","the card is up")
press(screen,"z")
eq(screen.mode,"cards","the area that is there already does nothing")
press(screen,"right","right","right","right","right","right")
eq(screen.page,1,"over the edge to the second page")
eq(screen.cursor,0,"at its first area")
press(screen,"left")
eq(screen.page..screen.cursor,"05","and back to the last of the first")
press(screen,"right","down","z")
eq(areas(g),"9 1 2 3 4 5","the wasteland is there now")
eq(screen.mode,"places","and the places are back")
check(not out.done,"still open")
press(screen,"x")
eq(out.done,true,"closed")
eq(out.value,true,"with a change")

-- Cancel at every point changes nothing.
g=game(0)
screen,out=customize(g)
press(screen,"z","x","z","z","x","z","down","z","x","z","down","down","z","down","down","z")
eq(areas(g),"0 1 2 3 4 5","nothing changed")
eq(out.value,false,"and it says so")

-- Sorting, with touches.
g=game(1)
g.player.safari.sets[1][1].objects={{id=0,x=1,y=0,z=1}}
screen,out=customize(g)
press(screen,{56,56})
check(screen.menu,"the menu of a place")
press(screen,{8*13+4,8*2+8+24+4})
eq(screen.mode,"move","sort")
press(screen,{200,128})
eq(areas(g),"5 1 2 3 4 0","the first and the last changed over")
eq(#g.player.safari.sets[1][6].objects,1,"with what stands on them")
check(heard[#heard]==1692,"and the sound of it")
-- Now objects would be lost, so it asks.
press(screen,{200,128},{8*10+20,8*9+8+4})
eq(screen.mode,"cards","the card")
press(screen,{128,128})
check(screen.question,"are you sure")
eq(screen.preview,4,"with the new one shown")
press(screen,{230,175})
eq(screen.mode,"cards","no")
eq(#g.player.safari.sets[1][6].objects,1,"it stays")
press(screen,{176,16},{48,56},"z")
eq(areas(g),"5 1 2 3 4 0","a key after a touch only shows where the cursor is")
press(screen,"z")
eq(areas(g),"5 1 2 3 4 6","yes")
eq(#g.player.safari.sets[1][6].objects,0,"nothing stands there")
press(screen,{220,180})
eq(out.value,true,"done")

-- One screen: Select looks at the upper picture.
g.dualScreen=false
screen=customize(g)
press(screen,"select")
eq(screen.peek,true,"what stands there")
press(screen,"z")
check(not screen.peek and not screen.menu,"the next key only goes back")

-- ------- the objects

local function decorate(g,spots)
  local out={}
  g.world=setmetatable({cart=cart},{__index=function() return function() end end})
  local screen=Decoration.new(g,function(id) out.done,out.id=true,id end,spots)
  run(screen,10)
  return screen,out
end
local arrange=Zone.arrange
Zone.arrange=function() end
local all={area=2,wet=false,y=3,["1x1"]={x=70,z=40},["2x1"]={x=70,z=40},["1x2"]={x=70,z=40},["2x2"]={x=70,z=40}}
g=game(4)
screen,out=decorate(g,all)
eq(#screen.list,24,"every object")
eq(screen.pages,4,"four pages")
press(screen,"right","right")
eq(screen.page..screen.at,"10","the next page")
press(screen,"left")
eq(screen.page..screen.at,"01","and back")
press(screen,"up")
eq(screen.at,7,"Return is a row up")
press(screen,"down","z")
check(screen.question and screen.confirm,"place it")
press(screen,"x")
check(not screen.confirm and not out.done,"no")
press(screen,"z","z")
eq(out.id,1,"the Red Flower")
local o=g.player.safari.sets[1][2].objects[1]
eq(table.concat({o.id,o.x,o.y,o.z}," "),"1 6 3 8","where there was room")
eq(g.safariCursor,1,"the field remembers the cursor")
-- What can't be placed.
screen,out=decorate(g,{area=2,wet=false,y=3,["1x1"]={x=70,z=40}})
eq(screen.at,1,"the cursor is where it was")
press(screen,{30,130})
eq(screen.error,0,"no open spaces for the Stump")
press(screen,{30,90})
check(not screen.error and screen.at==4,"any touch goes on")
press(screen,{72,176},{30,130})
eq(screen.error,1,"the Fountain doesn't go on land")
press(screen,"z",{20,176},{20,60})
check(screen.question,"the Shrubbery does")
press(screen,{230,75})
check(not screen.confirm,"but no")
press(screen,{220,180})
eq(out.done and out.id,nil,"Return places nothing")
-- On the water only the Fountain, and in a full area nothing.
screen=decorate(g,{area=2,wet=true,y=3,["1x1"]={x=70,z=40}})
press(screen,{30,50})
eq(screen.error,2,"no Shrubbery on the water")
local objects=g.player.safari.sets[1][2].objects
for i=#objects+1,30 do objects[i]={id=0,x=0,y=0,z=0} end
screen=decorate(g,all)
eq(screen.left,0,"the area is full")
press(screen,"z")
eq(screen.error,3,"and says so")
Zone.arrange=arrange

-- ------- with the scripts, in the field

local r=Safari.new(cart,0,function(p)
  p.vars[tostring(0x4057)]=6
  p.dex=true
  p.safari={unlock=4,levels={},sets={{}}}
  for i=1,6 do p.safari.sets[1][i]={area=i-1,objects={}} end
end)
r.game.dualScreen=true
local function forget() r.said={} end
local function said(key)
  for _,k in ipairs(r.said) do if k==key then return check(true,key) end end
  check(false,"no "..key.." in "..table.concat(r.said," "))
end
-- The machine at the gate.
local keys
local function screens(menu)
  -- Nothing can be pressed before the picture is there.
  local key=menu.black==0 and table.remove(keys,1)
  if key then menu:keypressed(key) end
  for _=1,30 do if r.game.menu==menu then menu:update(1/30+1e-6) end end
end
Safari.settle(r,nil,screens)
r:go(173,9,7)
keys={"z","z","right","right","right","z","z","x"}
r.said={}
r.p.dir="up"
r.game.events:begin(6)
Safari.settle(r,nil,screens)
local first=r.p.safari.sets[1][1].area
said("135/27")
check(r.p.flags[tostring(0x99D)],"the areas are being moved")
said("135/91")
-- Inside, on the ground in front of the player.
r:go(173,4,6)
r:talk("up")
eq(r.p.map,357,"inside")
local cell=r.game.world:cell(357,40,40)
eq(cell.model,652+first,"the new area is the land there")
local world,p=r.game.world,r.p
local Place=require("src.core.game4.safari.Place")
local spot
for z=93,34,-1 do for x=70,90 do
  if not spot and Place.script(world,setmetatable({x=x,z=z,dir="up",y=world:height(357,x,z)},{__index=p}))==8800 then
    local at=setmetatable({x=x,z=z,dir="up",y=world:height(357,x,z)},{__index=p})
    if Place.spots(world,at)["2x2"] and pcall(r.walk,r,357,x,z) then spot={x,z} end
  end
end end
check(spot,"room for something large")
r.p.dir="up"
r.p.y=nil
keys={"right","down","z","z"}
forget()
r.game.events:begin(assert(Place.script(world,r.p)))
Safari.settle(r,nil,screens)
local index=Zone.index(spot[1],spot[2])+1
objects=r.p.safari.sets[1][index].objects
eq(#objects,1,"it stands there")
eq(objects[1] and objects[1].id,3,"the Tree")
eq(Place.script(world,r.p),8801,"A looks at it now")
check(world:tile(357,spot[1],spot[2]-1)>=0x8000,"and nobody walks through it")
check(r:continue(),"saved")
world=r.game.world
check(world:tile(357,spot[1],spot[2]-1)>=0x8000,"still there")
r.p.dir="up"
forget()
r.game.events:begin(8801)
Safari.settle(r,nil,screens)
eq(#r.p.safari.sets[1][index].objects,0,"taken away")
check(world:tile(357,spot[1],spot[2]-1)<0x8000,"and the way is free")
T.finish()
