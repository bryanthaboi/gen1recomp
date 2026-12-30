-- luajit tests/gen4/touch_controls_test.lua
local T=require("tests.harness").suite("HeartGold touch controls")
love=require("tests.love_stub") -- all settings writes stay in memory
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Prefs=require("src.core.game4.Preferences")
local Save=require("src.core.SaveData")
local Pad=require("src.core.TouchControls")
local Skin=require("src.core.TouchSkin")
local Editor=require("src.ui.TouchControlsEditor")
local Launcher=require("src.import.LauncherSettings")
local function noop() end
local w,h=475,751
love.graphics.getDimensions=function() return w,h end
love.graphics.getPixelDimensions=love.graphics.getDimensions
local keypressed,keyreleased=love.keypressed,love.keyreleased

-- Game4:load needs a cartridge. Attach the pad the way load does.
local art=setmetatable({},{__index=function() return {} end})
local function session()
  local game=Game.new()
  Input:init(true,true)
  Pad:init()
  Pad.active,Pad.img=true,art
  Pad:setHotkeyHandler(function(...) game:skinAction(...) end)
  game.touchControls=Pad
  game.player={settings={1,0,0,0,0,0},map=64,playtime=0}
  game.events={update=noop}
  game.world={objects=function() return {} end}
  game.scene={lifting=noop,update=noop}
  game.audio={update=noop,advance=noop,pause=noop,stop=noop,applyOptions=noop}
  game:applyOptions(Save.loadOptions())
  love.keypressed=function(key) game:keypressed(key) end
  love.keyreleased=function(key) game:keyreleased(key) end
  return game
