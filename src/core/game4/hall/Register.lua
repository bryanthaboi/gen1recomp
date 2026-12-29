-- The Hall of Fame takes the party in, one Pokémon after the other
-- (register_hall_of_fame.c). The scene moves 60 times a second and hands its
-- cries, pictures and fades to a main loop that runs half as often. tick is
-- one sixtieth. Party.lua goes on from here. Only the upper screen is used.
local Art = require("src.core.game4.UiArt")
local Fade = require("src.core.game4.hall.Fade")
local Font = require("src.core.game4.Font")
local Loan = require("src.core.game4.field.Loan")
local Portrait = require("src.core.game4.battle.Portrait")
local Profile = require("src.core.game4.Profile")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Walker = require("src.core.game4.hall.Walker")
local Widgets = require("src.core.game4.battle.Widgets")
local Register = {}
Register.__index = Register

local path, bank, places = "a/1/0/1", 180, 279
Register.music = 1015 -- SEQ_GS_E_DENDOUIRI
local yield, floor = coroutine.yield, math.floor
local black, red = {fade=16,color=0}, {fade=16,color=31}
local nidoran = {[29]=true,[32]=true}
local sideways = {[98]=true,[99]=true} -- Krabby and Kingler
-- In drawing order: the lower one of two on the same layer comes later.
local order = {"walkerShadow","walker","backShadow","back","frontShadow","front"}

-- Where the Pokémon has come from. Everything here is from this cartridge, and
-- Mew and the like carry the mark of a special event.
local function origin(game,record)
  local p,text = game.player,game.dialogue
  local function at(id,place)
    -- Saves from before places were kept don't know where it was caught.
    if not place then return "" end
    return text:message(bank,id,text:message(places,place),true)
  end
  if record.fateful then return text:message(bank,13,nil,true) end
  for _,index in ipairs({6,7}) do -- Shuckie and Kenya
    local loan = Loan.record(game.cart,text,index)
    if record.species == loan.species and record.otId == loan.otId and record.pid == loan.pid then
      return at(15,record.metLocation)
    end
  end
  if not Profile.owns(p,record) then return text:message(bank,9,nil,true) end
  local place = record.metLocation or record.isStarter and 126
  if place and place >= 2000 then return text:message(bank,13,nil,true) end
  return at(record.eggLocation and 8 or 7,place)
end
Register.origin = origin

