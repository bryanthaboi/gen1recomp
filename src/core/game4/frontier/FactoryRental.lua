-- The Battle Factory's two screens: three of six Pokémon are picked for rent,
-- or one is traded for one of the last opponent's (battle_factory_app.c and
-- battle_factory_app_grid.c). It runs as a child of the Frontier's screen, a
-- step per frame. FactoryArt.lua draws it. Where there is one screen it is the
-- touch screen, and SELECT or a tap on a free spot shows the other until
-- something else is pressed.
local Dialogue = require("src.core.game4.Dialogue")
local Fight = require("src.core.game4.frontier.Fight")
local Look = require("src.core.game4.frontier.FactoryArt")
local Maps = require("src.core.game4.Maps")
local Sound = require("src.core.game4.field.Sound")
local Rental = {}
Rental.__index = Rental
local floor = math.floor
local TEAM, NOBODY, HALL = 3, 255, 275
local select, confirm, belt, arrived = 1500, 1508, 1553, 1656
local WIDE, NARROW = 3, 6 -- the two frames around buttons

-- ------- where the cursor can be

-- Each place has its middle, then where up, down, left and right lead. From
-- 128 on they go back to where one came from, or else to the rest of it. area
-- is what the stylus hits: top, bottom, left, right.
local grids={
  rent={
    {24,64,0,0,5,1,area={44,83,4,43}},{64,64,1,1,0,2,area={44,83,44,83}},{104,64,2,2,1,3,area={44,83,84,123}},
    {144,64,3,3,2,4,area={44,83,124,163}},{184,64,4,4,3,5,area={44,83,164,203}},{224,64,5,5,4,0,area={44,83,204,243}},
    {64,104,6,8,6,7,area={92,115,12,115}},{192,104,7,8,6,7,area={92,115,140,243}},
    {128,128,134,8,8,8,area={116,139,76,179}},
  },
  give={
    {64,64,3,3,3,1,area={44,83,44,83}},{120,64,3,3,0,2,area={44,83,100,139}},{176,64,3,3,1,3,area={44,83,156,195}},
    {212,128,128,128,2,0,area={116,139,180,243}},
    {64,104,4,6,4,5,area={92,115,12,115}},{192,104,5,6,4,5,area={92,115,140,243}},
    {128,128,132,6,6,6,area={116,139,76,179}},
  },
  -- The fourth is only there for two systems.
  take={
    {64,64,4,4,5,1,area={44,83,44,83}},{120,64,4,4,0,2,area={44,83,100,139}},{176,64,4,4,1,4,area={44,83,156,195}},
    {0,0,3,3,3,3,area={-1,-1,-1,-1}},
    {44,128,0,0,2,5,area={116,139,12,75}},{212,128,0,0,4,0,area={116,139,180,243}},
    {64,128,6,6,6,7,area={116,139,12,115}},{192,128,7,7,6,7,area={116,140,140,243}},
  },
}
-- Those that are off while the menu of a Pokémon is open, and while it isn't.
local off={rent={[true]={},[false]={[6]=true,[7]=true,[8]=true}},
  give={[true]={[3]=true},[false]={[4]=true,[5]=true,[6]=true}},
  take={[true]={[3]=true,[4]=true,[5]=true},[false]={[3]=true,[6]=true,[7]=true}}}
local ways={{"up",3,4},{"down",4,3},{"left",5,6},{"right",6,5}}

-- What lies on the touch screen, by row of buttons: tiles, width and text.
local rows={
  rent={0,{2,12,12,5},{18,12,12,6},{10,15,12,7}},
  drop={0,{2,12,12,5},{18,12,12,8},{10,15,12,7}},
  give={3,{23,15,7,19}},
  exchange={0,{2,12,12,20},{18,12,12,21},{10,15,12,22}},
  take={2,{2,15,7,23},{23,15,7,24}},
  receive={1,{2,15,12,25},{18,15,12,22}},
}

