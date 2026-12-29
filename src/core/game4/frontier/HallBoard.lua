-- Where the type of the next opponent is chosen in the Battle Hall
-- (battle_hall_app.c, _sprites.c and _windows.c). The board is on the touch
-- screen: 17 types with their ranks, "???" for the Hall Matron, and a button
-- for the player's own Pokémon. It runs as a child of the Frontier's screen, a
-- step per frame. Where there is one screen SELECT shows the other one until
-- something else is pressed.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Fight = require("src.core.game4.frontier.Fight")
local Menus = require("src.core.game4.frontier.Menus")
local Page = require("src.core.game4.frontier.Page")
local Room = require("src.core.game4.frontier.Room")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Board = {}
Board.__index = Board
local floor = math.floor
local rooms, props, fonts, touch = "a/1/8/3", "a/1/8/4", "a/0/1/6", "a/1/5/2"
local decide, refused, accepted, answer = 1501, 1523, 1571, 1508
local TEXTS, TYPES, SPECIES = 441, 735, 237
local MATRON, EMPTY, UNKNOWN, MOST, DIM = 19, 254, 9, 10, 8

-- challenge is one of Hall.lua's.
function Board.new(app,challenge)
  local self=setmetatable({game=app.game,audio=app.game.audio,cart=app.cart,p=app.p,ranks=challenge.ranks,
    cursor=challenge.cell,before=0,brain=challenge:matron()>0,party={},kinds={},looks={},dim=0,time=0,since=0,seq=1,
    main="lower",light={main=-16,sub=-16},keys={},text=Dialogue.new(app.cart)},Board)
  for i=1,#challenge.slots do self.party[i]=Fight.copy(challenge:mon(i)) end
  local cells=Binary.reader(app.cart:table("hall.cells"))
  for i=0,19 do self.kinds[i]=cells.u8(i) end
  self:shut()
  self.flow=coroutine.create(function() self:run() end)
  return self
end

function Board:wait(frames) for _=1,frames or 1 do coroutine.yield() end end
local function effect(self,id) Sound.effect(self,id) end

local function fade(self,out,wait)
  for step=1,6 do
    self:wait(wait)
    local level=-floor((out and step or 6-step)*16/6)
    self.light.main,self.light.sub=level,level
  end
end

-- What can't be chosen is gray: whatever has the highest rank and the ???, or
-- everything else once Argenta has spoken.
function Board:shut()
  for i=0,16 do if self.met or self.ranks[i]>=MOST then self.looks[i]="off" end end
  if not self.met then self.looks[MATRON]="off" end
end

-- ------- input

local function show(self)
  local seq=self.kinds[self.cursor]==EMPTY and 2 or 1
  if seq~=self.seq then self.seq,self.since=seq,self.time end
end

-- BattleHallApp_HandleDpad. The button counts as two cells, and leads back up
-- to the side one came from.
local above={[16]=13,[MATRON]=14,[14]=14,[2]=14}
local function steer(self,way)
  local at,button=self.cursor,self.kinds[self.cursor]==EMPTY
  if not button then self.before=at end
  if way=="left" then self.cursor=at%4==0 and at+3 or button and 16 or at-1
  elseif way=="right" then self.cursor=at%4==3 and at-3 or button and MATRON or at+1
  elseif way=="up" then self.cursor=at<4 and at+16 or button and (above[self.before] or 13) or at-4
  else self.cursor=at>=16 and at-16 or at+4 end
  effect(self,Sound.select)
end

-- Waits a frame. True once a cell was chosen.
local function input(self)
  self:wait()
  local keys=self.keys
  for _,way in ipairs({"left","right","up","down"}) do if keys[way] then steer(self,way) end end
  show(self)
  if keys.a then return true end
  if not keys.touch then return end
  local x,y=keys.touch[1]-1,keys.touch[2]-3
  if x<0 or y<0 or x>=256 or y>=180 then return end
  self.cursor=floor(x/64)+4*floor(y/36)
  show(self)
  return true
end

