-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/recorder_app_test.lua
-- The Vs. Recorder itself: from the Bag and from its button, its menu by keys
-- and by touch on one screen and on two, My Video to its end, stopped, too
-- long and of another version, its owner's profile, deleting it, the prints.
local T=require("tests.harness").suite("HeartGold Vs. Recorder")
local Screens=require("tests.gen4.support.screens")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love=Screens.love()
local nothing=setmetatable({},{__index=function() return function(self) return self end end})
love.math={newTransform=function() return nothing end}
love.graphics.newQuad=function() return nothing end
do
  local ffi,new=require("ffi"),love.image.newImageData
  love.image.newImageData=function(w,h)
    local data=new(w,h)
    data.getFFIPointer=function() data.bytes=data.bytes or ffi.new("uint8_t[?]",data.w*data.h*4) return data.bytes end
    return data
  end
end
local App=require("src.core.game4.recorder.App")
local Bag=require("src.core.game4.Bag")
local Hud=require("src.core.game4.Hud")
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Recording=require("src.core.game4.battle.Recording")
local Registered=require("src.core.game4.field.Registered")
local Roster=require("src.core.game4.battle.Roster")
local Save=require("src.core.game4.recorder.Save")
local Encoder=require("src.core.SaveData")
local Video=require("tests.gen4.support.video")
local eq,check=T.eq,T.check
local dialogue=require("src.core.game4.Dialogue").new(cart)
local function text(id,...) return dialogue:message(13,id,{...},true) end
local function copy(value) return Encoder.decode(Encoder.encode({v=value})).v end

local heard,songs,levels={},{},{}
local function player(video)
  local p=Profile.new(0,"Ethan") Profile.prepare(p)
  p.map,p.x,p.z,p.starter,p.level,p.bag=60,1,1,155,5,true
  p.party={{species=155,level=5}}
  Roster.prepare(cart,p)
  Inventory.add(p,465)
  if video then Profile.get(p,"recorder").video=copy(video) end
  return p
