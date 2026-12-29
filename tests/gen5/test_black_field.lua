local T = require("tests.harness")
local Field = require("src.core.game5.Field")
local Effects = require("src.core.game5.field.Effects")
local Arrival = require("src.core.game5.field.Arrival")
local Menu = require("src.core.game5.Menu")
local Route = require("src.core.game5.field.Route")

-- Navigation and hit tests work even when no cartridge has been supplied.
local p = {stage=0}
p.map,p.x,p.y,p.dir = Field.start()
local menu = Menu.new()
menu:begin(p)
T.eq(menu:press("a"),2,"starts on Bag before receiving a Pokémon")
T.eq(menu:tap(127,44),nil,"gap between columns")
T.eq(menu:tap(32,140),nil,"empty slot before starter")
T.eq(menu:tap(32,92),4,"early Save")
menu:press("right")
T.eq(menu:press("a"),5,"early Options")
menu:press("up")
T.eq(menu:press("a"),nil,"Trainer Card stays inside the menu")
T.check(menu.card,"Trainer Card opens")
T.eq(menu:tap(235,178),nil,"close card to menu")
T.check(not menu.card,"Trainer Card closes")
p.stage = 1
menu:begin(p)
T.check(menu:focus(1),"party slot after starter")
T.check(not menu:focus(3),"no Pokédex before lab")
menu:press("right")
menu:press("down")
menu:press("down")
T.eq(menu:press("a"),8,"skip the missing sixth button to reach RECOMP")
menu:press("up")
T.eq(menu:press("a"),4,"return from RECOMP to Save")
T.eq(menu:tap(160,92),4,"pre-lab Save")
p.stage = 4
menu:begin(p)
T.eq(menu:press("a"),4,"retain selection when the layout changes")
T.eq(menu:tap(32,44),1,"Pokémon button")
T.eq(menu:tap(160,44),3,"Pokédex button")
T.eq(menu:tap(32,92),2,"Bag button")
T.eq(menu:tap(32,140),4,"full menu Save")
T.eq(menu:tap(160,140),5,"Options button")
menu:press("down")
T.eq(menu:press("a"),8,"RECOMP below the bottom row")
menu:press("up")
T.eq(menu:press("a"),5,"up returns to the previous slot")
T.eq(menu:tap(52,180),8,"RECOMP button")
T.eq(menu:tap(239,180),6,"Back button")

menu:rest()
menu:press("right")
T.eq(menu.choice,1,"the first press only shows the cursor")
menu:press("right")
T.eq(menu.choice,3,"the next one moves it")
menu:rest()
T.eq(menu:press("a"),nil,"A shows the cursor too")
T.eq(menu:press("a"),1,"and then opens the entry")
menu:rest()
T.eq(menu:press("b"),6,"B still closes the menu")

local options = require("src.core.game5.Options").new()
p.speed,p.mono = 2,false
options:begin(p)
options:press("right")
options:press("right")
options:tap(198,107)
T.eq(p.speed,2,"leave active speed unchanged while editing")
T.eq(options:press("b"),nil,"offer to keep changes")
T.eq(options:tap(211,84),"close","discard changes")
T.check(p.speed==2 and not p.mono,"discard restores original settings")
options:begin(p)
options:tap(123,36)
options:tap(233,60)
options:tap(229,105)
T.eq(options:tap(125,181),"close","confirm settings")
T.check(p.speed==1 and p.noScene and p.mono,"apply settings")
options:begin(p)
T.eq(options:press("b"),"close","no prompt without changes")
options:begin(p)
options:press("up")
options:press("left")
options:press("left")
T.eq(options:press("a"),"launcher","keyboard launcher access")
options:begin(p)
T.eq(options:tap(92,180),"field","the red button closes the menu")
options:tap(233,38)
options:tap(92,180)
T.check(options.ask and options.row==0,"the red button asks with nothing selected")
T.eq(options:press("a"),nil,"and A picks nothing yet")
T.eq(options:tap(211,60),"field","YES keeps the changes and closes the menu")
options:begin(p)
T.eq(options:tap(200,10),"launcher","touch launcher access")

