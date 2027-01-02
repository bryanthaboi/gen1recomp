-- The opening scenes and field scripts share one event coroutine.
-- IDs are local to each zone's
-- message bank in a/0/0/3, except the New Game sequence in a/0/0/2.
local Scenes = require("src.core.game5.Scenes")
local Opening = require("src.core.game5.script.Opening")
local Script = require("src.core.game5.script.Script")
local Services = require("src.core.game5.Services")
local Ride = require("src.core.game5.field.Ride")
local ReturnPoints = require("src.core.game5.field.ReturnPoints")
local DSHooks = require("src.mods.DSHooks")
local Identity = require("src.core.game5.Identity")
local DSSpeech = require("src.mods.DSSpeech")
local DSWorld = require("src.mods.DSWorld")
local Story = {}
local Streets = require("src.core.game5.script.Streets")
Story.restoreStreet,Story.clearStreet,Story.tickStreet=Streets.restore,Streets.clear,Streets.update
local starters = {495,498,501}
Story.starters = starters

-- a/0/1/2, zone records 389–392, 396 and 317. The bedroom's script
-- (a/0/5/7 member 782) changes to the friends' theme at 0xaf and only
-- restores the zone BGM at 0x6b6. It survives the gift, battles and saves.
local mapMusic = {bedroom=1018, home=1018, bianca=1018, town=1018, lab=1064, route=1037}
function Story.fieldMusic(g)
  local p = g.player
  if p.map=="bedroom" and p.stage==0 and not g.waitingForBianca then return 1161 end
  if g.keptMusic and g.keptMusic.map==p.map then return g.keptMusic.track end
  g.keptMusic=nil
  local zone = g.field and g.field.zone and g.field:zone(p.map)
  local ride=Ride.music(p,zone)
  if ride then return ride end
  local own = zone and require("src.mods.DSAudio").song(g,zone.id)
  return own or mapMusic[p.map] or zone and (zone.songs and zone.songs[p.season or 1] or zone.music)
end

local function message(g, bank, id, species)
  local p = g.player
  local s = g.text:get(bank,id,bank~=44)
  return (s:gsub("{(%x+):%d+}",function(kind)
    if kind=="0100" then return p.name end
    if kind=="0101" then return g.battle:name(species or p.starter) end
    if kind=="0102" then return g.battle:label(p.party[1]) end
    if kind=="be01" then return "\f" end
    return ""
  end))
end

-- Each line can have a different speaker even when the name is omitted
-- from the string. Narration uses a separate dark window.
local speakers={
  [430]={
    [0]="cheren","cheren","bianca","cheren","bianca","bianca","cheren","cheren",
    "cheren","cheren","bianca","system",
    [24]="system",[25]="bianca",[26]="cheren",[27]="bianca",[28]="cheren",[29]="bianca",
    [37]="bianca",[38]="bianca",[39]="cheren",[40]="bianca",[41]="bianca",[42]="cheren",
    [43]="system",[44]="cheren",[45]="system",[46]="cheren",[47]="bianca",[48]="cheren",
    [53]="cheren",[55]="cheren",[56]="cheren",[57]="bianca",
  },
  [429]={[0]="cheren","bianca","mom","cheren","cheren","bianca","bianca","mom",
    "mom","mom","mom","mom","mom","mom"},
  [431]={[0]="dad","bianca","bianca","dad","local"},
  [435]={[2]="juniper",[3]="cheren",[4]="juniper",[7]="juniper",[8]="juniper",
    [9]="juniper",[10]="cheren",[11]="bianca",[12]="juniper",[13]="juniper",
    [15]="juniper",[16]="bianca",[17]="cheren",[18]="juniper",[19]="system",
    [20]="juniper",[21]="bianca",[22]="cheren",[23]="bianca",[24]="cheren"},
  [349]={[2]="cheren",[3]="juniper",[4]="juniper",[6]="juniper",[7]="cheren",
    [8]="cheren",[9]="bianca",[10]="bianca",[11]="cheren",[12]="bianca",
    [13]="cheren",[14]="bianca"},
  [428]={[0]="cheren","cheren","bianca","cheren","bianca","bianca","mom","mom",
    "mom","mom","cheren","mom","bianca","mom","mom","mom","cheren","bianca",
    "bianca","cheren","bianca","cheren",[29]="bianca",[30]="cheren"},
}
local topWindow={
  [349]={[3]=true,[4]=true,[6]=true,[7]=true,[8]=true,[9]=true,[10]=true,
    [11]=true,[12]=true,[13]=true,[14]=true},
  [428]={[2]=true,[5]=true,[10]=true,[12]=true,[18]=true,[19]=true,[20]=true,[21]=true,[23]=true},
  [430]={[4]=true,[28]=true,[39]=true,[42]=true,[43]=true,[44]=true,[45]=true,[46]=true,[57]=true},
  [429]={[4]=true,[5]=true,[6]=true},
  [431]={[0]=true,[1]=true,[2]=true},
  [435]={[2]=true,[4]=true,[7]=true,[8]=true,[9]=true,[12]=true,[13]=true,[15]=true,[18]=true,[19]=true,[20]=true},
}