-- The party without its Eggs.
function Register.party(p)
  local party = {}
  for _,record in ipairs(p.party) do if not record.egg then party[#party+1] = record end end
  return party
end

local function hold(n) for _=1,n+1 do yield() end end

-- The main loop runs on even ticks.
local function main(self,updates)
  for _=1,updates or 1 do
    repeat yield() until self.time%2 == 0
  end
end

local function fade(self,out)
  main(self)
  self.fade = Fade.new(6,out)
  repeat main(self) until self.fade.done
end

local function move(at,x,y) at[1],at[2] = at[1]+x,at[2]+y end

local function reset(self,index)
  local game = self.game
  local cart,record = game.cart,self.party[index]
  local mon = {record=record,female=Walker.gender(cart,record) == 1,shiny=Shiny.of(game.player,record),
    frames={front=1,back=1},walk=sideways[record.species] and 2 or 0,walkFrom=self.time}
  mon.walker = self.walkers and self.walkers[index] or Walker.new(cart,game.player,record,path,{10,11},{13,14})
  self.mon,self.ink,self.shown = mon,{},{}
  local y = 152+Portrait.lift(cart,Portrait.of(record),true,mon.female)+8
  local off = mon.walker.large and -32 or -16
  self.back = y
  -- The lines stand on the other side of the Pokémon.
  self.column = (index%2 == 1 and 144 or 0)+2
  self.pri = {front=2,frontShadow=2,back=3,backShadow=3,walker=2,walkerShadow=2}
  self.scale = {front=1,frontShadow=1.5}
  -- They come in from the left and the right in turn.
  if index%2 == 1 then
    self.scroll = {{0,0},{0,0},{0,0},[0]={0,0}}
    self.at = {front={256,-40},frontShadow={296,-80},back={288,y},backShadow={296,y},
      walker={-82+off,-2+off},walkerShadow={-89+off,-3+off}}
  else
    self.scroll = {{0,256},{-184,0},{256,0},[0]={0,0}}
    self.at = {front={0,-40},frontShadow={-40,-80},back={-80,y},backShadow={-92,y},
      walker={338+off,-2+off},walkerShadow={345+off,-3+off}}
  end
  return off
end

-- One Pokémon. d is 1 where things go to the right and -1 where they go left.
local function show(self,index,off)
  local at,scroll = self.at,self.scroll
  local right = index%2 == 0
  local d = right and 1 or -1
  local function either(a,b) return right and b or a end
  for _=1,10 do
    move(scroll[1],7*d,0);move(scroll[2],-7*d,0)
    move(at.back,24*d,0);move(at.backShadow,25*d,0)
    yield()
  end
  scroll[1][1],scroll[2][1] = 72*d,either(72,-256)
  at.back,at.backShadow = {either(48,160),self.back},{either(46,158),self.back}
  yield()
  self.wish = "back"
  yield()
  hold(50)
  for _=1,6 do
    move(at.walker,-19*d,7);move(at.walkerShadow,-20*d,7)
    yield()
  end
  at.walker,at.walkerShadow = {either(32,224)+off,40+off},{either(31,225)+off,39+off}
  yield()
  self.mon.walk,self.mon.walkFrom = self.mon.walk == 2 and 3 or 1,self.time
  yield()
  hold(20)
  self.shown.title = true
  yield()
  hold(60)
  scroll[2] = {either(-16,272),256}
  self.pri.back,self.pri.backShadow = 2,2
  for _=1,8 do
    move(scroll[2],-16*d,-8)
    move(at.front,21*d,16);move(at.frontShadow,24*d,19)
    yield()
  end
  scroll[2],scroll[3][2] = {either(112,144),192},256
  at.front,at.frontShadow = {either(88,168),88},{either(104,152),72}
  yield()
  self.shown.name = true
  self.ink = {back=black,walker=black,backShadow=red,walkerShadow=red}
  yield()
  hold(40)
  self.shown.kind,self.wish = true,"front"
  yield()
  hold(20)
  self.shown.origin = true
  yield()
  hold(240)
  scroll[2] = {either(72,-256),0}
  for name in pairs(self.pri) do self.pri[name] = 3 end
  for _=1,10 do
    move(scroll[0],8*d,20);move(scroll[1],-7*d,0);move(scroll[2],7*d,0);move(scroll[3],-6*d,-3)
    move(at.back,-10*d,10);move(at.backShadow,-10*d,10)
    move(at.walker,6*d,-7);move(at.walkerShadow,6*d,-7)
    move(at.front,4*d,4);move(at.frontShadow,4*d,4)
    self.scale.front,self.scale.frontShadow = self.scale.front+.08,self.scale.frontShadow+.05
    yield()
  end
  self.scroll = {{0,scroll[1][2]},{either(0,-184),0},{either(60,196),226},[0]={80*d,-200}}
  self.at = {back={either(148,260),252},backShadow={either(64,192),192},
    walker={either(-28,164),-30},walkerShadow={either(-29,165),-31},
    front={either(48,208),128},frontShadow={either(64,192),112}}
  self.scale = {front=1.8,frontShadow=2}
  yield()
  hold(60)
end

local function scene(self)
  self.game.audio:play(Register.music,true)
  fade(self,false)
  for index=1,#self.party do
    main(self)
    local off = reset(self,index)
    main(self)
    show(self,index,off)
    main(self,2)
    self.mon = nil
  end
  fade(self,true)
end

function Register.new(game)
  return setmetatable({game=game,party=Register.party(game.player),time=0,scroll={{0,0},{0,0},{0,0},[0]={0,0}},
    shown={},fade=Fade.new(6),thread=coroutine.create(scene)},Register)
end

-- Task_RegisterHallOfFame_IndivMonAnimAndCry.
local function animate(self)
  local mon,game = self.mon,self.game
  if self.wish and mon then
    local back = self.wish == "back"
    local timing = Portrait.timing(game.cart,mon.record.species,back)
    mon.act,mon.actFrom,mon.cry = self.wish,self.time,self.time+floor(timing.cryDelay*60+.5)
    self.wish = nil
  end
  if not mon or not mon.act then return end
  if mon.cry and self.time >= mon.cry then
    mon.cry = nil
    Sound.cry(game,mon.record,nil,127)
  end
  mon.frames[mon.act] = Portrait.frame(game.cart,mon.record.species,mon.act == "back",(self.time-mon.actFrom)/60)
end

function Register:tick()
  if self.done then return end
  self.time = self.time+1
  if self.time%2 == 0 then
    self.fade:tick()
    animate(self)
  end
  local ok,why = coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,why),0) end
  self.done = coroutine.status(self.thread) == "dead"