end
local opts=Save.defaultOptions()
opts.lastVersion="heartgold"
assert(Save.saveOptions(opts))
local game=session()
local acted,walked={},{}
game.action=function(_,key) acted[#acted+1]=key end
game.walk=function(_,dir) walked[#walked+1]=dir end
local function tick() game:step(1/60) end
local function press(name,id) local z=Pad:layout()[name]; game:touchpressed(id or name,z.cx,z.cy) end
local function lift(name,id) game:touchreleased(id or name,0,0) end

T.check(Pad:visible(),"the pad is on the screen")
T.eq(table.concat(Pad:buttons(),","),"a,b,x,y,start,select,l,r","DS buttons")
for name,key in pairs({a="z",b="x",start="escape",select="select"}) do
  acted={}
  press(name); tick(); lift(name); tick()
  T.eq(table.concat(acted,","),key,name.." reaches the game once")
end

local function apart(L,names)
  for i,one in ipairs(names) do for j=i+1,#names do
    local a,b=L[one],L[names[j]]
    if (a.cx-b.cx)^2+(a.cy-b.cy)^2<((a.w+b.w)/2)^2 then return false end
  end end
  return true
end
local faces={"a","b","x","y","start","select","dpad"}
for _,s in ipairs({{375,667},{390,844},{475,751},{844,390},{932,704}}) do
  for _,size in ipairs({0.6,1}) do
    local L=Pad.defaultLayout(s[1],s[2],0,0,size,true,true)
    T.check(apart(L,faces),("no buttons overlap at %d by %d"):format(s[1],s[2]))
    T.check(L.x.cy<L.a.cy and L.a.cy<L.b.cy and L.y.cx<L.x.cx and L.x.cx<L.a.cx,"X above, Y left")
  end
end
do
  local L=Pad.defaultLayout(400,800,0,0,1)
  local d=math.min(180,400*0.34)
  T.check(math.abs(L.a.w-d*0.46)<1e-6 and math.abs(L.a.cx-(400-d*0.12-d*0.46*0.55))<1e-6,"A of the other games stays")
  for _,gen in ipairs({1,2,3}) do
    local names=table.concat(Pad.buttons({generation=gen}),",")..","..table.concat(Pad.controls({generation=gen}),",")
    T.check(not names:find("[xy]"),"no X or Y in generation "..gen)
  end
end
for name,key in pairs({x="escape",y=false}) do
  acted={}
  press(name); T.check(Input:isDown(name),name.." is held"); tick(); lift(name); tick()
  T.eq(acted[1] or false,key,name.." in the field")
end

-- Holding a direction walks. Sliding turns without lifting the finger.
local d=Pad:layout().dpad
game:touchpressed(1,d.cx+d.w*0.4,d.cy)
tick(); tick()
T.eq(walked[1],"right","holding the d-pad walks")
game:touchmoved(1,d.cx,d.cy-d.w*0.4)
T.check(Input:isDown("up") and not Input:isDown("right"),"sliding turns")
game:touchreleased(1,d.cx,d.cy)
T.check(not Input:isDown("up"),"lifting stops")
tick()

-- The PC and the naming screen are the only places that use L and R.
acted={}
press("l"); tick(); lift("l"); press("r"); tick(); lift("r"); tick()
T.eq(#acted,0,"L and R do nothing in the field")
T.check(not Pad:shown("l") and Pad:shown("a"),"and make way for it")
game.player.settings[5]=1
game:fitPad()
T.check(Pad:shown("l"),"unless L stands in for A")
game.player.settings[5]=0
game.pc={update=noop}
h=1500 -- tall enough for them to stand clear of the picture
press("l"); tick(); lift("l"); press("r"); tick(); lift("r"); tick()
T.eq(table.concat(acted,","),"l,r","L and R change the PC box")
game.pc,h=nil,751

-- A tap in the field walks there, but not one right beside a button.
local left,top,scale=Prefs.viewport()
local walks=0
local Route=require("src.core.game4.field.Route")
Route.tap=function() walks=walks+1 end
local function tap(x,y) acted={}; game:touchpressed("tap",left+x*scale,top+y*scale); game:touchreleased("tap",0,0) end
tap(400,180)
T.eq(walks,1,"a tap in the field walks")
local z=Pad:layout().a
game:touchpressed("tap",z.cx,z.cy-z.w*0.8); game:touchreleased("tap",0,0)
T.eq(walks,1,"a missed button doesn't")
tap(480,20)
T.eq(acted[1],"escape","the menu corner still works")
game.dialog,game.textTime,game.pages="Hello",math.huge,{}
tap(256,100)
T.eq(acted[1],"z","a tap still advances text")
-- An answer on one screen can lie under a button, on any window.
local function answers(ww,wh)
  w,h=ww,wh
  left,top,scale=Prefs.viewport()
  local wrong=0
  for y=164,284,8 do
    for x=420,508,8 do
      game.dialog,game.prompt,game.no="Well?",true,nil
      tap(x,y)
      if game.no~=(y>=224) or acted[1]~="z" or Input:isDown("a") then wrong=wrong+1 end
    end
  end
  T.eq(wrong,0,("YES and NO at %d by %d"):format(ww,wh))
  game.dialog,game.prompt=nil,nil
  game.list={items={{},{},{},{},{},{}},cursor=1,left=100,top=40}
  tap(480,200)
  T.check(acted[1]=="z" and game.list.cursor==4,"and a row of a list")
  game.list=nil
end
answers(475,751)
answers(932,704)
-- Unfolded, one picture fills the window. Menus and battles are touch
-- screens too, so the buttons step aside for them.
T.check(Pad:shown("dpad") and Pad:shown("a"),"the buttons lie over the field")
for _,state in ipairs({"battle","menu","pc","namingScreen","choice"}) do
  game[state]={}
  game:fitPad()
  T.check(not Pad:shown("dpad") and not Pad:shown("a"),"but not over "..state)
  game[state]=nil
end
w,h=475,751
left,top,scale=Prefs.viewport()
-- Rebinding a control: a touch anywhere cancels, on the key bar too.
local ended=0
local page={capture=true,endCapture=function() ended=ended+1 end}
game.menu={recomp={top=function() return page end}}
press("hotbar"); lift("hotbar")
T.check(ended==1 and not Pad.hotbarOpen,"a touch cancels a rebind")
game.menu=nil
-- A near miss of the key bar is no walk. A key bar that is off is no guard.
walks=0
local key=Pad:layout().hotbar
T.check(Pad:near(key.cx-key.w*0.8,key.cy),"beside the key")
Pad.hotbarOpen=true
local cells=Pad:hotbarStrip()
T.check(Pad:near(cells[1].x+cells[1].w+1,cells[1].y+cells[1].h+2),"between its cells")
Pad.hotbarOpen,Pad.hotbarEnabled=false,false
T.check(not Pad:near(key.cx,key.cy),"no guard without the key")
Pad.hotbarEnabled=true
game.dialog=nil
game.options.touchControls={enabled=false}
game:applyOptions()
T.check(not Pad:visible(),"TOUCH PAD off hides it")
walks=0
tap(400,180)
T.eq(walks,1,"taps walk without the pad too")
game.options.touchControls=nil
game:applyOptions()

-- A controller hides the pad. The next touch only brings it back.
game:gamepadpressed(nil,"a"); game:gamepadreleased(nil,"a")
T.check(not Pad:visible(),"a controller hides the pad")
acted={}
press("a")
T.check(Pad:visible() and not Input:isTouchDown("a") and #acted==0,"a touch brings it back")
lift("a"); tick()

-- Android never ends a touch that the system interrupts.
press("b")
T.check(Input:isDown("b"),"B is held")
game:focus(false)
T.check(not Input:isDown("b"),"leaving the app lets go")
game:focus(true)
press("b"); game:joystickremoved()
T.check(not Input:isDown("b"),"so does unplugging a controller")

-- The key bar offers only what HeartGold has.
local function cell(label)
  for _,c in ipairs(Pad:hotbarStrip()) do if c.label==label then return c end end
end
local names={}
for _,c in ipairs(Pad:hotbarItems()) do names[#names+1]=c.label end
T.eq(table.concat(names,","),"ITEM 1,ITEM 2,SPEED,TILT,ZOOM,SCREENS","key bar")
local function hot(label)
  if not Pad.hotbarOpen then press("hotbar"); lift("hotbar") end
  local c=assert(cell(label))
  game:touchpressed("hot",c.x+c.w/2,c.y+c.h/2)
  game:touchreleased("hot",0,0)
  tick()
end
local speed=game:logicSpeed()
hot("SPEED")
T.check(game:logicSpeed()~=speed,"SPEED")
hot("TILT")
T.eq(game.options.tilt,1,"TILT")
hot("SCREENS")
T.check(game.dualScreen and Save.loadOptions().dualScreen,"SCREENS")
T.eq(next(Input.state) and Input:isDown("a"),false,"nothing stays held")
-- Upright, the lower screen lies where the buttons were.
game:fitPad()
T.check(not Pad:shown("dpad") and not Pad:shown("a") and not Pad:shown("start"),"no buttons over the lower screen")
walks=0
left,top,scale=Prefs.viewport(true)
tap(100,192)
T.eq(walks,1,"the upper screen walks")
local lower=0
require("src.core.game4.FieldMenu").touchLower=function() lower=lower+1 end
press("a"); tick()
T.check(not Input:isDown("a") and lower==1,"a touch there goes to the lower screen")
lift("a")
-- With room at the sides they stay.
w,h=844,390
game:fitPad()
T.check(Pad:shown("dpad") and Pad:shown("a") and not Pad:shown("start"),"buttons beside the screens stay")
w,h=475,751
hot("SCREENS")
game:fitPad()
T.check(not game.dualScreen and Pad:shown("dpad"),"and back")
left,top,scale=Prefs.viewport()
Pad:applyOptions({generation=1})
T.eq(#Pad:hotbarItems(),6,"other games keep their own key bar")
game:applyOptions()

-- Two fast-forward skin buttons: one held, one that steps the speed.
speed=game:logicSpeed()
game.motion,acted,game.route={dest={}},{},{}
game:skinAction("menu",true)
T.check(acted[1]=="escape" and not game.route,"a skin's MENU works while walking")
game.motion=nil
game:skinAction("fast_forward_hold",true)
T.eq(game:logicSpeed(),4,"fast forward")
game:skinAction("fast_forward_hold",false)
T.eq(game:logicSpeed(),speed,"and back to normal")

-- The picture and the stylus both follow a skin's screen.
local shown=Skin.viewport
Skin.viewport=function() return 20,30,400,300 end
left,top,scale=Prefs.viewport()
T.check(scale==400/512 and left==20 and top==30,"a skin places the picture")
T.eq(Prefs.touch(20+256*scale,30+192*scale),256,"and the stylus with it")
Skin.viewport=shown

-- X and Y with a skin.
local function wear(body)
  local count=select(2,body:gsub("desc%d+ =",""))
  Skin.setActive(assert(Skin.parse('overlays = 1\noverlay0_full_screen = true\noverlay0_normalized = true\noverlay0_viewport = "0,0,1,0.5"\noverlay0_descs = '..count..'\n'..body)))
end
local AB='overlay0_desc0 = "a,0.88,0.72,radial,0.09,0.05"\noverlay0_desc1 = "b,0.68,0.77,radial,0.09,0.05"\n'
local own='overlay0_desc2 = "x,0.3,0.7,rect,0.05,0.05"\noverlay0_desc3 = "y,0.1,0.7,rect,0.05,0.05"\n'
local function touched(x,y)
  local got=Pad:touchpressed("skin",x,y)
  local out=(Input:isDown("x") and "x" or "")..(Input:isDown("y") and "y" or "")
  Pad:touchreleased("skin",x,y)
  return out,got
end
for _,gen in ipairs({4,5}) do
  Pad.generation=gen
  wear(AB..own)
  T.check(not Pad:skinFace(),"a skin with X and Y gets no second pair")
  T.eq(touched(w*0.3,h*0.7),"x","a skin's X"); T.eq(touched(w*0.1,h*0.7),"y","a skin's Y")
  wear(AB)
  local zones=Pad:skinFace()
  T.check(zones and zones.x and zones.y,"a skin without them gets X and Y")
  for _,name in ipairs({"x","y"}) do
    local z=zones[name]
    T.eq(touched(z.cx,z.cy),name,"the added "..name)
    T.check(z.cy-z.w/2>=h*0.5 and z.cy+z.w/2<=h and z.cx-z.w/2>=0 and z.cx+z.w/2<=w,name.." keeps off the picture")
    for _,ctl in ipairs(Skin.page().controls) do
      T.check(not Skin.hits(Skin.page(),ctl,w,h,z.cx,z.cy),name.." keeps off the skin's buttons")
    end
  end
  wear(AB..'overlay0_desc2 = "x,0.3,0.7,rect,0.05,0.05"\n')
  T.check(not Pad:skinFace().x and Pad:skinFace().y,"only the missing one is added")
  wear('overlay0_desc0 = "nul,0.5,0.5,rect,0.1,0.1"\n')
  T.check(not Pad:skinFace(),"a plain frame stays plain")
end
wear(AB..own)
for _,gen in ipairs({1,2,3}) do
  Pad.generation=gen
  local held,got=touched(w*0.3,h*0.7)
  T.check(held=="" and not got,"X of a skin does nothing in generation "..gen)
  wear(AB); T.check(not Pad:skinFace(),"and none is added"); wear(AB..own)
end
Skin.setActive(nil)
game:applyOptions()

-- The launcher's layout editor. Each game keeps its own layout.
local function edit(version,dx)
  Editor.load({version=version})
  Pad:currentBucket()
  local z=Pad:layout().l or Pad:layout().a
  local name=Pad:layout().l and Pad.shoulders and "l" or "a"
  Pad:setControlCenter(name,z.cx+dx,z.cy)
  Editor.keypressed("escape")
end
edit("heartgold",40)
local saved=Save.loadOptions()
local mine=saved.game4 and saved.game4.touchControls.layouts.portrait.positions
T.check(mine and mine.l,"L can be moved, and is saved for HeartGold")
T.check(not (saved.game3 and saved.game3.touchControls),"FireRed's layout is left alone")
game=session()
local moved=Pad:layout().l.cx
T.check(math.abs(moved-(Pad.defaultLayout(w,h,0,0,1,true).l.cx+40))<1e-6,"the game uses the saved layout")
T.check(game:writeOptions() and Save.loadOptions().game4.touchControls.layouts.portrait.positions.l,
  "saving options in the game keeps it")
-- X and Y keep to a player's own A and B until they are moved as well.
for _,at in ipairs({{a={x=0.8,y=0.5},b={x=0.6,y=0.6}},{a={x=0.8,y=0.6},b={x=0.6,y=0.6}},{a={x=0.7,y=0.5},b={x=0.7,y=0.7}}}) do
  Pad:applyOptions({generation=4,touchControls={layouts={portrait={positions=at}}}})
  T.check(apart(Pad:layout(),{"a","b","x","y"}),"X and Y stand clear of a moved A and B")
end
Pad:applyOptions({generation=4,touchControls={layouts={portrait={positions={x={x=0.5,y=0.5}}}}}})
T.check(math.abs(Pad:layout().x.cx-w/2)<1e-6 and Pad:config().layouts.portrait.positions.x,"X can be moved and saved")
game:applyOptions()
edit("firered",10)
T.eq(Save.loadOptions().game4.touchControls.layouts.portrait.positions.l.x,mine.l.x,"other games leave it alone")

-- The pad belongs to the shared module. Hand it back clean.
press("a")
game.canvas=nil
require("src.core.game4.ModHost").close=noop
game:reset()
T.check(not Input:isDown("a") and not Pad.hotkeyHandler and not game.touchControls,"closing the game lets go")
love.keypressed,love.keyreleased=keypressed,keyreleased
Pad:init()
T.finish()