local speech
local function say(g, bank, first, last, species)
  for id=first,last or first do
    g.speaker=speakers[bank] and speakers[bank][id]
    g.textTop=topWindow[bank] and topWindow[bank][id]
    local text=message(g,bank,id,species)
    if speech and bank==44 then speech:step(id,text) end
    g:say(text)
    g.speaker,g.textTop=nil,nil
  end
end

local function nameEntry(g, nickname, box, mon)
  Scenes.cover(g,(nickname or box) and "field" or "intro",12)
  g.mode = "name"
  g.naming:begin(g.player,nickname,box,mon)
  Scenes.reveal(g,12)
  local name=coroutine.yield()
  Scenes.cover(g,"name",12)
  Scenes.reveal(g,(nickname or box) and 12 or 23)
  return name
end

function Story.nickname(g,mon) return nameEntry(g,mon.id,nil,mon) end
function Story.boxName(g,name) return nameEntry(g,nil,name) end

local function confirmIntro(g,id)
  local prompt=message(g,44,id):gsub("%s+$","")
  g:say(prompt)
  return g:ask(prompt)
end

function Story.intro(g)
  local p = g.player
  g:scene("intro")
  Scenes.reveal(g,23)
  speech=DSSpeech.start(g)
  say(g,44,6,7)
  g.presenting=true
  Scenes.timed(g,"wipe",41/60)
  g.presenting=nil
  Scenes.release(g)
  say(g,44,8,9)
  g.minccino,g.recalling=false,true
  Scenes.timed(g,"wipe",57/60)
  g.recalling=nil
  say(g,44,10)
  g.audio:effect(1365)
  g.minccino=nil
  g:scene("selector")
  Scenes.timed(g,"wipe",40/60)
  say(g,44,11)
  repeat
    g:scene("gender")
    g.mode, g.cursor = "gender", p.gender=="girl" and 2 or 1
    coroutine.yield()
    g:scene("name")
    Scenes.timed(g,"wipe",50/60)
  until confirmIntro(g,p.gender=="boy" and 12 or 13)
  speech:answer("gender",p.gender=="girl" and 1 or 0)
  say(g,44,16)
  repeat
    p.name = nameEntry(g,false)
    g:scene("intro")
  until confirmIntro(g,17)
  speech:answer("name",p.name)
  say(g,44,21,22)
  g.friend,g.since = "cheren",g.time
  Scenes.timed(g,"wipe",37/60)
  say(g,44,23)
  g.friend,g.since = "bianca",g.time
  Scenes.timed(g,"wipe",16/60)
  say(g,44,24)
  g.friend,g.since = "trio",g.time
  Scenes.timed(g,"wipe",16/60)
  say(g,44,25)
  g.friend = "hide"
  Scenes.timed(g,"wipe",21/60)
  g.friend = nil
  Scenes.timed(g,"wipe",16/60)
  say(g,44,26)
  local name,gender=speech:finish()
  speech=nil
  p.name,p.gender=name,gender==1 and "girl" or "boy"
  g.audio:fadeMusic(0,27)
  Scenes.cover(g,"intro",55)
  g:music(nil)
  g.season=p.season or (os.date("*t").month-1)%4+1
  Scenes.timed(g,"season",4)
  g:music(1102)
  Scenes.timed(g,"aerial",17)
  g.waitingForBianca=true
  g:scene("field")
  Scenes.reveal(g,24,true)
  g.field:animate(p,"waiting",0)
  say(g,430,0)
  Scenes.field(g,"turn")
  say(g,430,1)
  Scenes.field(g,"glasses")
  Scenes.field(g,"stairs")
  g.audio:effect(1369)
  g.waitingForBianca=nil
  g:music(Story.fieldMusic(g))
  Scenes.field(g,"arrival")
  say(g,430,2)
  Scenes.field(g,"stepAside")
  say(g,430,3)
  Scenes.field(g,"approach")
  say(g,430,4)
  Scenes.field(g,"look")
  say(g,430,5,6)
  Scenes.field(g,"faceGift")
  say(g,430,7)