-- YesNoPrompt_HandleInput. The answer blinks.
local function ask(self)
  local prompt={no=false,lit=true}
  self.prompt=prompt
  local yes
  repeat
    self:wait()
    local keys=self.keys
    local x,y=unpack(keys.touch or {})
    if x and x>=192 and x<240 and y>=80 and y<144 then yes=y<112
    elseif keys.a then yes=not prompt.no
    elseif keys.b then yes=false
    elseif keys.up or keys.down then
      prompt.no=not prompt.no
      effect(self,Sound.select)
    end
  until yes~=nil
  effect(self,answer)
  prompt.no=not yes
  for i=0,8 do
    self:wait()
    prompt.lit=floor(i/2)%2==0
  end
  self.prompt=nil
  return yes
end

-- ------- what happens

-- PokemonSummary with all of its pages. The moves stay in their order.
local function summary(self)
  effect(self,decide)
  fade(self,true,1)
  self:wait()
  local screen=require("src.core.game4.Summary").new(self.cart,self.p,self.party,1,function() end,{still=true})
  screen.game,screen.audio=self.game,self.audio
  self.summary=screen
  self.light.main,self.light.sub=0,0
  repeat self:wait() until screen.closed
  self.summary=nil
  self.light.main,self.light.sub=-16,-16
  self.looks={}
  self:shut()
end

local function brighten(self)
  repeat
    self:wait()
    self.dim=self.dim-1
  until self.dim==0
  self.message,self.looks[self.cursor]=nil,"on"
  show(self)
end

-- The Hall Matron has something to say before she takes the place of whoever
-- would have come.
local function interrupt(self)
  local settings=self.p.settings or {}
  self:wait()
  self.message=nil
  self.words=Menus.message({audio=self.audio,font=self.game.hud and self.game.hud.font},
    self.text:message(TEXTS,32,{},true),{speed=settings[1],frame=settings[6] or 0})
  repeat
    self:wait()
    self.words:update(self.keys)
  until self.words.done
  self.words,self.met,self.looks[MATRON]=nil,true,"on"
  self:shut()
  self.chosen,self.cursor=self.cursor,MATRON
  show(self)
end

-- True if the player wants to fight that type.
local function confirm(self)
  effect(self,decide)
  self.looks[self.cursor]="chosen"
  for _=1,DIM do
    self:wait()
    self.dim=self.dim+1
  end
  local rank=math.min(MOST,(self.ranks[math.min(17,self.cursor)] or 0)+1)
  self.message=self.text:message(TEXTS,self.met and 31 or 24,
    {self.text:message(TYPES,self.kinds[self.cursor]) or "",tostring(rank)},true)
  self.seq,self.since=0,self.time
  if ask(self) then
    if not self.brain or self.met then return true end
    interrupt(self)
  end
  brighten(self)
end

function Board:run()
  self:wait(3)
  fade(self,false,3)
  while true do
    self.ready=true
    repeat until input(self)
    self.ready=false
    local kind=self.kinds[self.cursor]
    if kind==EMPTY then
      summary(self)
      fade(self,false,3)
    elseif (self.met and kind~=UNKNOWN) or not self.met and (kind==UNKNOWN or self.ranks[self.cursor]>=MOST) then
      effect(self,refused)
    elseif confirm(self) then break end
  end
  if self.audio and self.audio.stopEffect then self.audio:stopEffect(Sound.select) end
  effect(self,accepted)
  self:wait(11)
  self.message=nil
  fade(self,true,1)
  self.result,self.over=self.chosen or self.cursor,true
end

-- ------- a child of the Frontier's screen

local names={a="z",b="x",start="escape"}
local function hand(self,keys)
  for key,value in pairs(keys) do
    if key=="touch" then self.summary:mousepressed(value[1]*2,value[2]*2,1) else self.summary:keypressed(names[key] or key) end
  end
  self.summary:update(1/30)
end

function Board:frame(keys)
  self.time=self.time+1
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

-- ------- drawing

local function load(self)
  local cart,ui=self.cart,Widgets.new(self.cart)
  self.ui,self.grids,self.buttons=ui,{},{}
  self.ink,self.page=Widgets.colors(cart,fonts,7),Widgets.colors(cart,fonts,8)
  self.small=require("src.core.game4.Font").new(cart,1)
  self.sprites=Page.sprites(cart,props,0x0C,0x0E,0x0D,0x36)
  self.frame3=Art.tiles(cart,rooms,0x85,0xC0,3,3)
  self.edges={}
  for i=0,8 do self.edges[i]=love.graphics.newQuad(i%3*8,floor(i/3)*8,8,8,24,24) end
  -- MessagePrinter_New(15,14,0)
  local pal=Art.member(cart,fonts,7)
  ui.numbers=Art.tiles(cart,fonts,5,pal:sub(1,42)..pal:sub(71,72)..pal:sub(69,70)..pal:sub(47),23,1)