-- Retarget an in-flight walk using the camera position visible at the tap,
-- then plan the next leg from the destination of the current step.
local function touchTest()
  local grid = {"########","#..#..D#","#..#.!.#","#..#...#","#......#","########"}
  local tile = {["."]="floor",["!"]="local",D={map="lab"}}
  local f = setmetatable({},{__index=Field})
  function f:actors() return {{x=6,y=3,lift=0,kind="local"}} end
  function f:tile(_,x,y) return tile[(grid[y] or ""):sub(x,x)] or "wall" end
  -- The planner checks walls for ledges. This grid has only ordinary walls.
  function f:attribute(player,x,y) return self:tile(player,x,y)=="wall" and 1 or 0 end
  function f:confine(_,x,y) return x,y end
  function f:preset() return {shift=-0.2,scale=1.1,sine=0.8,cosine=0.6,ground=240} end
  local hero = {x=2,y=2,map="town",dir="down"}
  local game = {mode="field",time=0,player=hero,field=f}
  local directions = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
  local function front()
    local d = directions[hero.dir]
    return hero.x+d[1],hero.y+d[2]
  end
  function game:walk(dir)
    hero.dir = dir
    local x,y = front()
    local kind = f:tile(hero,x,y)
    if type(kind)=="table" then self.warp=kind.map return end
    assert(kind=="floor","tap route hit an obstacle")
    hero.x,hero.y=x,y
  end
  function game:interact() self.used = f:tile(hero,front()) end
  local function tap(x,y,lift)
    local px,py,k = Route.project(game,x,y)
    Route.tap(game,px,py-(lift or 0)*k)
  end
  local function finish()
    for _=1,28 do
      if not game.route then return end
      Route.update(game,1/60)
    end
    error("tap route did not finish")
  end
  for _,zoom in ipairs({0.6,1,1.75}) do
    f.zoom = zoom
    local px,py = Route.project(game,5,4)
    local x,y = Route.unproject(game,px,py)
    T.check(math.abs(x-5)+math.abs(y-4)<1e-6,"projection at zoom "..zoom)
  end
  tap(6,3,18)
  T.check(game.tapMark.use,"tap on sprite above its tile")
  finish()
  T.eq(game.used,"local","walk around wall and talk")
  tap(7,2)
  finish()
  T.eq(game.warp,"lab","walk up to door and enter")
  hero.x,hero.y = 3,5
  game.motion = {duration=1,elapsed=0.25,x=-1,y=0}
  tap(5,5)
  T.eq(game.route.goal.x,5,"tap during a step")
  T.eq(game.route.nodes[1].x,3,"retarget from pending arrival")
  Route.cancel(game)
  T.check(not game.route and not game.tapMark,"manual cancellation removes marker")
  game.motion = nil
  tap(4,4)
  finish()
  T.check(math.abs(hero.x-4)+math.abs(hero.y-4)==1,"nearest reachable tile at wall")
end
touchTest()

local function grassTest()
  local effects=Effects.new()
  local field={tile=function(_,_,x) return x==1 and "grass" or "floor" end}
  local function at(tick)
    local frame
    Effects.grass(effects,tick/30,function(_,_,index) frame=index end)
    return frame
  end
  Effects.step(effects,field,p,"player",1,1,0,true)
  for i=0,3 do T.eq(at(i*3),i,"short grass frame "..i) end
  Effects.step(effects,field,p,"player",2,1,10/30,true)
  T.eq(at(11),3,"grass finishes after the next step starts")
  T.eq(at(13),nil,"rustle disappears after leaving")
  Effects.step(effects,field,p,"player",1,1,1,false)
  T.eq(at(60),3,"standing on grass after Continue")
  T.eq(at(180),3,"grass holds while standing still")
end
grassTest()