end

function Story.pickStarter(g)
  g:scene("starter")
  g.choice,g.choiceAt = nil,nil
  repeat
    g.mode,g.zoomAt = "starter",nil
    coroutine.yield()
    g.zoomAt,g.unzoomAt=g.time,nil
    g.audio:cry(starters[g.choice])
    if g:ask(message(g,430,20)) then break end
    g.unzoomAt=g.time
  until false
  g.audio:effect(1976)
  Scenes.timed(g,"takeball",82/60)
  g.gift,g.gifts,g.zoomAt,g.choiceAt,g.unzoomAt=nil,nil,nil,nil,nil
  return g.choice
end

local function gift(g)
  local p = g.player
  say(g,430,11)
  Scenes.cover(g,"field",12)
  Scenes.reveal(g,16)
  Scenes.gift(g,message(g,430,12))
  Story.pickStarter(g)
  p.starter = starters[g.choice]
  local given=DSHooks.gift(g,{species=p.starter,level=5})
  p.party[1] = Identity.gift(g.battle,p,given.species,given.level)
  Identity.met(g,p,p.party[1])
  p.party[1].nickname=given.nickname
  p.seen[require("src.core.game5.Species").key(given.species)] = true
  g:scene("field")
  Scenes.reveal(g,16,true)
  g.audio:fanfare(1304)
  say(g,430,24)
  Scenes.waitFanfare(g)
  Scenes.field(g,"biancaChoice")
  say(g,430,25)
  Scenes.field(g,"cherenChoice")
  say(g,430,26,26,starters[g.choice%3+1])
  Scenes.cover(g,"field",12)
  Scenes.reveal(g,12)
  Scenes.field(g,"starterBattle")
  say(g,430,27,29)
  local first = g:fight("bianca")
  g.field.messy = true
  g.audio:effect(1923)
  Scenes.field(g,"smoke")
  say(g,430,first=="win" and 37 or 38)
  say(g,430,39)
  Scenes.field(g,"lookAround")
  say(g,430,40,41)
  Scenes.field(g,"help")
  say(g,430,42)
  g.audio:effect(1391)
  say(g,430,43)
  if p.party[1].hp==p.party[1].maxHp then
    say(g,430,46)
  else
    say(g,430,44)
    g.audio:effect(1391)
    say(g,430,45)
  end
  g.battle:heal(p)
  Scenes.field(g,"switch")
  say(g,430,47,48)
  Scenes.field(g,"challenge")
  say(g,430,53,53,starters[g.choice%3+1])
  local second = g:fight("cheren")
  say(g,430,second=="win" and 55 or 56)
  say(g,430,57)
  Scenes.field(g,"downstairs")
  g:music(mapMusic.bedroom)
  g.audio:effect(1369)
  g.battle:heal(p)
  g.field.messy = nil
  p.stage = 1
  Opening.begin(p,g.battle.data.cart)
  p.vars[0x4037] = 0x830 -- a/0/5/7 member 782 +0x3e9
