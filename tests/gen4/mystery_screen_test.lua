-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/mystery_screen_test.lua
-- MYSTERY GIFT of the main menu: its line on the title, the ways to receive,
-- the Wonder Cards and the show, by buttons, on one screen and on two.
local T=require("tests.harness").suite("HeartGold Mystery Gift menu")
local check,eq,same=T.check,T.eq,T.same
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Screens=require("tests.gen4.support.screens")
love=Screens.love()
love.graphics.getDimensions=function() return 512,384 end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local App=require("src.core.game4.mystery.App")
local MysteryGift=require("src.core.game4.MysteryGift")
local GiftFeed=require("src.online.GiftFeed")
local delay,answer=0,"ok"
GiftFeed.fetch=function(version) return {status="pending",version=version,left=delay} end
GiftFeed.poll=function(job)
  if job.left>0 then job.left=job.left-1;return "pending" end
  job.status=answer
  return answer,answer=="ok" and MysteryGift.list or "offline"
end
local SaveData=require("src.core.SaveData")
local Show=require("src.core.game4.mystery.Show")
local Title=require("src.core.game4.Title")
local Event=require("tests.gen4.support.event_run")

-- The show ends whatever comes up, and in about the time of the original.
do
  for seed=1,5 do
    math.randomseed(seed)
    local sounds={}
    local show=Show.new(function(id) sounds[#sounds+1]=id end)
    local ticks,held=0,nil
    while not show:over() and ticks<2000 do
      show:update()
      ticks=ticks+1
      if show.state==3 and not held then held=ticks end
      if held and ticks==held+30 then
        eq(show.state,3,"waits for the save")
        show.ready=true
      end
    end
    check(show:over() and ticks>300 and ticks<700,"the show is over after "..ticks)
    same(sounds,{1562},"one sound")
    same({#show.sparkles,#show.ribbons,show.main,show.below},{0,0,0,0},"and nothing is left")
  end
end

if not Event.hooked() then
  print("The menu waits for the shared files (branch requests)")
  T.finish()
  return
end

local game=require("src.core.Game4").new()
game.input:init(true)
game.cart=cart
game.dialogue=require("src.core.game4.Dialogue").new(cart)
game.font=require("src.core.game4.Font").new(cart)
local sounds,songs,restarts={},{},0
game.audio=setmetatable({play=function(_,id) songs[#songs+1]=id end,effect=function(_,id) sounds[id]=(sounds[id] or 0)+1 end},
  {__index=function() return function() end end})
function game.effect(_,id) game.audio:effect(id) end
function game.restart() restarts=restarts+1 end
local writes,full=0,false
local save=SaveData.save
SaveData.save=function(p)
  writes=writes+1
  if full then error("no space") end
  return p.mysteryGift~=nil
end
local p
local function title(dex)
  p=require("tests.gen4.support.goldenrod_save")(0,155)
  p.dex=dex
  game.pc,game.player=nil,nil
  game.title=setmetatable({mode="menu",index=1,since=0,save=p,labels={},font=game.font},Title)
end

local function go(frames)
  for _=1,frames or 20 do
    if not game.pc then return end
    game.pc:update(1/30)
    if game.pc then game.pc:draw() end
  end
end
local function press(...)
  for _,key in ipairs({...}) do
    game:action(key)
    go(2)
  end
end
local function lines()
  local list,out=game.pc.list,{}
  for i,item in ipairs(list and list.items or {}) do out[i]=item[1] end
  return table.concat(out,"/")
end
local function said() return game.pc.message and game.pc.message.text:gsub("\n"," ") end
local function until_(what,limit)
  for i=1,limit or 900 do
    if what() then return i end
    if not game.pc then return end
    go(1)
  end
end

-- The line on the title.
do
  title(false)
  press("down","down")
  local launched
  game.returnToLauncher=function() launched=true end
  press("z")
  check(launched,"without a Pokédex the third line is the launcher")
  title(true)
  launched=nil
  press("down","down","down","z")
  check(launched,"with one it is the fourth")
  title(true)
  game.nextSlot=2
  press("down","down","down","down")
  eq(game.title.index,5,"five lines")
  press("left")
  eq(game.title.index,4,"two of them in one row")
  press("right")
  eq(game.title.index,5,"both ways")
  game.nextSlot=nil
  title(true)
  game:pointer(2*60,2*140)
  check(game.pc~=nil and game.pc.player==p,"a tap opens it with the save")
  eq(songs[#songs],1150,"to its own music")
  go()
  eq(lines(),"RECEIVE GIFT/EXIT","no cards yet")
  eq(said(),"Welcome to Mystery Gift!","the greeting")
  press("x")
  go()
  same({game.pc,game.title.mode,songs[#songs]},{nil,"title","title"},"B goes back to the title")
end

-- Without a Pokédex the main menu says that gifts need one, each time.
do
  title(false)
  game.title.news=game.dialogue:message(17,3,nil,true)
  local t=game.title
  local function wait(seconds)
    game.time=(game.time or 0)+seconds
    t:update(game,seconds)
  end
  t.since=game.time or 0
  wait(0.5)
  check(not t.notice,"not at once")
  wait(0.6)
  check(t.notice and t.news:find("signal"),"then it found a gift")
  press("z","down")
  same({t.notice~=false,t.index},{true,1},"it stays for a moment and takes all keys")
  wait(0.6)
  press("down")
  check(t.notice,"only A and B close it")
  press("z")
  same({t.notice,game.player,t.mode},{false,nil,"menu"},"and that is all they do")
  wait(5)
  eq(t.notice,false,"once")
  press("down","z")
  eq(t.mode,"replace","a new game")
  press("x")
  wait(5)
  same({t.mode,t.notice},{"menu",false},"not again on the way back")
  press("x")
  eq(t.mode,"title","B leaves")
  t.mode,t.since,t.notice="menu",game.time,nil
  wait(1.1)
  wait(0.6)
  game:pointer(2*100,2*60)
  same({t.notice,game.player,t.mode},{false,nil,"menu"},"a tap closes it too and starts nothing")
  title(true)
  t=game.title
  t.since=game.time
  wait(5)
  check(not t.notice,"with one there is the line instead")
end

local function back()
  game.title.index=3
  press("z")
  go()
end
local function open()
  title(true)
  back()
end

-- Friends: only the Rangers have something, and once that is gone nobody has.
do
  open()
  press("z")
  eq(lines(),"GET FROM A FRIEND/GET VIA WIRELESS/GET VIA NINTENDO WFC/CANCEL","the ways")
  press("z")
  same({lines(),said()},{"YES/NO","DS Wireless Communications will be launched."},"asks first")
  press("down","z")
  check(lines():match("^GET FROM"),"NO goes back")
  p.mysteryGift={received={},cards={},gifts={}}
  for _,gift in ipairs(MysteryGift.offers(p,"friend",MysteryGift.list)) do p.mysteryGift.received[tostring(gift.id)]=true end
  press("z","z")
  eq(said(),"Searching for a gift. Please wait...","searches")
  go(300)
  check(game.pc.waiting,"for long")
  press("x")
  eq(said(),"There were no gifts to be found.","until B")
  press("z")
  eq(lines(),"RECEIVE GIFT/EXIT","and the menu again")
  -- The Egg of a Ranger has no card. It is saved with its own sound.
  p.mysteryGift.received={}
  local before,wrote,started=sounds[1562] or 0,writes,restarts
  press("z","z","z")
  go(100)
  eq(lines(),"POKéMON RANGER EGG/ALMIA DARKRAI/ALMIA RIOLU/OBLIVIA DEOXYS/OBLIVIA HEATRAN/OBLIVIA SHAYMIN/CANCEL","the Rangers' gifts")
  press("z","z")
  until_(function() return game.pc.arrow end)
  same({writes,sounds[1562]},{wrote+1,before+1},"saved, and it sounds so")
  check(game.pc.gift.y<0,"the Egg takes its time")
  press("z")
  go(200)
  check(game.pc.gift.y>=128,"and comes down")
  press("z")
  go()
  same({restarts,game.pc},{started+1,nil},"no card, and the game starts over")
  same({MysteryGift.hasCard(p),p.mysteryGift.gifts["1"].id},{false,2001},"in the save")
  open()
end

-- From a shop. No American card has the big show, so Celebi says 2011 here.
do
  local celebi=MysteryGift.of(62)
  celebi.place=66
  local started=restarts
  press("z","down","z","z")
  go(100)
  eq(#game.pc.list.items,10,"nine gifts and the way out")
  check(said():match("^Arceus"),"with a word about it")
  press("down","down")
  check(said():match("^Celebi"),"for each")
  press("z")
  same({game.pc.title,said(),lines()},{"Time to travel with CELEBI!","Receive this gift?","YES/NO"},"the question")
  press("down","z")
  check(lines():match("^GET FROM") and not game.pc.title,"NO")
  press("down","z","z")
  go(100)
  local wrote,saved=writes,sounds[1562] or 0
  press("down","down","z","z")
  check(game.pc.sparkle,"the show for an event of 2011")
  eq(writes,wrote+1,"saved during it")
  check(until_(function() return not game.pc.sparkle end),"until it ends")
  eq(sounds[1562],saved+1,"the show has the sound of saving")
  check(game.pc.gift and game.pc.gift.y>=128,"and Celebi is there")
  until_(function() return game.pc.arrow end)
  press("z")
  until_(function() return game.pc.message.shown>=#game.pc.message.text end)
  check(said():match("^Please pick up your gift"),"where to get it")
  go()
  press("z")
  go()
  check(game.pc.card and game.pc.card.status==38 and game.pc.card.date,"its card")
  eq(restarts,started,"not yet")
  press("z")
  go()
  same({restarts,game.pc},{started+1,nil},"and the game starts over")
  same({p.mysteryGift.received["62"],p.mysteryGift.cards["1"].id,p.mysteryGift.gifts["1"].id},{true,62,62},"in the save")
  celebi.place=nil
end

-- Over the server, without a show. A save that can't be written takes it back.
do
  local function wfc()
    press("z","down","down","z","z")
    go(100)
    local list=game.pc.list
    for _=1,#list.items do
      if list.items[list.at][1]=="The Enigma Stone!" then break end
      press("down")
    end
    press("z","z")
  end
  local kept,started=p,restarts
  back()
  eq(game.pc.player,kept,"the same save")
  eq(lines(),"RECEIVE GIFT/CHECK CARD/EXIT","now with cards")
  full=true
  wfc()
  until_(function() return game.pc.arrow end)
  check(said():match("^There was a problem"),"no space")
  eq(p.mysteryGift.received["54"],nil,"not received")
  press("z")
  go(60)
  press("z")
  go()
  eq(restarts,started+1,"starts over")
  full=false
  back()
  wfc()
  check(until_(function() return game.pc.arrow end)>60,"takes a moment")
  press("z")
  go(60)
  press("z")
  go()
  press("z")
  go()
  same({restarts,p.mysteryGift.cards["2"].id},{started+2,54},"the stone")
  -- A tap on the way out of a full album of cards.
  MysteryGift.receive(p,MysteryGift.of(24))
  back()
  press("z","down","z","z")
  go(100)
  press("z","z")
  until_(function() return game.pc.arrow end)
  check(said():match("^You are out of room"),"no room for a fourth card")
  press("z")
  go(60)
  press("z")
  eq(lines(),"RECEIVE GIFT/CHECK CARD/EXIT","back in the menu")
end

-- The cards.
do
  press("down","z")
  go()
  local app=game.pc
  eq(app.card.gift.id,62,"the first card")
  local before=sounds[1535] or 0
  press("up")
  same({app.card.gift.id,sounds[1535]},{24,before+1},"up from the first is the last")
  press("down","down")
  eq(app.card.gift.id,54,"and on")
  press("z")
  eq(lines(),"INFO/TRASH/EXIT","its menu")
  press("z")
  go(40)
  same({app.card.page,app.card.stretch},{1,1},"the other side")
  press("x")
  go(40)
  same({app.card.page,lines()},{0,"INFO/TRASH/EXIT"},"and back")
  press("down","z")
  same({said(),app.list.at},{"You haven’t received your gift yet. Do you want to discard this card?",2},"not without asking")
  press("x")
  eq(lines(),"INFO/TRASH/EXIT","no")
  press("z","up","z")
  go(5)
  same({MysteryGift.card(p,2),p.mysteryGift.received["54"],app.card.gift.id},{nil,nil,24},"gone, and the next one")
  p.mysteryGift.gifts={}
  press("down","z")
  eq(said(),"Throw this card away?","one that was collected")
  press("up","z")
  go(5)
  eq(p.mysteryGift.received["24"],true,"stays received")
  press("down","z","up","z")
  go()
  same({lines(),MysteryGift.hasCard(p)},{"RECEIVE GIFT/EXIT",false},"none left")
end

-- Two screens and touch: lines are on the upper one.
do
  game.dualScreen=true
  function game.screen() end
  local app=game.pc
  app:pointer(60,62)
  go(2)
  eq(lines(),"RECEIVE GIFT/EXIT","the lower screen has no lines")
  app:pointer(60,62,true)
  go(2)
  check(lines():match("^GET FROM"),"the upper one has")
  app:pointer(130,72+50,true)
  go(2)
  eq(lines(),"RECEIVE GIFT/EXIT","CANCEL by touch")
  press("z","down","z","z")
  go(100)
  local before=sounds[1562]
  app:pointer(40,8+2*16+4,true)
  go(2)
  eq(app.title,"Ash’s PIKACHU!","a gift by touch")
  press("z")
  until_(function() return app.arrow end)
  check(not app.sparkle and app.gift,"without the show")
  eq(sounds[1562],before+1,"but with the sound of saving")
  eq(app.title,nil,"the windows are gone")
  app:pointer(10,10)
  go(60)
  app:pointer(10,10)
  go()
  check(app.card,"any touch goes on")
  app:pointer(10,10)
  go()
  eq(game.pc,nil,"to the end")
end

-- The server answers late, or not at all.
do
  open()
  delay=300
  press("z","down","down","z","z")
  go(200)
  check(game.pc.waiting,"waits for the server")
  go(150)
  check(lines():match("^ARCEUS") or lines():match("ARCEUS/"),"and then lists what is on")
  open()
  delay,answer=0,"error"
  press("z","down","down","z","z")
  go(120)
  eq(said(),"There were no gifts to be found.","no server, no gifts")
  answer,game.pc="ok",nil
end

-- A list that is longer than its window, by buttons and by touch, on one screen
-- and on two.
do
  local list=MysteryGift.list
  local count=#list
  for i=1,3 do
    list[#list+1]={id=1000+i,route="wireless",kind=3,item=1,title="TEST "..i,about="Test "..i,text="Test",guess={}}
  end
  for _,dual in ipairs({false,true}) do
    game.dualScreen=dual
    open()
    p.mysteryGift={received={},cards={},gifts={}}
    local app=game.pc
    press("z","down","z","z")
    go(100)
    local shown=app.list
    local rows=shown.h/16
    same({#shown.items,rows},{13,8},"thirteen lines, eight show")
    local function at() return shown.items[shown.at][1] end
    local function top() go(1);return shown.top end
    for _=1,7 do press("down") end
    same({at(),top()},{"Shocking Secret Gift",1},"the last that shows")
    press("down")
    same({at(),top()},{"Heated Secret Gift",2},"scrolls by one")
    for _=1,9 do press("down") end
    same({at(),top()},{"CANCEL",6},"to the end")
    for _=1,7 do press("up") end
    same({at(),top()},{"WORLD10 CROBAT",6},"up without scrolling")
    press("up")
    same({shown.at,top()},{5,5},"and then with it")
    -- By touch: the arrows beside the window, and the lines as they show.
    local function tap(x,y) app:pointer(x,y,true);go(2) end
    tap(236,shown.y+shown.h-4)
    same({shown.at,top()},{13,6},"the arrow below brings the next line")
    check(app.list==shown,"and chooses nothing")
    tap(236,shown.y+4)
    tap(236,shown.y+4)
    same({shown.at,top()},{4,4},"the one above goes back")
    local want=shown.items[shown.top+2][1]
    tap(60,shown.y+2*16+4)
    eq(app.title,want,"a tap means the line that shows there")
    -- A held button goes on by itself.
    press("x","down","z","z")
    go(100)
    shown=app.list
    local Input=require("src.core.Input")
    local isDown=Input.isDown
    Input.isDown=function(_,key) return key=="down" end
    go(80)
    Input.isDown=isDown
    check(shown.at>5,"a held button scrolls")
    -- Nothing above the first line: that corner is a line like any other.
    while shown.at>1 do press("up") end
    tap(230,shown.y+4)
    eq(app.title,shown.items[1][1],"no arrow at the top")
    game.pc=nil
  end
  for i=#list,count+1,-1 do list[i]=nil end
end
SaveData.save=save
T.finish()