local path = os.getenv("BLACK_ROM")
if path then
  local file = assert(io.open(path,"rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local field = Field.new(cart)
  local function prop(archive,bank,id,indoor)
    local r=require("src.import.gen5.Binary").reader(cart:member(archive,bank))
    for i=0,r.u16(2)/2-1 do
      local addr=r.u32(4+i*4)
      if r.u16(addr)==id then return Effects.clips(r,addr+16,id,indoor) end
    end
    error("missing animated prop "..id)
  end
  local smoke=prop("a/2/3/0",2,140,true)
  T.check(smoke.motion.frames==81 and smoke.color.frames==81,"room smoke joints and material tracks")
  T.eq(smoke.color:sample(80,"aa_kemuri_01").alpha,0,"smoke clears")
  for _,id in ipairs({164,165}) do
    local door=prop("a/2/2/9",0,id,false).door
    T.check(door.open.frames==8 and door.close.frames==8,"door clip length "..id)
  end
  for season=1,4 do
    local demo = Arrival.new(cart,season)
    T.check(#demo.camera==8+510*24 and Arrival.frame(17)==509,"flyover camera ends on the last sample")
    T.check(demo.buildings.joints.frames==510 and demo.actors.joints.frames==510,
      "town and characters share the 17-second camera")
    T.check(demo.land.pattern and demo.land.scroll,"seasonal terrain animations")
    local grass=require("src.core.game4.Nitro").textures(cart:member("a/0/7/5",season))
    T.eq(#grass.textureByIndex+1,4,"four grass textures for season "..season)
  end
  p.stage = 0
  local x,y = field:playerPoint(p)
  T.check(x==128 and y>84 and y<88,"player centered in the bedroom")
  T.eq(field:tile(p,5,8),"gift","gift at the player's feet")
  local game = {field=field,player=p,time=0,mode="field"}
  local gx,gy = Route.project(game,5,8,10)
  local gift = Route.pick(game,gx,gy-6)
  T.check(gift.use and gift.x==5 and gift.y==8,"tap on raised gift")
  local plan = Route.plan(game,gift)
  T.check(plan.face=="down" and plan.nodes[2].y==7,"walk one tile to open the gift")
  field:animate(p,"waiting",0)
  T.check(field:pose(p).bianca.hidden,"Bianca is absent until the stair cue")
  field:animate(p,"turn",60)
  T.eq(field:pose(p).cheren.dir,"down","Cheren turns toward the gift")
  field:animate(p,"glasses",1/30)
  T.eq(field:pose(p).cheren.textureIndex,12,"Cheren adjusts glasses")
  field:animate(p,"glasses",16/30)
  T.eq(field:pose(p).cheren.textureIndex,13,"second glasses pose")
  field:animate(p,"glasses",60)
  T.eq(field:pose(p).cheren.textureIndex,nil,"gesture returns to normal")
  field:animate(p,"stairs",60)
  local stairX,stairY = Route.project(game,7,3)
  T.check(stairX==128 and stairY>98 and stairY<100,"camera pans to the stairs")
  T.check(not field:animate(p,"arrival",4/30),"arrival still in progress")
  T.eq(field:pose(p).bianca.x,8.5,"halfway through leftward step")
  field:animate(p,"arrival",60)
  T.eq(field:pose(p).bianca.x,8,"skipping lands on the correct tile")
  field:animate(p,"stepAside",60)
  field:animate(p,"approach",60)
  T.eq(field:pose(p).bianca.x,5,"Bianca approaches the friends")
  field:animate(p,"look",60)
  field:animate(p,"faceGift",60)
  T.check(not field:pose(p),"control returned to player at the gift")
  field:animate(p,"biancaChoice",60)
  field:animate(p,"cherenChoice",60)
  local friends=field:pose(p)
  T.check(friends.bianca.y==7 and friends.bianca.dir=="right" and
    friends.cheren.y==7 and friends.cheren.dir=="left","friends join the player in front of the gift")
  field:animate(p,"starterBattle",60)
  T.check(not field:animate(p,"smoke",80/30),"wait for bedroom smoke")
  T.check(field:animate(p,"smoke",1/30),"smoke ends before Bianca speaks")
  for _,cue in ipairs({"lookAround","help","switch","challenge","downstairs"}) do
    if cue=="switch" then
      field:animate(p,cue,2/30)
      local reaction=field:pose(p)
      T.check(reaction.bianca.icon==50 and reaction.bianca.iconHeight==34,"exclamation hops")
      T.eq(reaction.markSound,1656,"exclamation sound")
    end
    T.check(field:animate(p,cue,60),cue)
  end
  local scene = field:pose(p)
  T.check(scene.cheren.hidden and scene.bianca.hidden,"both friends use the stairs")
  T.check(scene.cheren.x==9 and scene.bianca.y==2,"stair exit coordinates")
  T.eq(field:room(p),505,"clean bedroom")
  field.messy = true
  T.eq(field:room(p),633,"battle damage")
  p.map,p.x,p.y,p.stage = "home",3,2,1
  for _,cue in ipairs({"homeEntry","homeStep","homeNotice","noticePlayer","thankMom","leaveHome"}) do
    T.check(field:animate(p,cue,60),cue)
    if cue=="noticePlayer" then T.eq(field:pose(p).bianca.dir,"up","turn toward the player") end
    if cue=="thankMom" then T.eq(field:pose(p).bianca.dir,"right","turn to thank Mom") end
  end
  local family = field:pose(p)
  T.check(family.bianca.hidden and family.cheren.hidden,"friends leave through the door")
  field:animate(p,"lookDownstairs",60)
  T.eq(field:pose(p).mom.dir,"down","Mom watches the friends go")
  field:animate(p,"facePlayer",60)
  T.eq(field:pose(p).mom.dir,"left","Mom turns to the player")
  p.stage = 2
  T.eq(field:tile(p,4,2),"mom","Mom stays at the stairs")
  p.map,p.x,p.y,p.dir="town",782,749,"up"
  field:animate(p,"enterDoor",6/30)
  local door=field:pose(p)
  local clip,frame=Effects.door(door,782,748)
  T.check(clip=="open" and frame==6 and door.player.y==749,"wait while door swings")
  T.eq(Effects.door(door,776,757),nil,"another house stays closed")
  field:animate(p,"enterDoor",6/30)
  T.check(door.player.y==748.5 and p.y==749,"step through the doorway without moving the save")
  field:clearAnimation()
  p.dir="down"
  field:animate(p,"exitDoor",4/30)
  T.eq(field:pose(p).player.y,748.5,"walk out of the doorway")
  field:animate(p,"exitDoor",5/30)
  clip,frame=Effects.door(field:pose(p),782,748)
  T.check(clip=="close" and frame==1,"door closes behind the player")
  field:animate(p,"exitDoor",60)
  T.check(not field:pose(p),"release player after leaving a house")
  p.map,p.x,p.y = "town",777,742
  T.eq(field:tile(p,777,741),"cheren","Cheren waits at the lab door")
  p.stage = 3
  T.eq(field:tile(p,776,741),"bianca","Bianca joins Cheren outside")
  field:animate(p,"enterLab",60)
  local entry = field:pose(p)
  T.check(entry.player.y==740 and entry.bianca.hidden and entry.cheren.hidden,"friends file into the lab")
  local warp = field:tile(p,777,740)
  p.map,p.x,p.y = warp.map,warp.x,warp.y
  field:animate(p,"approachJuniper",60)
  local lab = field:pose(p)
  T.check(p.x==4 and p.y==7 and lab.bianca.y==7 and lab.cheren.y==7,"friends approach Juniper")
  field:animate(p,"labPace",60)
  T.eq(field:pose(p).juniper.x,4,"Juniper returns to center")
  field:animate(p,"labQuestion",10/30)
  local reaction=field:pose(p)
  T.check(reaction.bianca.icon==51 and reaction.markSound==0x730,"Bianca's question mark")
  field:animate(p,"labQuestion",60)
  field:animate(p,"labStep",60)
  T.eq(field:pose(p).juniper.y,4,"Juniper steps away from the party")
  field:animate(p,"leaveLab",60)
  T.check(field:pose(p).juniper.hidden,"Juniper leaves through the door")
  p.map,p.x,p.y,p.stage = "town",777,741,4
  field:animate(p,"meetMom",60)
  family = field:pose(p)
  T.check(p.y==742 and family.bianca.x==778 and family.cheren.x==776 and
    not family.cheren.hidden,"the friends file out of the lab to meet Mom")
  for _,cue in ipairs({{"maps",777,743},{"mapCheren",776,743},{"mapBianca",778,743},
      {"stepBack",778,744},{"mapReturn",777,744}}) do
    field:animate(p,cue[1],60)
    local mom = field:pose(p).mom
    T.check(mom.x==cue[2] and mom.y==cue[3] and mom.dir=="up","Town Map handoff "..cue[1])
  end
  field:animate(p,"momHome",60)
  T.check(field:pose(p).mom.hidden,"Mom leaves the group")
  field:animate(p,"leaveTown",60)
  local sx,sy = Route.project(game,785,752)
  T.check(Route.pick(game,sx,sy).use,"sign is an interaction target")
  T.eq(field:tile(p,777,744),"mom","Town Map event")
  p.townMap = true
  T.eq(field:tile(p,789,736),"bianca","friends wait at the north exit")
  T.eq(field:tile(p,788,735).map,"route","north from Nuvema")
  for col=786,791 do
    field:clearAnimation()
    p.x,p.y = col,740
    local target = field:tile(p,col,739)
    for _,cue in ipairs({"lineNotice","lineUp","ready","firstStep"}) do field:animate(p,cue,60) end
    local a = field:pose(p)
    T.check(a.player.x==target.x and a.player.y==target.y and
      a.cheren.x==787 and a.bianca.x==789 and a.bianca.y==target.y,"first steps from column "..col)
  end
  p.map,p.x,p.y = "route",788,732
  T.check(not field:pose(p),"temporary pose expires when changing maps")
  for _,cue in ipairs({"meetJuniper","demoStart","demoEnd","juniperLeaves","routeNotice","routeLook","split"}) do
    field:animate(p,cue,60)
  end
  T.eq(p.y,725,"tutorial stops at the edge of the grass")
  T.check(field:pose(p).juniper.hidden,"Juniper leaves ahead of the group")
  p.map,p.y,p.stage = "route",735,5
  T.eq(field:tile(p,788,736).map,"town","south from Route 1")
  x,y = field:playerPoint(p)
  T.check(x==128 and y>84 and y<88,"outdoor camera follows the player")
  T.eq(field:tile(p,790,672),"floor","last row of Route 1")
  local north=field:tile(p,790,671)
  T.check(north.seamless and north.map=="zone:397","enter Accumula")
  p.map,p.x,p.y = north.map,north.x,north.y
  T.eq(field:tile(p,790,672).map,"route","return across the same edge")
  p.map,p.x,p.y = "route",788,735
  T.eq(field:tile(p,767,687),"wall","off-map blocks are inaccessible")
  local count = 0
  for row=672,735 do
    for col=768,799 do
      if field:tile(p,col,row)=="grass" then count=count+1 end
    end
  end
  T.eq(count,176,"Route 1 encounter tiles")
end
T.finish("Black field and menus")