end

local function question(g,bank,id)
  local prompt = message(g,bank,id):gsub("%s+$","")
  local before,last = prompt:match("^(.*)\f(.*)$")
  if bank==435 then g.speaker,g.textTop="juniper",true end
  if before then g:say(before) end
  local answer=g:ask(last or prompt)
  g.speaker,g.textTop=nil,nil
  return answer
end

local function obtain(g,id,plural)
  local key = id>=428
  local item = plural and g.text:get(280,id) or
    key and g.text:get(54,id) or g.text:get(279,id):gsub("{.-}","")
  local msg = g.text:get(283,key and 1 or 0,true)
  msg = msg:gsub("{ff00:%d+}",""):gsub("{0109:1}",item)
  if key then Scenes.receive(g,id) end
  g.audio:fanfare(key and 1303 or 1302)
  g.speaker,g.highlight,g.textTop="system",item,g.player.map=="route"
  g:say((msg:gsub("{0100:0}",function() return g.player.name end)))
  g.speaker,g.highlight,g.textTop=nil,nil,nil
end

local function lab(g)
  local p = g.player
  say(g,435,2,4)
  Scenes.field(g,"labPace")
  if question(g,435,5) then
    repeat
      p.party[1].nickname = nameEntry(g,p.starter)
    until not p.party[1].nickname or g:ask(message(g,435,6))
  end
  say(g,435,p.party[1].nickname and 7 or 8)
  say(g,435,9,10)
  Scenes.field(g,"labQuestion")
  say(g,435,11,12)
  Scenes.field(g,"labStep")
  say(g,435,13)
  while not question(g,435,14) do say(g,435,15) end
  say(g,435,16,18)
  Scenes.receive(g,"dex")
  g.audio:fanfare(1303)
  g.highlight=g.text:get(435,19,true):match("{ff00:2}(.-){ff00:0}")
  say(g,435,19)
  g.highlight=nil
  Scenes.waitFanfare(g)
  say(g,435,20)
  Scenes.field(g,"leaveLab")
  g.audio:effect(1369)
  say(g,435,21,22)
  p.stage = 4
  Opening.begin(p,g.battle.data.cart)
end

local function changeRoom(g,target)
  Scenes.cover(g,"field",8)
  g:place(target)
  Scenes.reveal(g,8)
end

local function meetProfessor(g)
  local p=g.player
  if p.stage==2 then return say(g,428,1) end
  say(g,428,3)
  Scenes.field(g,"enterLab")
  changeRoom(g,g.field:tile(p,777,740))
  Scenes.field(g,"approachJuniper")
  lab(g)
end

local function route(g)
  local p = g.player
  say(g,428,29,30)
  Scenes.field(g,"meetJuniper")
  say(g,349,2,3)
  Scenes.field(g,"demoStart")
  g:fight("tutorial")
  Scenes.field(g,"demoEnd")
  say(g,349,4)
  p.balls = 5
  obtain(g,4,true)
  say(g,349,6)
  Scenes.field(g,"juniperLeaves")
  say(g,349,7,9)
  Scenes.field(g,"routeNotice")
  say(g,349,10)
  Scenes.field(g,"routeLook")
  say(g,349,11,13)
  say(g,349,14,14,({[495]=501,[498]=495,[501]=498})[p.starter])
  Scenes.field(g,"split")
  p.stage = 5
  Opening.begin(p,g.battle.data.cart)
end