end

function Register:action() end
function Register:pointer() end

-- ------- drawing

local function load(self)
  local cart = self.game.cart
  local ink = Widgets.colors(cart,"a/0/1/6",7)
  self.art = {font=Font.new(cart),ink={color=ink[15],shadow=ink[2]}}
  for i=1,3 do
    local layer = Art.screen(cart,path,3,i-1,4,{width=512,height=512,blocks=true})
    layer:setWrap("repeat","repeat")
    self.art[i] = layer
  end
  self.art.quad = love.graphics.newQuad(0,0,256,192,512,512)
end

local function layer(self,g,i)
  local s = self.scroll[i]
  self.art.quad:setViewport(s[1]%512,s[2]%512,256,192)
  g.draw(self.art[i],self.art.quad,0,0)
end

local function picture(self,g,name)
  local mon,at = self.mon,self.at[name]
  local shadow = name:match("^(.-)Shadow$")
  local ink = self.ink[name] or shadow and black
  local what = shadow or name
  if what == "walker" then
    return mon.walker:draw(mon.walk,floor((self.time-mon.walkFrom)/2),at[1],at[2],
      ink and (ink == red and {255,0,0} or {0,0,0}))
  end
  local look = {frame=mon.frames[what],fade=ink and 16 or 0,color=ink and ink.color or 0}
  local scale = self.scale[name] or 1
  g.draw(Portrait.get(self.game.cart,Portrait.of(mon.record),what == "back",look,mon.female,mon.shiny),
    at[1],at[2],0,scale,scale,40,40)
end

local function words(self,g)
  local game,mon,shown = self.game,self.mon,self.shown
  local font,ink,text = self.art.font,self.art.ink,game.dialogue
  local record = mon.record
  g.push()
  g.translate(-self.scroll[0][1],-self.scroll[0][2])
  if shown.title then
    font:draw(text:message(bank,0),128,0,{align="center",color=ink.color,shadow=ink.shadow})
  end
  local x,species = self.column,text:message(237,record.species)
  if shown.name then
    local nick = record.nickname
    font:draw(text:message(bank,4,nick and nick ~= "" and nick or species),x,24,ink)
  end
  if shown.kind then
    local gender = Walker.gender(game.cart,record)
    font:draw(text:message(bank,(nidoran[record.species] or gender == 2) and 3 or gender+1,species),x,48,ink)
    font:draw(text:message(bank,5,tostring(record.level)),x,64,ink)
  end
  if shown.origin then
    font:draw(text:message(bank,6,record.ot or game.player.name),x,96,ink)
    font:draw(origin(game,record),x,120,ink)
  end
  g.pop()
end

function Register:draw()
  local g = love.graphics
  if not self.art then load(self) end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  for pri=3,1,-1 do
    layer(self,g,pri)
    if self.mon then
      for _,name in ipairs(order) do
        if self.pri[name] == pri then picture(self,g,name) end
      end
    end
  end
  if self.mon then words(self,g) end
  self.fade:draw(g)
end

return Register