end
local function field(p,dual)
  heard,songs,levels={},{},{}
  local audio={sfxGain=1,effects={}}
  function audio:effect(id) if self.sfxGain>0 then heard[#heard+1]=id end end
  function audio:play(id) songs[#songs+1]=id end
  function audio:stopMusic() songs[#songs+1]="silence" end
  function audio:fadeMusic(to) levels[#levels+1]=to end
  setmetatable(audio,{__index=function(_,key) if key=="fanfarePlaying" or key=="effectPlaying" or key=="cryPlaying" then return function() return false end end
    return key~="paused" and key~="radio" and function() end or nil end})
  local game={player=p,cart=cart,dialogue=dialogue,time=5,world={},events={},dualScreen=dual or nil,audio=audio,
    hud=Hud.new(cart),screen=function() end,say=function() end}
  return game
end
-- As Game4 does it: the page, then a battle.
local drawn=0
local function pass(game,frames)
  for _=1,frames or 1 do
    if game.pc then game.pc:update(1/30) end
    if game.battle then game.battle:update(1/30) end
    drawn=drawn+1
    if game.pc and drawn%7==0 then game.pc:draw() end
  end
end
local function until_(game,test,label,limit)
  for _=1,limit or 400 do
    if test() then return true end
    pass(game)
  end
  check(false,label)
end
local function ready(game,label)
  until_(game,function() return game.pc and game.pc.choices and game.pc.menu and game.pc.idle end,"the menu of "..label)
end
local function open(p,dual)
  local game=field(p,dual)
  App.open(game)
  pass(game,120)
  game.pc:action("z")
  ready(game,"the title")
  return game,game.pc
end
local function press(game,key,label) game.pc:action(key) pass(game,2) if label then ready(game,label) end end
local function names(app)
  local out={}
  for i,row in ipairs(app.choices) do out[i]=row.text end
  return table.concat(out,", ")
end
local function row(app,index) local r=app.choices[index] return math.floor(r.x)+80,r.y end
local function last() return heard[#heard] end

-- ------- how it opens
do
  local p=player()
  local game=field(p)
  local bag=Bag.new(cart,p,function() end)
  bag.game,game.menu=game,bag
  bag:select(8)
  for i,item in ipairs(bag.items) do if item==465 then bag.selection=i end end
  bag:keypressed("z") bag:keypressed("z")
  check(game.pc and getmetatable(game.pc)==App,"USE in the Bag opens it")
  pass(game,120) game.pc:action("z") ready(game,"the one from the Bag")
  press(game,"x")
  until_(game,function() return not game.pc end,"CANCEL closes it")
  check(game.menu==bag,"and the Bag is there again")
  p.registered={465}
  game=field(p)
  check(Registered.use(game,1) and getmetatable(game.pc)==App,"its button opens it too")
  eq(levels[1],42,"the field's music goes on softly")
  local app=game.pc
  pass(game,20)
  check(not app.choices,"the title waits")
  eq(heard[1],1398,"the dots fly in")
  pass(game,100)
  check(app.main.shown and not app.choices,"TOUCH HERE!")
  app:pointer(10,100)
  ready(game,"the title touched")
  eq(names(app),text(0)..", "..text(2),"without the Frontier there are two choices")
  app:pointer(row(app,2))
  until_(game,function() return not game.pc end,"CANCEL by touch")
  eq(levels[#levels],127,"and the music is back")
  p.flags["2507"]=true
end

-- ------- the menu
for _,dual in ipairs({false,true}) do
  local label=dual and "two screens: " or "one screen: "
  local p=player()
  p.flags["2507"]=true
  local game,app=open(p,dual)
  eq(names(app),text(0)..", "..text(1)..", "..text(2),label.."the root")
  app:pointer(row(app,1)) pass(game,3) ready(game,"the videos")
  eq(names(app),text(4)..", "..text(5)..", "..text(6)..", "..text(3),label.."BATTLE VIDEOS")
  eq(#app.path,1,label.."which stands on the upper screen")
  heard={}
  app:pointer(row(app,1)) pass(game,3)
  eq(app.sub.notice,text(269),label.."there is no video")
  eq(last(),1404,label.."with a sound of its own")
  app:pointer(128,2) pass(game,2)
  check(not app.sub.notice and app.choices,label.."any touch takes that away")
  app:pointer(row(app,2)) pass(game,3) ready(game,"the others")
  eq(names(app),table.concat({text(8),text(8),text(8),text(3)},", "),label.."no videos of others")
  eq(#app.path,2,label.."two on the way")
  check(app.path[1].dim and not app.path[2].dim,label.."the first of them dark")
  app:pointer(row(app,2)) pass(game,3)
  eq(app.sub.notice,text(269),label.."nothing there either")
  app:pointer(row(app,4)) pass(game,3) ready(game,"the videos again")
  eq(#app.path,1,label.."EXIT goes back up")
  check(names(app):find(text(4),1,true),label.."to the same menu")
  -- The same with keys: down, A, and B for the last one.
  press(game,"down") press(game,"down") press(game,"down")
  press(game,"z","deleting")
  eq(names(app),text(39)..", "..text(40)..", "..text(3),label.."DELETE VIDEOS by keys")
  press(game,"z")
  eq(app.sub.notice,text(269),label.."nothing to delete")
  press(game,"x","the videos by B")
  press(game,"x","the root by B")
  eq(#app.path,0,label.."at the root")
  -- Colours.
  eq(app.scheme,0,label.."green")
  heard={}
  app:pointer(253,90) pass(game,60)
  eq(app.scheme,1,label.."the right edge has the next colours")
  eq(last(),1403,label.."with a sound")
  app:pointer(2,90) pass(game,60) app:pointer(2,90) pass(game,60)
  eq(app.scheme,6,label.."the left one goes round")
  press(game,"r") pass(game,60) press(game,"l") pass(game,60) press(game,"l") pass(game,60)
  eq(app.scheme,5,label.."L and R do it too")
  press(game,"x")
  until_(game,function() return not game.pc end,label.."CANCEL by B")
  eq(Save.scheme(p),5,label.."the colours are kept")
  game,app=open(p,dual)
  eq(app.scheme,5,label.."for the next time")
end

-- ------- My Video
local short -- a video that ends soon
for seed=4,80,4 do
  local video=Video.fight(cart,seed)
  if not short or #video.log<#short.log then short=video end
end
short.streak=7
local function videos(p,dual)
  local game,app=open(p,dual)
  app:pointer(row(app,1)) pass(game,3) ready(game,"the videos")
  return game,app
end
local function shown(game,label) until_(game,function() return game.pc.main.shown and game.pc.sub.shown end,label) end
for _,dual in ipairs({false,true}) do
  local label=dual and "two screens: " or "one screen: "
  local p=player(short)
  local game,app=videos(p,dual)
  app:pointer(row(app,1)) pass(game,3)
  shown(game,label.."the page of My Video")
  eq(app.main.panel,82,label.."six against six")
  eq(app.lower,app.sub,label.."the buttons are on the touch screen")
  if dual then app:pointer(130,30) else app:pointer(50,170) end
  pass(game,3)
  shown(game,label.."the profile")
  eq(app.main.panel,80,label.."VIEW PROFILE")
  p.favourite={species=155,form=0}
  p.greeting,p.geonet={bank=0,number=1,words={5,6}},{country=105,region=0}
  if dual then app:pointer(130,30) else app:pointer(128,100) end
  pass(game,3) shown(game,label.."the video again")
  eq(app.main.panel,82,label.."CLOSE PROFILE")
  press(game,"up") press(game,"up") press(game,"z") pass(game,3) shown(game,label.."the profile by keys")
  eq(app.main.panel,80,label.."with everything filled in")
  press(game,"x") pass(game,3) shown(game,label.."closed by B")

  -- To its end.
  songs={}
  if dual then app:pointer(128,88) else app:pointer(128,170) end
  until_(game,function() return game.battle end,label.."PLAY")
  eq(songs[1],1117,label.."to the music of the Frontier")
  eq(levels[#levels],127,label.."as loud as ever")
  local child,seen=app.child,false
  for _=1,200000 do
    if not game.battle then break end
    pass(game)
    if game.battle and game.battle.phase=="choose" and not game.battle.anim then seen=true end
  end
  check(not game.battle and not seen,label.."it ends without asking anything")
  eq(child.deck.sum,short.sum,label.."as it did")
  eq(songs[#songs],p.map,label.."the field's music is back")
  pass(game,30)
  check(game.pc==app and app.main.shown and app.main.panel==82 and app.level==0,label.."and the page is there")
  check(not app.main.notice,label.."with nothing to say")

  -- Stopped.
  press(game,"z")
  until_(game,function() return app.child and app.child.ready end,label.."the STOP button",3000)
  if dual then app:pointer(128,100) pass(game,20) check(not app.child.pressed,label.."elsewhere nothing happens") end
  heard={}
  if dual then app:pointer(128,170) else app:pointer(230,12) end
  eq(heard[1],1501,label.."STOP")
  pass(game,6)
  check(not app.child.halted,label.."takes a moment")
  pass(game,6)
  eq(app.child.words[1],dialogue:message(197,1261,nil,true),label.."Playback paused.")
  eq(songs[#songs],"silence",label.."all is quiet")
  until_(game,function() return not app.child end,label.."it goes back",3000)
  eq(#heard,1,label.."and no sound was heard")
  pass(game,30)
  check(app.main.shown and app.level==0,label.."to the page")
  press(game,"x") pass(game,3) ready(game,"the videos after that")
  eq(#app.path,1,label.."EXIT leads to the menu")
  check(app.lower==app.main,label.."which has the touch screen again")
end

-- ------- what can't be played
do
  local p=player(short)
  local game,app=videos(p,true)
  app:pointer(row(app,1)) pass(game,3) shown(game,"My Video")
  local mine=Profile.get(p,"recorder").video
  mine.version=Recording.version+1
  app:pointer(128,88) pass(game,30)
  check(not game.battle,"a video of other rules isn't played")
  eq(app.main.notice,dialogue:message(197,1263,nil,true).."\n"..dialogue:message(197,1264,nil,true),"its data is corrupted")
  app:pointer(128,88) pass(game,2)
  check(not app.main.notice and not app.child,"a touch takes that away and does no more")
  check(Save.video(p)==mine,"it is still in the save")
  mine.version,mine.sum=Recording.version,(mine.sum+1)%2^32
  app:pointer(128,88) pass(game,30)
  check(app.main.notice and not game.battle,"nor one that would go another way")
end
do
  -- 1024 bytes are full before the battle is over.
  local limit=Recording.limit
  Recording.limit=6
  local long=Video.fight(cart,4)
  local p=player(long)
  local game,app=videos(p,true)
  app:pointer(row(app,1)) pass(game,3) shown(game,"a long one")
  app:pointer(128,88)
  until_(game,function() return app.child and app.child.halted end,"it stops by itself",60000)
  eq(app.child.words[1],dialogue:message(197,1265,nil,true),"Battle is too long.")
  until_(game,function() return not app.child end,"and goes back",3000)
  Recording.limit=limit
end

-- ------- recorded with buttons and the stylus, on one screen and on two
do
  local Fight=require("src.core.game4.frontier.Fight")
  local keys={"z","z","z","z","z","up","down","left","right","x","escape"}
  for _,seed in ipairs({25,109,117,205,6,7,8}) do
    local p=player()
    p.settings[1],p.settings[2]=seed%3,1
    local app={cart=cart,game=field(p,seed%2==0),p=p,record={},launch=function(self,child,done) self.child,self.done=child,done end}
    local b=Fight.launch(app,Video.how(cart,seed),function() end)
    local before=Encoder.encode({v=p})
    app.child:frame()
    for _=1,60000 do
      if app.child.over then break end
      if b.phase~="choose" or b.anim or b.transition then b:update(1/6)
      elseif b.menu=="options" and math.random(10)>1 then b:keypressed("x")
      elseif math.random(3)==1 then b:mousepressed(math.random(0,511),math.random(0,383),1)
      else b:keypressed(keys[math.random(#keys)]) end
    end
    app.done()
    check(Recording.check(cart,copy(app.record.video)),"battle "..seed.." goes the same way again")
    eq(Encoder.encode({v=p}),before,"and the player has all that was there before")
  end
end

-- ------- looking through a long one lets frames go by
do
  local p=player(short)
  local game,app=videos(p,true)
  app:pointer(row(app,1)) pass(game,3) shown(game,"My Video")
  local clock,now,late=os.clock,0,0
  os.clock=function() now=now+0.03 return now end
  app:pointer(128,88)
  for _=1,4000 do
    pass(game)
    if game.battle then break end
    late=late+1
  end
  os.clock=clock
  check(game.battle,"it is played in the end")
  check(late>20,"after "..late.." frames")
end

-- ------- deleting it
for _,dual in ipairs({false,true}) do
  local p=player(short)
  local game,app=videos(p,dual)
  local function question()
    app:pointer(row(app,3)) pass(game,3) ready(game,"deleting")
    app:pointer(row(app,1)) pass(game,3)
    until_(game,function() return app.main.notice end,"the question")
    eq(app.main.notice,text(282,"Ethan"),"Do you want to delete it?")
  end
  question()
  app:pointer(190,56) pass(game,3) ready(game,"NO")
  check(Save.video(p) and names(app):find(text(39),1,true),"NO leads back")
  press(game,"x","up")
  question()
  app:pointer(76,56) pass(game,3)
  eq(app.main.notice,text(283),"Is it really OK?")
  press(game,"z") ready(game,"NO the second time")
  check(Save.video(p),"NO is still possible, and where A begins")
  press(game,"x","up")
  question()
  press(game,"up") press(game,"up") press(game,"z") press(game,"up") press(game,"z")
  until_(game,function() return app.main.notice==text(285) end,"The data was deleted.")
  eq(Save.video(p),nil,"it is gone")
  press(game,"z") ready(game,"the end of it")
  app:pointer(row(app,1)) pass(game,3)
  eq(app.sub.notice,text(269),"nothing is left to delete")
end

-- ------- the Frontier record
for _,dual in ipairs({false,true}) do
  local p=player()
  p.flags["2507"]=true
  p.vars["16461"],p.vars["16462"],p.vars["16463"],p.vars["16464"]=4,3,2,1
  Profile.get(p,"frontier").points=1234
  local game,app=open(p,dual)
  heard={}
  app:pointer(row(app,2)) pass(game,3)
  until_(game,function() return app.main.front and app.prints and app.prints[1].scale==1 end,"the prints")
  pass(game,3)
  check(heard[1]==1403 and heard[2]==1401,"fly in")
  eq(app.points,1234,"the points")
  eq(app.prints[1].x,128,"the Tower at the top")
  eq(app.prints[4].place.got,1,"the Castle's isn't won")
  if dual then app:pointer(128,165) else app:pointer(50,170) end
  pass(game,3)
  eq(last(),1402,"and out")
  ready(game,"after the record")
  eq(#app.path,0,"at the root again")
end

-- The first visit to the gatehouse brings it.
do
  local F=require("tests.gen4.support.frontier")
  local p=F.player(cart)
  p.flags["2507"]=nil
  p.vars["16614"]=1
  local spot=require("src.core.game4.World").new(cart)
  spot:setPlayer(p)
  local someone=spot:objects(273)[1]
  F.run(cart,p):go(273,someone.x,someone.z+1,"up")
  check(p.flags["2507"],"FRONTIER RECORD is there after the gatehouse")
end

-- ------- in the save
do
  local p=player(short)
  Save.paint(p,3)
  local kept=copy(p)
  eq(Save.scheme(kept),3,"the colours come back")
  check(Recording.check(cart,Save.video(kept)),"and so does the video")
end
check(love.draws()>0,"something was drawn")
T.finish()