local function redirect(g,target)
  if target.seamless then return target end
  local p=g.player
  local map,x,y=DSWorld.warp(g,target.map,target.x,target.y,{x=p.x,y=p.y})
  if not map then return target end
  local at={}
  for key,value in pairs(p) do at[key]=value end
  at.map,at.x,at.y,at.rail,at.upper=map,x,y,nil,nil
  local tile=g.field:tile(at,x,y)
  if tile~="floor" and tile~="grass" then
    require("src.core.Logger").warn("warp.destination answered a blocked tile: %s,%s",x,y)
    return target
  end
  return {map=map,x=x,y=y,dir=target.dir,swift=target.swift}
end

function Story.warp(g, target)
  local p = g.player
  if p.stage==0 then return say(g,430,8) end
  if p.stage>=5 and (p.postgame or p.map:match("^zone:") or target.map:match("^zone:")) then
    local before={map=p.map,x=p.x,y=p.y,dir=p.dir,rail=p.rail,upper=p.upper,liftHeight=p.liftHeight,
      surf=p.services and p.services.surf==p.map or nil}
    local season,display,month=p.season,g.season,p.services and p.services.month
    target=redirect(g,target)
    if target.seamless or target.swift then g:place(target) else changeRoom(g,target) end
    local ok,err,committed=Script.enter(g,g.field:zone(p.map),before.map~=p.map)
    g.scriptError=err
    if not ok then
      if committed then return g:say(err) end
      -- A visit can apply a pending thaw before running the new script.
      -- Keep the previous terrain and pending month on a failed transfer.
      p.season,g.season=season,display
      if p.services then p.services.month=month end
      g:place(before)
      p.season,g.season=season,display
      if p.services then p.services.month=month end
      g:say(err)
    end
    return
  end
  if target.map=="route" then
    if p.stage<4 then return say(g,428,0) end
    if p.stage==4 then
      g:music(1161)
      Scenes.field(g,"lineNotice")
      say(g,428,18)
      Scenes.field(g,"lineUp")
      say(g,428,19,21)
      Scenes.field(g,"ready")
      say(g,428,23)
      Scenes.field(g,"firstStep")
    end
  elseif target.map=="lab" and p.stage<4 then
    return meetProfessor(g)
  end
  local from = p.map
  target=redirect(g,target)
  -- ov021 FIELD_BUILDMODEL_GetNodeKindTableEntry. The Nuvema houses
  -- and lab have door models 164 and 165, both kind 1. Scripted lab
  -- movements run the corresponding sounds alongside the animation.
  local meetMom=from=="lab" and p.stage==4 and not p.townMap
  if from=="town" and target.map~="route" then
    g.audio:effect(1669)
    Scenes.field(g,"enterDoor")
  end
  if from=="route" or target.map=="route" then
    -- Nuvema and Route 1 are connected field maps with no door wipe.
    g:place(target)
  else
    changeRoom(g,target)
    if target.map=="town" and not meetMom then Scenes.field(g,"exitDoor") end
  end
  if p.map=="home" and from~="home" then p.returnPoint=ReturnPoints.forZone(390) end
  if p.map=="home" and p.stage==1 then
    Scenes.field(g,"homeEntry")
    say(g,429,0)
    Scenes.field(g,"homeStep")
    say(g,429,1,3)
    Scenes.field(g,"homeNotice")
    say(g,429,4)
    Scenes.field(g,"noticePlayer")
    say(g,429,5)
    Scenes.field(g,"thankMom")
    say(g,429,6)
    Scenes.field(g,"leaveHome")
    g.audio:effect(1369)
    g:music(1085)
    say(g,429,7)
    Scenes.field(g,"lookDownstairs")
    say(g,429,8)
    Scenes.field(g,"facePlayer")
    say(g,429,9)
    Scenes.cover(g,"field",16)
    g.audio:fanfare(1300)
    g.battle:heal(p)
    g.blackHold=true
    if g.audio:fanfarePlaying() then Scenes.waitFanfare(g)
    else Scenes.timed(g,"fanfare",0.5) end
    g.blackHold=nil
    Scenes.reveal(g,16)
    say(g,429,10)
    obtain(g,p.gender=="boy" and 621 or 626)
    say(g,429,11)
    p.stage = 2
    Opening.begin(p,g.battle.data.cart)
  elseif p.map=="bianca" and p.stage==2 then
    Scenes.field(g,"notice")
    say(g,431,0,1)
    Scenes.field(g,"talkBianca")
    say(g,431,2)
    Scenes.field(g,"leaveBianca")
    g.audio:effect(1369)
    p.stage = 3
    Opening.begin(p,g.battle.data.cart)
  elseif p.map=="town" and meetMom then
    g.audio:effect(1369)
    say(g,428,5)
    Scenes.field(g,"meetMom")
    say(g,428,6,7)
    Scenes.field(g,"maps")
    say(g,428,8)
    obtain(g,442)
    Scenes.field(g,"mapCheren")
    say(g,428,9,10)
    Scenes.field(g,"mapBianca")
    say(g,428,11,12)
    Scenes.field(g,"stepBack")
    say(g,428,13)
    Scenes.field(g,"mapReturn")
    say(g,428,14,15)
    Scenes.field(g,"momHome")
    say(g,428,16,17)
    Scenes.field(g,"leaveTown")
    p.townMap = true
    Opening.begin(p,g.battle.data.cart)
  elseif p.map=="route" and p.stage==4 then
    route(g)
  end
