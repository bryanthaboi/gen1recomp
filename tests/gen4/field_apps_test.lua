local T=require("tests.harness").suite("HeartGold field applications")
local Inventory=require("src.core.game4.Inventory")
local FieldMenu=require("src.core.game4.FieldMenu")
for _,name in ipairs({"Bag","Party","Dex","Gear"}) do
  T.check(package.loaded["src.core.game4."..name]~=nil,name.." is ready before the first field input")
end
local Bag=require("src.core.game4.Bag")
local Party=require("src.core.game4.Party")
local Dex=require("src.core.game4.Dex")
local Gear=require("src.core.game4.Gear")
local Strip=require("tests.gen4.support.gear")
local Mart=require("src.core.game4.Mart")
local Roster=require("src.core.game4.battle.Roster")
local function noop() end

local menu=setmetatable({icons={}},FieldMenu)
local game={player={}}
menu:pointer(game,200,100)
T.check(not game.player.run,"shoes are required")
game.player.shoes=true
menu:pointer(game,200,100)
T.check(game.player.run,"running shortcut toggles after getting shoes")

local rom=os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local f=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local original=love
  local function dummy(w,h,fmt,bytes)
    if bytes and type(w)=="number" then assert(#bytes==w*h*4) end
    return {setFilter=noop,setWrap=noop,setPixel=noop,release=noop,setTexture=noop,send=noop,
      getDimensions=function() return 256,256 end}
  end
  love={image={newImageData=dummy},graphics={newImage=dummy,newMesh=dummy,
    newShader=dummy,newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,
    setColor=noop,setBlendMode=noop,draw=function(img) assert(img) end,push=noop,pop=noop,rectangle=noop,translate=noop,
    clear=noop,setShader=noop,setDepthMode=noop,translate=noop,scale=noop,
    getScissor=noop,setScissor=noop,transformPoint=function(x,y) return x,y end}}
  local p={map=67,sprite=0,name="Ethan",starter=155,bag=true,gear=true,trainerCard=true,
    canSave=true,optionsButton=true,shoes=true,dex=true,badges=1,money=1200,wins=2,
    contacts={["0"]=true,["1"]=true,["10"]=true},party={
      {species=155,hp=3,level=5},{species=16,hp=2,level=5},{species=19,hp=0,level=3},
      {species=161,hp=4,level=4,status="poison"},{species=13,level=2},{species=10,level=3},
    }}
  Roster.prepare(cart,p)
  local app=Party.new(cart,p,noop)
  app:draw()
  app:mousepressed(360,64,1)
  app:mousepressed(400,140,1)
  app:mousepressed(72,40,1)
  T.eq(p.party[1].species,155,"the two are on their way first")
  for _=1,16 do app:update(1/30) app:draw() end
  T.eq(p.party[1].species,16,"they change halfway")
  app:keypressed("down")
  T.eq(app.cursor,1,"nothing else goes on meanwhile")
  for _=1,17 do app:update(1/30) end
  T.eq(p.party[1].species,16,"touch Switch swaps the lead")
  T.eq(p.starter,155,"starter identity independent of order")
  app:keypressed("down")
  app:keypressed("down")
  T.eq(app.cursor,5,"navigate to bottom row")
  app:mousepressed(380,240,1)
  app:keypressed("z")
  app:draw()
  T.eq(app.summary.mon.species,10,"summary for sixth member")
  for _=1,60 do app:update(1/60) end
  app:keypressed("x")
  for _=1,60 do app:update(1/60) end
  T.check(not app.summary,"back to the party")
  app:draw()
  Inventory.add(p,17,2)
  Inventory.add(p,155)
  require("src.core.Input"):init(true)
  local bag=Bag.new(cart,p,noop)
  bag:mousepressed(96,32,1)
  T.eq(bag:descriptionLines(),bag.messages:message(221,17,nil,true),
    "medicine pocket keeps Potion's three cartridge lines")
  bag.game={cart=cart,player=p,audio={effect=noop},dialogue=require("src.core.game4.Dialogue").new(cart)}
  bag:mousepressed(96,100,1)
  bag:draw()
  bag:mousepressed(96,288,1)
  bag:draw()
  bag:mousepressed(360,64,1)
  bag:draw()
  -- The medicine works while the party looks on.
  local function busy() for _=1,400 do if not bag.party then return end bag:update(1/60) bag:draw() end end
  busy()
  T.check(bag.party and bag.party.errand.message,"the party says how much it was")
  bag:keypressed("z")
  busy()
  T.check(not bag.party,"back in the Bag")
  T.eq(p.hp,p.maxHp,"item use updates mirrored starter HP")
  T.eq(p.party[1].hp,2,"target selection leaves other members alone")
  T.eq(Inventory.count(p,17),1,"consume exactly one potion")
  bag:select(5)
  bag.game.player.settings={2}
  for _,key in ipairs({"z","down","z"}) do bag:keypressed(key) for _=1,12 do bag:update(1/60) end end
  T.eq(bag.party.cursor,2,"the cursor is on the one from before")
  bag.party.cursor=1
  bag:keypressed("z")
  for _=1,120 do bag:update(1/60) end
  bag:keypressed("z")
  busy()
  T.eq(p.party[1].item,155,"give berry to selected partner")
  T.eq(Inventory.count(p,155),0,"held item leaves bag")
  app=Party.new(cart,p,noop)
  for _,key in ipairs({"z","down","down","z","down","z"}) do app:keypressed(key) end
  T.eq(p.party[1].item,nil,"take held berry")
  T.eq(Inventory.count(p,155),1,"taken item returns to bag")
  app:draw()
  Inventory.add(p,468)
  p.apricorns={["0"]=1,["3"]=5,["6"]=12}
  require("src.core.Input"):init(true)
  bag.game={cart=cart,player=p,audio=bag.audio,dialogue=require("src.core.game4.Dialogue").new(cart)}
  bag.audio,bag.running=nil,nil
  bag:select(8)
  bag:keypressed("z")
  bag:keypressed("z")
  T.check(bag.game.pc and bag.game.pc.mode=="view","the Apricorn Box opens over the Bag")
  for _=1,10 do bag.game.pc:update(1/30) end
  bag.game.pc:action("x")
  for _=1,40 do if bag.game.pc then bag.game.pc:update(1/30) end end
  T.check(not bag.game.pc,"close box")
  bag.game=nil
  T.eq(Inventory.count(p,468),1,"key item is reusable")
  local target
  app=Party.new(cart,p,noop,function(i) target=i end,"Select a Pokémon.")
  app:draw()
  app:mousepressed(380,240,1)
  T.eq(target,6,"trade target selection")

  -- dex_test.lua has the rest of the Pokédex.
  local dex=Dex.new(cart,p,noop)
  for _=1,120 do dex:update(1/60) end
  T.eq(dex.entries[4],155,"Johto index for Cyndaquil")
  T.eq(dex.entries[10],16,"Johto index for Pidgey")
  T.eq(dex.total,6,"seen species")

  local egg={egg=true,species=175,level=1,hp=1,maxHp=10}
  T.check(not Inventory.use(p,17,egg,cart),"cannot heal an Egg")
  local eggs=Party.new(cart,{party={egg}},noop)
  eggs:draw()
  eggs:keypressed("z")
  eggs:draw()
  T.eq(#eggs.buttons,3,"an Egg only offers Summary, Switch and Quit")

  local gear=Gear.new(cart,p,noop)
  gear:draw()
  gear:keypressed("right")
  T.eq(gear.picked,"close","Map Card not yet available")
  Strip.to(gear,"phone")
  gear:keypressed("z")
  gear:draw()
  T.check(gear.submenu=="contact" and not gear.lines,"offer Call, Sort and Quit first")
  gear:keypressed("up")
  gear:keypressed("z")
  T.check(not gear.submenu and not gear.lines,"Quit only closes the contact menu")
  p.map=63
  gear:mousepressed(110,32,1)
  gear:mousepressed(352,176,1)
  gear:update(1/60)
  gear:update(1/60)
  gear:update(1)
  gear:draw()
  T.eq(gear.lines[1],"Hello? Ethan?","Mother greets the player on her home map")
  T.eq(#gear.lines,4,"separate greeting, next page and two scrolls")
  gear:keypressed("z")
  T.check(gear.lines[gear.page]:find("your\nvoice")~=nil,"phone preserves embedded breaks")
  gear:mousepressed(256,320,1)
  T.check(gear.lines[gear.page]:find("voice, but") == 1,"phone scroll retains previous line")
  gear:keypressed("z")
  gear:keypressed("z")
  T.check(gear.hangup~=nil,"tone after the last page")
  gear:update(1.2)
  T.check(not gear.lines,"hang-up returns to list")
  p.map=60
  local function keys(...)
    for _,key in ipairs({...}) do gear:keypressed(key) end
  end
  keys("z","z")
  T.check(gear.lines[2]:find("errand")~=nil,"outside house uses errand call")
  p.flags={[tostring(0x79)]=true}
  keys("x","z","z")
  T.check(gear.lines[2]:find("home, dear"),"after the officer asks for the rival's name")
  p.flags[tostring(0xA7)]=true
  p.map=67
  keys("x","z","z")
  T.check(gear.lines[2]:find("Cherrygrove"),"Mom's greeting depends on the map")
  gear:update(1);gear:update(1)
  for _=1,#gear.lines do gear:keypressed("z") end
  T.eq(gear.submenu,"savings","savings choice")
  gear:draw()
  gear:keypressed("z")
  T.check(p.saveMoney and p.flags[tostring(0x986)],"saving choice shared with field scripts")
  keys("x","z","down","z")
  gear:draw()
  T.eq(gear.submenu,"sort","sort submenu")
  keys("down","z")
  T.same(gear.contacts,{10,0,1},"alphabetic phonebook ranks")
  keys("z","down","z","down","down","z")
  T.same(gear.contacts,{1,0,10},"location ranks")
  keys("z","down","z","z")
  T.same(gear.contacts,{0,1,10},"title ranks")
  keys("z","down","z","down","down","down","z")
  gear:draw()
  keys("down","down","z")
  T.same(gear.contacts,{1,10,0},"manual move")
  gear=Gear.new(cart,p,noop)
  T.same(gear.contacts,{1,10,0},"reopen preserves list order")
  local panels={}
  local dual={dualScreen=true,screen=function(_,n) panels[#panels+1]=n end}
  gear.game=dual
  keys("z","z","z")
  gear:draw()
  bag.game=dual
  bag:draw()
  T.same(panels,{1,2,1,2},"phone and Bag draw both screens and restore lower")
  p.mapCard=true
  gear=Gear.new(cart,p,noop)
  gear:mousepressed(250,352,1)
  gear:draw()
  Strip.wait(gear)
  gear:draw()
  T.check(gear.map,"Map Card accessible after the guide")
  p.sprite=97
  gear=Gear.new(cart,p,noop)
  Strip.to(gear,"map")
  gear:draw()

  local mart=Mart.new(cart,p,noop)
  mart.game={hud={arrow=noop}}
  for _,key in ipairs({"z","z","z","z","z","down","z"}) do
    mart:draw()
    require("tests.gen4.support.screens").press(mart,key,90)
  end
  game={cart=cart,player=p,hud={message=noop,yesNo=noop},effect=noop,
    dialogue=require("src.core.game4.Dialogue").new(cart),font=require("src.core.game4.Font").new(cart)}
  menu=FieldMenu.new(game)
  T.eq(#menu.icons,8,"seven cartridge applications and EXIT")
  menu.cursor=5
  menu:action(game,"z")
  T.check(game.pc and getmetatable(game.pc).drawUpper and not menu.panel,"the Trainer Card covers the menu")
  game.pc=nil
  menu.cursor,p.radioCard=4,true
  menu:action(game,"z")
  Strip.to(menu.panel,"settings")
  T.check(menu.panel.setting,"the Pokégear has its settings")
  Strip.to(menu.panel,"phone")
  menu:action(game,"x")
  menu:action(game,"x")
  T.check(not menu.panel,"and closes from them")
  game.menu,game.options=menu,require("src.core.SaveData").defaultOptions()
  game.time,p.settings=0,{1,0,0,0,0,0}
  local frames={}
  game.hud.message=function(_,text,frame) frames[#frames+1]={text,frame} end
  menu.recomp=require("src.core.game4.Recomp").new(game)
  local options=menu.recomp
  for i,row in ipairs(options:top().view) do if row.id=="group.graphics" then options:top().index=i end end
  options:action("z")
  options:pointer(230,60)
  options:draw()
  T.same(frames[1],{"WINDOW TYPE 2",1},"frame sample uses the preview text bank")
  game.time=2
  options:draw()
  T.eq(#frames,1,"temporary preview clears")
  game.dualScreen,game.screen=true,dual.screen
  options:draw()
  T.same(frames[2],frames[1],"upper display keeps the frame sample visible")
  menu.recomp=nil
  local selected
  game.hud.yesNo=function(_,value) selected=value end
  game.dialog,game.prompt,game.pages,game.no="Test",true,{},true
  game.isPrinting=noop
  FieldMenu.drawLower(game)
  T.check(selected and game.lowerMenu.confirm==game.dialogue:message(196,23),"lower prompt and Next button")
  game.dialog,game.prompt=nil,nil
  game.unlock={slot=3,start=1.5}
  FieldMenu.drawLower(game)
  T.check(game.unlock.icon and game.lowerMenu.icons[3],"single animated Bag unlock")
  game.unlock=nil
  game.action=function(_,key) selected=key end
  FieldMenu.touchLower(game,202,166)
  T.eq(selected,"z","lower field action button")
  FieldMenu.touchLower(game,44,156)
  T.check(menu.panel and menu.panel.book,"touch a field app without entering Start first")
  menu:draw(game)
  T.eq(menu.panel.picked,"phone","with the card of the last time")
  menu:action(game,"x")
  game.dualScreen=false
  local asked,restarted
  local say,before=game.say,game.menu
  game.say=function(self,text,after,prompt) asked={text,after,prompt} end
  game.restart=function(_,title) restarted=title end
  game.menu=menu
  T.eq(menu.icons[8].caption,"EXIT","the caption of the cartridge")
  menu:pointer(game,124,162)
  T.check(asked[1]=="RETURN TO MAIN\nMENU?" and asked[3] and game.no,"EXIT asks as in the older games, on NO")
  T.check(not game.menu and not restarted,"and does nothing yet")
  asked[2](false)
  T.check(game.menu and not restarted,"NO goes back to the menu")
  asked[2](true)
  T.eq(restarted,true,"YES goes to the title screen")
  game.say,game.restart,game.no,game.menu=say,nil,nil,before
  menu:pointer(game,124,122)
  T.eq(menu.recomp:top().view[1].id,"group.speed","Options opens the settings")
  menu:draw(game)
  menu:action(game,"z")
  menu:draw(game)
  menu:action(game,"x")
  menu:action(game,"x")
  for _=1,14 do menu:update(1/60) end
  T.check(not menu.recomp,"return from Options")
  menu:draw(game)
  p.gearCard=2
  for _,slot in ipairs({1,2,3,4,5,6}) do
    menu.cursor=slot
    menu:action(game,"z")
    menu:draw(game)
    if menu.panel and menu.panel.flow then menu.panel:update(1) end
    -- Letters come first, and then B says no.
    for _=1,400 do if menu.saving and not menu.saving.prompt then menu:update(1/60) end end
    menu:action(game,"x")
    for _=1,30 do if menu.saving then menu:update(1/60) end end
    if menu.panel and menu.panel.flow then menu.panel:update(1) end
    T.check(not menu.panel and not menu.card and not menu.saving,"close field app "..slot)
  end
  love=original
end
T.finish()