end

-- BattleHallApp_SetCellPalette: rows and heights of the cells and of the
-- stripe at their left.
local rows={{0,5,2,2},{5,4,6,3},{9,5,11,2},{14,4,15,3},{18,5,20,2}}
local palettes={on=0,off=3,chosen=5}
local function grid(self)
  local key,patches={},{}
  for i=0,19 do
    local look=self.looks[i]
    key[#key+1]=look or ""
    if look then
      local row,x=rows[floor(i/4)+1],i%4*8
      patches[#patches+1]={x,row[1],8,row[2],palettes[look]}
      if look=="on" then patches[#patches+1]={x,row[3],1,row[4],i<9 and 1 or 2} end
    end
  end
  key=table.concat(key,",")
  self.grids[key]=self.grids[key] or Page.view(self.cart,rooms,0x17,0x18,0x99,0,0,patches,{opaque=true})
  return self.grids[key]
end

local function inks(colors) return {color=colors[1],shadow=colors[2]} end
local function answers(self,g)
  for i=0,1 do
    local id=2+2*i+((self.prompt.lit and (i==1)==self.prompt.no) and 1 or 0)
    self.buttons[id]=self.buttons[id] or Art.screen(self.cart,touch,1,id,0,{bank=-i})
    g.draw(self.buttons[id],192,80+32*i)
  end
end

function Board:lower(g)
  local single=not self.game.dualScreen
  if self.summary then return self:leaf(single and self.summary.view==1 and "upper" or "lower") end
  if single and self.other then return self:draw(g) end
  if not self.ui then load(self) end
  local ui,shade=self.ui,1-self.dim/16
  g.setColor(1,1,1)
  g.draw(grid(self),0,0)
  for i=0,19 do
    local kind=self.kinds[i]
    if kind~=EMPTY then
      local x,y=8+i%4*64,floor(i/4)*36
      ui.normal:draw(self.text:message(TYPES,kind),x+1,y+16,inks(self.ink))
      g.setColor(1,1,1)
      if kind~=UNKNOWN then ui:number(math.min(MOST,self.ranks[i]+1),x+18,y+4) end
    end
  end
  g.setColor(0,0,0,self.dim/16)
  g.rectangle("fill",0,0,256,192)
  -- The pictures get darker with the board and lie under what is said.
  g.setColor(shade,shade,shade)
  local talking,button=self.message or self.words,self.kinds[self.cursor]==EMPTY
  if not talking then ui:icon(self.party[1],144,144,self.time/16) end
  self.sprites.draw(self.seq,(self.time-self.since)/2,button and 128 or self.cursor%4*64+32,
    button and 168 or floor(self.cursor/4)*36+16)
  g.setColor(1,1,1)
  if self.words then self.words:draw(self.game.hud)
  elseif self.message then
    ui:partyMessage(nil,self.p.settings and self.p.settings[6] or 0,27,4)
    self.small:draw(self.message,17,153,inks(self.page))
  else ui.normal:draw(self.text:message(SPECIES,self.party[1].species),80,160,inks(self.ink)) end
  g.setColor(1,1,1)
  if self.prompt then answers(self,g) end
end

function Board:draw(g)
  if self.summary then return self:leaf("upper") end
  if not self.ui then load(self) end
  Room.lower(self.cart,g)
  g.setColor(self.ink[15])
  g.rectangle("fill",16,152,216,32)
  g.setColor(1,1,1)
  for y=0,5 do
    for x=0,28 do
      local tile=(y==0 and 0 or y==5 and 6 or 3)+(x==0 and 0 or x==28 and 2 or 1)
      if tile~=4 then g.draw(self.frame3,self.edges[tile],8+x*8,144+y*8) end
    end
  end
  self.ui.normal:draw(table.concat(self.ui.normal:wrap(self.text:message(TEXTS,37,nil,true),216),"\n"),16,152,inks(self.ink))
  g.setColor(1,1,1)
end

-- One of the summary's two screens.
function Board:leaf(which)
  local kit=self.summary:kit()
  love.graphics.setColor(1,1,1)
  require("src.core.game4.summary.Page")[which](self.summary,kit)
  self.summary:shade()
end

return Board