end

function Story.blackout(g)
  local p=g.player
  local target,err=ReturnPoints.blackout(g.field,p)
  if not target then return nil,err end
  DSWorld.blackedOut(g,target.map,target.x,target.y)
  g.field:clearAnimation()
  Streets.clear(g)
  g:say((g.text:get(37,3):gsub("{0100:1}",function() return g.player.name end)))
  if target.map=="home" and not p.postgame then
    changeRoom(g,target)
    Script.resetLocal(p)
    g.battle:heal(p)
    say(g,429,13)
  else
    Story.warp(g,target)
    if g.scriptError then return nil,g.scriptError end
    g.battle:heal(p)
  end
  return true
end

function Story.wild(g, options)
  local before=Script.snapshot(g.player)
  if g:fight("wild",options)=="lose" then
    local ok,err=Story.blackout(g)
    if not ok then
      Script.restore(g.player,before)
      if g.scriptError~=err then g:say(err) end
    end
  end
end

local function dispatch(g,zone,event,previous)
  local ok,err,committed=Script.run(g,zone,event.script,event)
  g.scriptError=err
  if not ok then
    if previous and not committed then
      g.player.map,g.player.x,g.player.y,g.player.dir=previous.map,previous.x,previous.y,previous.dir
      g.player.rail,g.player.upper,g.player.liftHeight=previous.rail,previous.upper,previous.liftHeight
    end
    if err then g:say(err) end
  end
  -- A ride goes on once the script that starts it has ended.
  local after=g.afterScript
  g.afterScript=nil
  if ok and after then after() end
  return ok
end

local backward={up={0,1},down={0,-1},left={1,0},right={-1,0}}
function Story.step(g,from)
  local p,field=g.player,g.field
  if p.stage<5 or not field.triggerAt then return false end
  local trigger=field:triggerAt(p,p.x,p.y,from and from.running)
    or require("src.core.game5.script.Trainers").spotted(g)
  if not trigger then return false end
  local d=backward[p.dir]
  local before={map=p.map,x=p.x+d[1],y=p.y+d[2],dir=p.dir,rail=p.rail,upper=p.upper,liftHeight=p.liftHeight}
  if from then before.x,before.y,before.rail,before.upper=from.x,from.y,from.rail,from.upper end
  g:event(dispatch,field:zone(p.map),trigger,before)
  return true
end

-- A trainer who looks around or strolls can also find the player.
function Story.idle(g,dt)
  local p=g.player
  if p.stage<5 then return false end
  local seen=require("src.core.game5.field.Idle").update(g,dt)
  if not seen then return false end
  require("src.core.game5.field.Route").cancel(g)
  g:event(dispatch,g.field:zone(p.map),seen)
  return true