local function moved(self,at)
  self.at=at
  local place=self.grid[at+1]
  local menu=self.kind=="rent" and 6 or self.kind=="give" and 4 or 6
  local small=self.kind=="give" and at==3 or self.kind=="take" and (at==4 or at==5)
  if at>=menu or small then
    self.button.x,self.button.y,self.button.seq=place[1],place[2],small and NARROW or WIDE
    if small then self.cursor.hidden,self.button.hidden=true,false end
  else
    self.cursor.x,self.cursor.y=place[1],place[2]
    if self.kind~="rent" then self.cursor.hidden,self.button.hidden=false,true end
  end
end
local function to(self,at) self.at,self.from=at,nil end

local function steer(self,way)
  local at,closed=self.at,off[self.kind][self.menu]
  local go,straight=self.grid[at+1][way[2]],true
  if go>=128 then go=self.from or go-128 end
  while closed[go] do
    straight=false
    local next=self.grid[go+1][way[2]]%128
    if next==go or next==at then return end
    go=next
  end
  if go==at then return end
  self.from=straight and self.grid[go+1][way[3]]>=128 and at or nil
  moved(self,go)
  return "move"
end

-- GridInputHandler_HandleInput_NoHold: a place that was chosen, "move",
-- "cancel" or nil. Waits for the next frame first.
local function input(self)
  self:wait()
  local keys=self.keys
  if keys.touch then
    local x,y,hit=keys.touch[1],keys.touch[2],false
    for i,place in ipairs(self.grid) do
      local top,bottom,left,right=unpack(place.area)
      if y>=top and y<=bottom and x>=left and x<=right then
        hit=true
        if not off[self.kind][self.menu][i-1] then
          self.from=nil
          moved(self,i-1)
          return i-1
        end
      end
    end
    -- A tap on a free spot turns to the other screen, as in the summary.
    if not hit and not self.game.dualScreen then self.other=true end
    return
  end
  for _,way in ipairs(ways) do if keys[way[1]] then return steer(self,way) end end
  if keys.a then return self.at end
  if keys.b then return "cancel" end
end

-- ------- what both have in common

function Rental:wait(frames) for _=1,frames or 1 do coroutine.yield() end end
local function effect(self,id) Sound.effect(self,id) end
local function hush(self,id) if self.audio and self.audio.stopEffect then self.audio:stopEffect(id) end end

local function fade(self,out,wait)
  for step=1,6 do
    self:wait(wait)
    local level=-floor((out and step or 6-step)*16/6)
    self.light.main,self.light.sub=level,level
  end
end

local function say(self,id,...) self.message=self.text:message(194,id,{...},true) end
local function row(self,which)
  self.labels={}
  self.row=which and rows[which][1]
  if which then for i=2,#rows[which] do self.labels[i-1]=rows[which][i] end end
end

-- BattleFactoryApp_UpdateButtonFlash
local function press(self,which)
  effect(self,select)
  for i=0,3 do
    self.lit=i%2==0 and which or nil
    self:wait(2)
  end
end

-- YesNoPrompt_HandleInput. The answer blinks. The Poké Balls let the belt
-- shine through as long as it asks.
local function ask(self)
  local prompt={no=false,lit=true}
  self.ask=prompt
  local answer
  repeat
    self:wait()
    local keys=self.keys
    local x,y=unpack(keys.touch or {})
    if x and x>=200 and x<248 and y>=80 and y<144 then answer=y<112
    elseif keys.a then answer=not prompt.no
    elseif keys.b then answer=false
    elseif keys.up or keys.down then
      prompt.no=not prompt.no
      effect(self,select)
    end
  until answer~=nil
  effect(self,confirm)
  prompt.no=not answer
  for i=0,8 do
    prompt.lit=floor(i/2)%2==0
    self:wait()
  end
  self.ask=nil
  return answer
end

local function show(self,slot,mon,flip,fading)
  -- Pokémon that may not be mirrored have the bit for it.
  if flip and self.cart:member("a/0/0/2",mon.species):byte(26)>=128 then flip=false end
  self.pics[slot]={mon=mon,flip=flip,fade=fading and 16 or nil}