end

-- Shared event 2250 announces the first egg whose cycles have run out.
function Story.common(g,id)
  if g.script then return dispatch(g,g.field:zone(g.player.map),{script=id}) end
  g:event(dispatch,g.field:zone(g.player.map),{script=id})
  return true
end

function Story.hatch(g)
  if not require("src.core.game5.Breeding").ready(g.player) then return false end
  g:event(dispatch,g.field:zone(g.player.map),{script=2250})
  return true
end

local signs = {[775]=35,[785]=31,[780]=32,[774]=34}
function Story.talk(g, kind, x, y)
  local p = g.player
  if g.field.activeStreet and p.map==g.field:mapName(g.field.activeStreet) then
    local crowd=require("src.core.game5.field.StreetCrowd")
    local slot=crowd.at(g.field,x,y)
    if slot then
      if dispatch(g,g.field:zone(p.map),slot) then crowd.spoken(slot) end
      return
    end
  end
  local healing=p.map=="zone:398" and p.vars[0x407b]==1
  if Services.interact(g,kind,x,y) then
    if healing and p.vars[0x407b]==2 then
      local ok,err=Script.arrive(g,g.field:zone(p.map))
      g.scriptError=err
      if not ok then
        p.vars[0x407b]=1
        g:say(err)
      end
    end
    return
  end
  local counter=kind=="wall" and x and g.field.attribute and g.field:attribute(p,x,y)==212
  if g.field.objectAt and (kind=="actor" or kind=="sign" or kind=="local" or counter) then
    local obj=g.field:objectAt(p,x,y)
    if counter and not obj then obj=g.field:objectAt(p,2*x-p.x,2*y-p.y) end
    if obj and obj.script and obj.script>0 then
      return dispatch(g,g.field:zone(p.map),obj)
    end
  end
  -- The scripts start a conversation or sign with PlaySE 0x547.
  -- Only successful interactions get a chime, including tap-to-talk.
  if kind=="gift" or kind=="mom" or kind=="juniper" or kind=="dad"
      or kind=="cheren" or kind=="bianca" or kind=="sign" or kind=="local" then
    g.audio:effect(1351)
  end
  if kind=="gift" then
    if p.stage==0 then gift(g) else say(g,430,31) end
  elseif kind=="mom" then
    say(g,429,12)
    g.audio:fanfare(1300)
    Scenes.waitFanfare(g)
    g.battle:heal(p)
    say(g,429,13)
  elseif kind=="juniper" then
    if p.stage==3 then lab(g) else say(g,435,20) end
  elseif kind=="dad" then say(g,431,3)
  elseif kind=="cheren" or kind=="bianca" then
    local cheren = kind=="cheren"
    if p.map=="bedroom" then say(g,430,cheren and 9 or 10)
    elseif p.map=="lab" then say(g,435,cheren and 24 or 23)
    elseif p.stage==4 then say(g,428,cheren and 19 or 18)
    elseif cheren and p.map=="town" then meetProfessor(g)
    else say(g,428,cheren and 3 or 2) end
  elseif kind=="sign" then
    if p.map=="route" then say(g,349,y==710 and 31 or 29)
    else say(g,428,x==785 and y==757 and 33 or signs[x] or 31) end
  elseif kind=="local" then
    if p.map=="bianca" then say(g,431,4)
    elseif p.map=="route" then
      if x==794 and not p.potionGift then
        say(g,349,26)
        p.potionGift, p.potions = true, p.potions+1
        obtain(g,17)
      else say(g,349,x==794 and 27 or 28) end
    elseif x==774 then
      say(g,428,question(g,428,25) and 26 or 27)
    else say(g,428,x==783 and 24 or 28) end
  elseif kind=="end" then
    g:say(("Unresolved map connection at %s (%d, %d)."):format(p.map,x,y))
  end
end

return Story