end
local function own(self,fading,taken)
  for i=0,TEAM-1 do
    if taken and i==self.picked[1] then show(self,i,taken,false,fading) else show(self,i,self.party[i+1],true,fading) end
  end
end

local function put(self)
  self.balls={}
  for i=1,self.trade and TEAM or #self.party do
    self.balls[i]={home=self.grid[i][1],x=self.grid[i][1],y=64,seq=0,since=self.time,
      picked=self.trade and #self.picked==0}
  end
end

local function roll(self)
  self.belt=self.belt+8
  if self.turn%4==0 then
    if self.turn>=16 then self.turn=0 end
    self.shade=self.turn/4+2
  end
  self.turn=self.turn+1
end
local function rollIn(self)
  repeat
    self:wait()
    roll(self)
    for _,ball in ipairs(self.balls) do ball.x=math.max(ball.home,ball.x-8) end
  until self.balls[1].x==self.balls[1].home
  hush(self,belt)
  effect(self,arrived)
  for _,ball in ipairs(self.balls) do ball.seq,ball.since=4,self.time end
  self.turn=8
end
local function away(self) for _,ball in ipairs(self.balls) do ball.x=ball.x+248 end end
local function rollOut(self)
  local gone
  repeat
    self:wait()
    roll(self)
    gone=0
    for _,ball in ipairs(self.balls) do
      if ball.x-8<-24 then ball.hidden,gone=true,gone+1 else ball.x=ball.x-8 end
    end
  until gone==#self.balls
  hush(self,belt)
  effect(self,arrived)
  self.turn=8
end

local function middle(self,seq,rest)
  self.center={seq=seq,since=self.time}
  if rest then return end
  repeat
    self:wait()
    local _,over=self.frames.frame(seq,self.time-self.center.since)
  until over
end

-- BattleFactoryApp_SlideIn
local function arrive(self)
  self:wait(2)
  away(self)
  self.belt=264
  fade(self,false,3)
  effect(self,belt)
  rollIn(self)
  middle(self,1)
  if self.trade then own(self,true) else show(self,0,self.party[1],false,true) end
  self:wait(2)
end

local function look(self,mon) self.icon=mon end

-- PokemonSummary for those who are on the belt. The moves stay in their order.
local function summary(self)
  fade(self,true,1)
  self:wait()
  local at
  local records=Fight.copy(self.party)
  local screen=require("src.core.game4.Summary").new(self.cart,self.p,records,self.at0+1,function(slot) at=slot-1 end,{fixed=true})
  screen.game,screen.audio=self.game,self.audio
  self.summary=screen
  self.light.main,self.light.sub=0,0
  repeat self:wait() until screen.closed
  self.summary=nil
  self.light.main,self.light.sub=-16,-16
  self.at0,self.center=at,{seq=4,since=self.time}
  self.shade=5
  for _,ball in ipairs(self.balls) do ball.seq,ball.since=0,self.time end
  return at
end

-- ------- renting

function Rental:chosen(index)
  for i,at in ipairs(self.picked) do if at==index then return i-1 end end
end

local function rentNames(self,at)
  self.names={}
  for i,index in ipairs(self.picked) do self.names[i-1]=self.party[index+1] end
  if not self:chosen(at) then self.names[#self.picked]=self.party[at+1] end
end
local function rentSlots(self)
  self.slots={}
  for i=0,math.min(TEAM-1,#self.picked) do self.slots[i]=i==#self.picked and 3 or 2 end
end
local function preview(self)
  if self.at>=6 then return end
  local slot,count=self:chosen(self.at),#self.picked
  if slot then
    if self.pics[count] then self.pics[count].hidden=true end
  else show(self,count,self.party[self.at+1]) end
  self.mark=slot or count
end
local function numbered(self) say(self,0,#self.picked+1) end

local function rentMenu(self,open)
  self.menu=open
  row(self,open and (self:chosen(self.at0) and "drop" or "rent") or nil)
  self.button.hidden=not open
  self.cursor.bank=open and 1 or 0
  if open then
    moved(self,6)
    self.from=nil
  else to(self,self.at0) end
end

local function balled(self,at,picked)
  local ball=self.balls[at+1]
  ball.picked,ball.seq,ball.since=picked,picked and 1 or 0,self.time
end

local function rentAll(self,back)
  self.kind,self.grid="rent",grids.rent
  local place=self.grid[self.at0+1]
  self.at,self.menu=self.at0,false
  self.cursor,self.button={x=place[1],y=place[2],bank=0},{seq=WIDE,hidden=true}
  for _,at in ipairs(self.picked) do balled(self,at,true) end
  look(self,self.party[self.at0+1])
  rentNames(self,self.at0)
  rentSlots(self)
  self.mark=self:chosen(self.at0) or #self.picked
  numbered(self)
  self.ready=true
  if back then
    preview(self)
    rentMenu(self,true)
    fade(self,false,3)
  else rentMenu(self,false) end
  self:wait()
end

local function pick(self)
  balled(self,self.at0,true)
  self.picked[#self.picked+1]=self.at0
  if #self.picked<TEAM then numbered(self) end
  rentSlots(self)
end
local function drop(self)
  balled(self,self.at0,false)
  if #self.picked>=2 and self.picked[1]==self.at0 then
    self.picked[1]=self.picked[2]
    show(self,0,self.party[self.picked[1]+1])
  end
  self.picked[#self.picked]=nil
  numbered(self)
  preview(self)
  rentSlots(self)
  rentNames(self,self.at0)
end
local function undo(self)
  if self.pics[#self.picked] then self.pics[#self.picked].hidden=true end
  balled(self,table.remove(self.picked),false)
  numbered(self)
  preview(self)
  rentSlots(self)
  rentNames(self,self.at)
end

local function rentSure(self)
  self:wait()
  self.cursor.hidden=true
  local mark=self.mark
  self.mark=nil
  self:wait(4)
  say(self,1,TEAM)
  if ask(self) then return true end
  self.cursor.hidden,self.mark=false,mark
  self:wait()
  self.picked[#self.picked]=nil
  balled(self,self.at0,false)
  numbered(self)
  rentSlots(self)
end

local function rent(self)
  rentAll(self)
  while true do
    local did=input(self)
    if did=="move" then
      effect(self,select)
      preview(self)
      if self.at<6 then
        look(self,self.party[self.at+1])
        rentNames(self,self.at)
      end
    elseif did=="cancel" then
      if self.at>=6 then
        effect(self,select)
        rentMenu(self,false)
        self:wait()
      elseif #self.picked>0 then
        effect(self,select)
        undo(self)
        self:wait()
      end
    elseif did and did<6 then
      effect(self,select)
      self.at0=did
      preview(self)
      look(self,self.party[did+1])
      rentNames(self,did)
      rentMenu(self,true)
    elseif did then
      press(self,did-5)
      if did==6 then
        summary(self)
        rentAll(self,true)
      else
        rentMenu(self,false)
        if did==7 then
          if self:chosen(self.at0) then drop(self) else pick(self) end
        end
        self:wait()
        if #self.picked==TEAM and rentSure(self) then return self.picked end
      end
    end
  end
end

-- ------- trading: whom to give

local function giveMenu(self,open)
  self.menu=open
  row(self,open and "exchange" or "give")
  self.button.hidden=not open
  self.cursor.bank=open and 1 or 0
  if open then moved(self,4) self.from=nil else to(self,self.at0) end
end
local function giveMark(self)
  if self.at==3 then self.mark=nil elseif self.at<3 then self.mark=self.at end
end
local function giveAll(self,back)
  self.kind,self.grid="give",grids.give
  local place=self.grid[self.at0+1]
  self.at,self.menu=self.at0,false
  self.cursor,self.button={x=place[1],y=place[2],bank=0},{seq=WIDE,hidden=true}
  self.slots,self.names={[0]=2,2,2},{[0]=self.party[1],self.party[2],self.party[3]}
  self.mark=self.at0
  look(self,self.party[self.at0+1])
  say(self,9)
  self.ready=true
  giveMenu(self,back or false)
  if back then fade(self,false,3) end
  self:wait()
end

-- True ends it all.
local function unsure(self)
  self:wait()
  say(self,10)
  return ask(self)
end

-- True once one is chosen, false if there is no trade.
local function give(self,setup)
  if setup then giveAll(self) end
  while true do
    local did=input(self)
    local quit
    if did=="move" then
      effect(self,select)
      if self.at==3 then look(self) elseif self.at<3 then look(self,self.party[self.at+1]) end
      giveMark(self)
    elseif did=="cancel" then
      effect(self,select)
      if self.at>=4 then giveMenu(self,false) else quit=true end
    elseif did and did<3 then
      effect(self,select)
      self.at0=did
      look(self,self.party[did+1])
      giveMark(self)
      giveMenu(self,true)
    elseif did==3 then
      look(self)
      giveMark(self)
      press(self,1)
      quit=true
    elseif did then
      press(self,did-3)
      if did==4 then
        summary(self)
        own(self)
        giveAll(self,true)
      else
        giveMenu(self,false)
        if did==5 then
          self.picked={self.at0}
          row(self)
          return true
        end
      end
    end
    if quit then
      row(self)
      self.button.hidden,self.cursor.bank=true,1
      if unsure(self) then return false end
      row(self,"give")
      self.button.hidden=self.at~=3
      self.cursor.bank=0
      say(self,9)
      self:wait(2)
    end
  end
end

-- BattleFactoryApp_SwitchPage: one belt goes and the other comes.
local function switch(self)
  self:wait()
  self.names,self.icon,self.message=nil,nil,nil
  for _,pic in pairs(self.pics) do pic.whiter=true end
  self:wait(2)
  self.ready,self.pics,self.slots,self.mark=false,{},{},nil
  middle(self,2)
  self.center=nil
  effect(self,belt)
  rollOut(self)
  local taking=#self.picked>0
  self.grid=taking and grids.take or grids.give
  put(self)
  away(self)
  effect(self,belt)
  rollIn(self)
  middle(self,1)
  own(self,true,taking and self.others[1] or nil)
  self:wait(21)
end

-- ------- trading: whom to take

local function takeMenu(self,open)
  self.menu=open
  row(self,open and "receive" or "take")
  self.button.hidden=not open
  self.cursor.bank=open and 1 or 0
  if open then moved(self,6) self.from=nil else to(self,self.at0) end
end
local function other(self,at)
  local slot=self.picked[1]
  local mon=at and self.others[at+1]
  look(self,mon)
  self.names[slot]=mon
  if mon then
    show(self,slot,mon)
    self.mark=slot
  else self.pics[slot].hidden=true end
end

-- true for a trade, false for none, nil to go back.
local function take(self)
  self.kind,self.grid="take",grids.take
  local slot=self.picked[1]
  self.at0,self.at,self.menu=0,0,false
  self.cursor,self.button={x=64,y=64,bank=0},{seq=WIDE,hidden=true}
  self.slots,self.names={},{}
  for i=0,TEAM-1 do
    self.slots[i]=i==slot and 3 or 2
    self.names[i]=i==slot and self.others[1] or self.party[i+1]
  end
  self.mark=slot
  look(self,self.others[1])
  self.ready=true
  takeMenu(self,false)
  self:wait()
  say(self,13)
  while true do
    local did=input(self)
    local quit
    if did=="move" then
      effect(self,select)
      if self.at<3 then other(self,self.at) elseif self.at<6 then other(self) end
    elseif did=="cancel" then
      effect(self,select)
      if self.at>=6 then takeMenu(self,false) else quit=true end
    elseif did and did<3 then
      effect(self,select)
      self.at0=did
      other(self,did)
      takeMenu(self,true)
    elseif did==4 or did==5 then
      other(self)
      press(self,did-3)
      if did==4 then
        row(self)
        self.button.hidden=true
        self.picked,self.at0={},0
        return
      end
      quit=true
    elseif did==6 then
      press(self,1)
      takeMenu(self,false)
      row(self)
      say(self,14)
      if ask(self) then
        self.picked[2]=self.at0
        self:wait()
        return true
      end
      say(self,13)
      row(self,"take")
      self.button.hidden=self.at<4
    elseif did==7 then
      press(self,2)
      takeMenu(self,false)
    end
    if quit then
      row(self)
      self.button.hidden,self.cursor.bank=true,1
      if unsure(self) then return false end
      row(self,"take")
      self.button.hidden=self.at<4
      self.cursor.bank=0
      self:wait(2)
      say(self,13)
    end
  end
end

local function trade(self)
  while give(self,true) do
    switch(self)
    local done=take(self)
    if done then return self.picked end
    if done==false then break end
    switch(self)
  end
  return {NOBODY,NOBODY}
end

-- ------- a child of the Frontier's screen

-- Names of the Factory, and where the summary says they are from.
local function records(challenge,mons)
  local Factory=require("src.core.game4.frontier.Factory")
  local list=Factory.lend(challenge.cart,mons,challenge:mons())
  for _,mon in ipairs(list) do
    mon.ball,mon.metLocation,mon.metLevel=4,(Maps.all or Maps)[HALL].section,mon.level
    mon.metDate=os.date("%Y-%m-%d")
  end
  return list
end

-- What was picked is in result when it is over, counted from 0.
function Rental.new(app,challenge,trading)
  local self=setmetatable({app=app,game=app.game,audio=app.game.audio,cart=app.cart,p=app.p,trade=trading,
    party=records(challenge,challenge.party),others=trading and records(challenge,challenge.foes),
    main="lower",light={main=-16,sub=-16},time=0,keys={},picked={},pics={},slots={},labels={},at0=0,
    belt=0,shade=5,turn=8,text=Dialogue.new(app.cart),frames=Look.frames(app.cart)},Rental)
  self.grid=trading and grids.give or grids.rent
  put(self)
  self.flow=coroutine.create(function()
    arrive(self)
    local result=(trading and trade or rent)(self)
    fade(self,true,1)
    self.result,self.over=result,true
  end)
  return self
end

local names={a="z",b="x",start="escape"}
local function hand(self,keys)
  for key,value in pairs(keys) do
    if key=="touch" then self.summary:mousepressed(value[1]*2,value[2]*2,1) else self.summary:keypressed(names[key] or key) end
  end
  self.summary:update(1/30)
end

function Rental:frame(keys)
  self.time=self.time+1
  for _,pic in pairs(self.pics) do
    if pic.whiter then pic.fade=math.min(16,(pic.fade or 0)+1)
    elseif pic.fade then pic.fade=pic.fade>0.5 and pic.fade-0.5 or nil end
  end
  if self.summary then hand(self,keys)
  elseif self.other and next(keys) then
    self.other=nil
    if keys.touch or keys.select then keys={} end
  elseif keys.select and not self.game.dualScreen then self.other=true end
  self.keys=keys
  local ok,problem=coroutine.resume(self.flow)
  if not ok then error(debug.traceback(self.flow,problem),0) end
  return self.over
end

local function page(self,which)
  local kit=self.summary:kit()
  love.graphics.setColor(1,1,1)
  require("src.core.game4.summary.Page")[which](self.summary,kit)
  self.summary:shade()
end
function Rental:draw(g)
  if self.summary then return page(self,"upper") end
  self.look=self.look or Look.new(self.cart)
  self.look:upper(g,self)
end
function Rental:lower(g)
  local single=not self.game.dualScreen
  if self.summary then return page(self,single and self.summary.view==1 and "upper" or "lower") end
  if single and self.other then return self:draw(g) end
  self.look=self.look or Look.new(self.cart)
  self.look:lower(g,self)
end

return Rental
