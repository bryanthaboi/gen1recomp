-- The Pokégear's Radio Card: the dial, which station answers where, and the
-- shows (application/pokegear/radio). Everything heard or read comes from the
-- player's own ROM. While a station is on, audio.radio holds the song it plays:
-- it goes on in the field, and scripts ask for it (779 in ops/KantoRadio.lua).
local Wild = require("src.core.game4.battle.Wild")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Input = require("src.core.Input")
local GearSettings = require("src.core.game4.GearSettings")
local Maps = require("src.core.game4.Maps")
local Preferences = require("src.core.game4.Preferences")
local Profile = require("src.core.game4.Profile")
local Sound = require("src.core.game4.field.Sound")
local Swarm = require("src.core.game4.field.Swarm")
local Widgets = require("src.core.game4.battle.Widgets")
local Radio = {}
Radio.__index = Radio
local path = "a/1/4/7"

-- The dial in screen pixels: its middle and size, and the stations with the
-- radius that still catches them. Within 4 pixels there is no static. A station
-- with several shows changes them by the hour.
local middle = {128,92,52}
local johto = {
  {112,76,16,{"music"}}, {152,76,20,{"talk"}},
  {96,108,16,{"profiles","town"}}, {136,116,20,{"party","drama","password"}},
}
-- Kanto has the first three, and with the EXPN Card all of them and the Poké
-- Flute at the top of the dial. No button leads there.
local kanto = {johto[1],johto[2],johto[3]}
local expanded = {johto[1],johto[2],johto[3],johto[4],{128,48,8,{"flute"}}}
local buttons = {{16,48},{208,48},{16,112},{208,112}}

local function set(...)
  local out = {}
  for _,id in ipairs({...}) do out[id] = true end
  return out
end
local alph = set(315,323,490,491,492)
local mahogany = set(87,133,140,396,397,246,368,116,247,248,249,45,142,245,88,294,295)
-- FLAG_RESTORED_POWER and FLAG_GOT_EXPN_CARD.
local power,expn = 0x118,0x11F

local function flag(p,id) return p.flags ~= nil and p.flags[tostring(id)] == true end

local function stations(p)
  local here = Maps.all[p.map]
  if not (here and here.radio) then return {} end
  if alph[p.map] then return {{128,92,16,{"unown"}}} end
  -- Lavender's Radio Tower is off the air until the Power Plant runs again.
  if here.kanto then return flag(p,power) and (flag(p,expn) and expanded or kanto) or {} end
  if mahogany[p.map] and not flag(p,0xCA) then return {{128,92,52,{"signal"},38}} end
  local takeover = p.vars and p.vars[tostring(0x4077)] or 0
  if takeover >= 2 and takeover <= 4 then return {{128,92,52,{"rocket"},38}} end
  return johto
end

-- What can be heard here, as {id, name, show}. A station with several shows
-- keeps the name of its first as its ID.
function Radio.heard(p,text,playing)
  local list,found = {},false
  for i,s in ipairs(stations(p)) do
    local show = s[4][os.date("*t").hour%#s[4]+1]
    local x,y = p.radioX or -1,p.radioY or -1
    local on = playing and not found and (x-s[1])^2+(y-s[2])^2 <= s[3]*s[3]
    found = found or on
    list[i] = {id=s[4][1],name=text:message(Radio.shows[show].bank,0),show=show,playing=on and true or false}
  end
  return list
end

local function within(x,y,spot,r)
  return (x-spot[1])^2 + (y-spot[2])^2 <= r*r
end

-- Shows run as coroutines, one resume per tick.
local function wait(ticks) for _=1,ticks do coroutine.yield() end end

-- RadioShow_DelayAndScrollLine: what comes next is printed with the last step.
local function scroll(self)
  wait(46)
  for i=1,8 do wait(1); self.scroll = 2*i end
  self.lines, self.scroll = {self.lines[2]}, 0
end

-- String_RadioAddStatic: with a weak signal most letters are dots.
local function received(self,line)
  if self.signal == 2 then return line end
  return (line:gsub("[%z\1-\127\194-\244][\128-\191]*",function(ch)
    if ch == " " or math.random(0,100) >= 70 then return end
    local w = self.font:width(ch)
    return w >= 6 and "…" or w >= 4 and "‥" or w >= 2 and "․" or nil
  end))
end

-- One message. Its lines come in at the bottom, except the first of a show.
-- The last one scrolls on, unless it stays for what follows.
local function say(self,index,vars,stay)
  local count = 0
  for line in (self.text:message(self.bank,index,vars,true).."\n"):gmatch("(.-)[\n\r\f]") do
    count = count+1
    if count > 1 then
      if self.second then scroll(self); wait(1) else wait(47) end
      self.second = true
    end
    self.lines[self.second and 2 or 1] = received(self,line)
  end
  if count == 1 then wait(46); return end
  if not stay then scroll(self) end
  wait(1)
end

local function music(self,name,...)
  local audio = self.gear.audio
  if audio and audio[name] then return audio[name](audio,...) end
end

local function song(self,id)
  music(self,"play",id,true)
  if self.gear.audio then self.gear.audio.radio = id end
end

local function silence(self)
  music(self,"stopMusic")
  if self.gear.audio then self.gear.audio.radio = nil end
end

-- A random episode other than the last one of the same show.
local function episode(self,n)
  local i = math.random(0,n-1)
  if i == self.last then i = (i+1)%n end
  self.last = i
  return i
end

local function open(count,available)
  local list = {}
  for i=0,count-1 do if available(i) then list[#list+1] = i end end
  return list
end

local function three(self,list)
  for i=1,3 do
    if i > 1 then wait(1) end
    say(self,4+table.remove(list,math.random(#list)))
  end
end

-- FLAG_SYS_FLYPOINT_*, set by the first visit to a town.
local vermilion,goldenrod,ecruteak,olivine,cianwood = 0x9B5,0x9BF,0x9C0,0x9C1,0x9C2
local seen = {[7]=goldenrod,[8]=0x9C3,[9]=0x9C5}
local clear = 0x964 -- FLAG_GAME_CLEAR

-- Professor Oak picks from every map of the region with wild Pokémon, but for
-- some special ones: the name of the place and the bank of its Pokémon.
-- Routes 47 and 48 wait for the way to the Safari Zone.
local cliffs = set(151,152)
local function areas(self)
  local p,left,list = self.player,{},{}
  local r = Binary.reader(self.cart:table("radio.landmarks"))
  for at=0,r.size-2,2 do left[r.u16(at)] = true end
  local region = Maps.all[p.map].kanto and true or false
  for id,row in pairs(Maps.all) do
    if row.land and (row.kanto and true or false) == region and not left[id]
        and (not cliffs[id] or flag(p,0x9C9)) then
      list[#list+1] = {row.section,row.land}
    end
  end
  return list
end
-- Each way to meet Pokémon there: the first species, the bytes to the next
-- one and how many. Grass holds morning, day and night.
local methods = {{20,2,36},{102,4,5},{122,4,2},{130,4,5},{150,4,5},{170,4,5}}

local function wildSpecies(self,bank)
  local r = Wild.table(self.cart, bank)
  local all,fresh,known,caught = {},{},{},self.player.caught or {}
  local function add(at)
    local id = r.u16(at)
    if id == 0 or id > 493 or known[id] then return end
    known[id], all[#all+1] = true, id
    if not caught[tostring(id)] then fresh[#fresh+1] = id end
  end
  for i,m in ipairs(methods) do
    if r.u8(i-1) > 0 then for k=0,m[3]-1 do add(m[1]+k*m[2]) end end
  end
  add(192)
  if #fresh == 0 or #fresh == 1 and math.random(0,999) < 500 then fresh = all end
  return fresh[math.random(#fresh)]
end

-- The songs of the Game Boy games, SEQ_GS_P_*, for owners of the GB Sounds.
local gameBoy = {1218,1220,1228,1229,1306,1317,1318,1319,1320,1321,1322,1323,1324,1325,1326,1327,1332,
  1316,1310,1315,1312,1311,1314,1222,1279}
local march,lullaby,hoenn,sinnoh = 1100,1099,1169,1170

-- Pokémon Music's song and message on a day from 0, Sunday. Hoenn and Sinnoh
-- need the National Dex.
local function tune(p,day)
  if day == 0 then
    if (p.inventory or {})["502"] ~= nil then return gameBoy[math.random(#gameBoy)],3 end
    return march,12
  elseif day == 3 and p.nationalDex then return hoenn,10
  elseif day == 4 and p.nationalDex then return sinnoh,11 end
  return (day == 2 or day == 4 or day == 6) and lullaby or march,3+day
end

-- Message bank and song. The body runs between the opening and the closing.
local shows = {
  talk={bank=414,song=1103,body=function(self)
    local list = areas(self)
    local step,a,b = 2*math.random(3),math.random(0,12),math.random(0,12)
    if Swarm.active(self.player) then
      local map,_,species = Swarm.today(self.cart,self.player)
      say(self,32,{self.text:message(279,Maps.all[map].section),self.text:message(237,species)})
    else wait(1) end
    for i=1,5 do
      if i > 1 then wait(1) end
      local pick = list[math.random(#list)]
      for j=#list,1,-1 do if list[j][1] == pick[1] then table.remove(list,j) end end
      local vars = {self.text:message(279,pick[1]),self.text:message(237,wildSpecies(self,pick[2]))}
      say(self,4,vars)
      vars[3],vars[4] = self.text:message(414,6+a,nil,true),self.text:message(414,19+b,nil,true)
      say(self,5,vars)
      a,b = (a+step)%13,(b+step)%13
    end
  end},
  profiles={bank=420,song=1171,body=function(self) three(self,open(16,function() return true end)) end},
  town={bank=415,song=1172,body=function(self)
    three(self,open(20,function(i) return i < 7 or flag(self.player,seen[i] or vermilion) end))
  end},
  party={bank=419,song=1173,body=function(self)
    local p = self.player
    local n = p.badges or 0
    local list = open(13,function(i)
      if i < 2 then return true
      elseif i == 2 then return flag(p,0x7B)
      elseif i == 3 then return Profile.hasBadge(p,2)
      elseif i == 4 then return flag(p,0xC6)
      elseif i < 7 then return n >= i+3
      elseif i < 10 then return flag(p,vermilion) end
      return n >= 16
    end)
    say(self,4+list[episode(self,#list)+1])
  end},
  drama={bank=413,song=1173,body=function(self) say(self,4+episode(self,22)) end},
  password={bank=411,song=1104,body=function(self)
    local p = self.player
    if (p.inventory or {})["472"] == nil then return say(self,5) end -- without the Blue Card
    p.flags[tostring(0xAB6)] = true
    say(self,4,{self.text:message(66,40+(p.vars[tostring(0x4033)] or 0)%30)})
  end},
  music={bank=416,forever=function(self)
    -- One tune a day.
    local date = os.date("*t")
    local id,message = tune(self.player,date.wday-1)
    song(self,id)
    say(self,2)
    repeat wait(1); say(self,message) until os.date("*t").yday ~= date.yday
    self.idle = true
    silence(self)
    scroll(self)
  end},
  flute={bank=417,song=1102,bare=true,forever=function() while true do wait(1) end end},
  rocket={bank=418,song=1182,forever=function(self) while true do say(self,2); wait(1) end end},
  unown={bank=410,song=1101,bare=true,forever=function() while true do wait(1) end end},
  signal={bank=409,song=1093,bare=true,forever=function() while true do wait(1) end end},
}

Radio.shows = shows

-- What the commercials wait for (COMM_UNLOCK_*). The Pokédex comes long before
-- the radio.
local waits = {[2]=ecruteak,[3]=cianwood,[4]=olivine,[5]=clear,[6]=vermilion,[7]=power}

-- Their table has three bytes each: what it waits for, 1 for Johto and 2 for
-- Kanto, and the station or 255.
local function advert(self)
  local rows,index = self.cart:table("radio.adverts"),nil
  for i,s in ipairs(self.stations) do if s == self.station then index = i-1 end end
  local region = Maps.all[self.player.map].kanto and 2 or 1
  local spots = open(#rows/3,function(i)
    local need,where,station = rows:byte(3*i+1,3*i+3)
    return (not waits[need] or flag(self.player,waits[need])) and (station == 255 or station == index)
      and (where == 3 or where == region)
  end)
  return 2+spots[math.random(#spots)]
end

local function start(self,name,show)
  self.bank,self.lines,self.scroll,self.second = show.bank,{},0,false
  self.title = self.text:message(show.bank,0)
  self.host = not show.bare and self.text:message(show.bank,1) or nil
  self.show = name
end

-- A show ends with its lines scrolling off and a short silence.
local function finish(self)
  wait(1)
  for i=1,17 do wait(1); self.scroll = 2*i end
  self.lines,self.scroll = {},0
  wait(16)
end

-- SEQ_GS_RADIO_JINGLE. Without sound it takes as long as with it.
local jingle,length = 1098,228
local function playJingle(self)
  song(self,jingle)
  local audio = self.gear.audio
  local heard,ends = audio and audio.song,self.beat+length
  say(self,3,nil,true)
  repeat wait(1) until heard and not audio.song or not heard and self.beat >= ends
end

local function broadcast(self)
  while true do
    local list = self.station[4]
    local name = list[os.date("*t").hour%#list+1]
    local show = shows[name]
    if name ~= self.lastShow then self.last,self.lastShow = 0,name end
    self.idle = false
    local first = not self.show
    start(self,name,show)
    if show.song then song(self,show.song) end
    -- After another one a show's title stands there first.
    if not first and not show.bare then wait(1) end
    if show.forever then show.forever(self); finish(self)
    else
      say(self,2)
      show.body(self)
      scroll(self)
      -- From the jingle to the end of the commercials the station is idle.
      self.idle = true
      playJingle(self)
      finish(self)
      start(self,"commercials",{bank=412,bare=true})
      wait(1)
      say(self,advert(self),nil,true)
      wait(46)
      finish(self)
    end
  end
end

local function advance(self)
  self.beat = self.beat+1
  local ok,err = coroutine.resume(self.thread,self)
  if not ok then error(debug.traceback(self.thread,err),0) end
end

-- Radio_CoordsToStation. Only another station starts a show from the top.
local function listen(self)
  local station,signal = nil,0
  for _,s in ipairs(self.stations) do
    if within(self.x,self.y,s,s[3]) then
      station,signal = s,within(self.x,self.y,s,s[5] or 4) and 2 or 1
      break
    end
  end
  self.signal = signal
  self.player.radioX,self.player.radioY = self.x,self.y
  if station == self.station then return end
  self.station,self.lines,self.scroll,self.title,self.host,self.show = station,{},0,nil,nil,nil
  self.thread = station and coroutine.create(broadcast) or nil
  if station then advance(self) else silence(self) end
end

-- nil without the card, or with an import from before the radio's archive.
function Radio.new(gear)
  local p = gear.player
  if not p.radioCard or not pcall(gear.cart.member,gear.cart,path,0) then return end
  local x,y = p.radioX,p.radioY
  if type(x) ~= "number" or type(y) ~= "number" or not within(x,y,middle,middle[3]) then x,y = 128,128 end
  return setmetatable({gear=gear,cart=gear.cart,player=p,text=gear.text,font=gear.font,
    x=x,y=y,button=4,lines={},scroll=0,signal=0,ticks=0,time=0,beat=0},Radio)
end

function Radio:enter()
  self.stations = stations(self.player)
  -- The card remembers nothing of the last time but the needle.
  self.last,self.lastShow,self.idle,self.button,self.lit = nil,nil,false,4,nil
  silence(self)
  self.active = true
end
-- Radio_Start, once the card is in view.
function Radio:start() listen(self) end

-- A tuned station stays on when the Pokégear closes, until something else
-- plays. Without one the map's own music returns.
function Radio:leave()
  if not self.active then return end
  local game = self.gear.game
  if game and (not self.station or self.idle) then
    if self.gear.audio then self.gear.audio.radio = nil end
    music(self,"play",self.player.map)
    if game.world then Sound.ambient(game) end
  end
  self.active,self.station,self.thread,self.drag = false,nil,nil,nil
end

-- The needle straight to a station, or the radio off without one.
function Radio:tune(id)
  self:enter()
  for _,s in ipairs(id and self.stations or {}) do
    if s[4][1] == id then
      self.x,self.y = s[1],s[2]
      listen(self)
      break
    end
  end
  self:leave()
end

local function snap(self,button)
  self.button,self.lit = button,button
  self.x,self.y = johto[button][1],johto[button][2]
  Sound.effect(self.gear,2367)
  listen(self)
end

function Radio:confirm() snap(self,self.button%4+1) end

local function place(self,x,y)
  if not within(x,y,middle,middle[3]) then return end
  self.x,self.y,self.lit = x,y,nil
  listen(self)
end

function Radio:pointer(x,y)
  for i,b in ipairs(buttons) do
    if x >= b[1] and x < b[1]+32 and y >= b[2] and y < b[2]+28 then return snap(self,i) end
  end
  if within(x,y,{self.x,self.y},8) then
    self.drag = true
    place(self,math.floor(x),math.floor(y))
  end
end

local function move(self)
  local mouse = love and love.mouse
  if self.drag then
    self.drag = mouse ~= nil and mouse.isDown(1)
    if not self.drag then return end
    local x,y = mouse.getPosition()
    x,y = Preferences.touch(x,y,self.gear.game and self.gear.game.dualScreen)
    if x then place(self,math.floor(x/2),math.floor(y/2)) end
    return
  end
  if not self.gear.tuning or self.gear.change then return end
  local function held(back,ahead)
    return Input:isDown(ahead) and 2 or Input:isDown(back) and -2 or 0
  end
  local dx,dy = held("left","right"),held("up","down")
  if dx == 0 and dy == 0 then return end
  local x,y = self.x,self.y
  if within(x+dx,y,middle,middle[3]) then x = x+dx end
  if within(x,y+dy,middle,middle[3]) then y = y+dy end
  place(self,x,y)
end

function Radio:update(dt)
  self.time,self.ticks = self.time+dt,self.ticks+dt*30 -- src/main.c:95
  while self.ticks >= 1-1e-6 do
    self.ticks = self.ticks-1
    move(self)
    if self.thread then advance(self) end
  end
end

local function load(self)
  local cart,skin = self.cart,GearSettings.skin(self.player)
  local quad = love.graphics.newQuad
  self.panel = Art.screen(cart,path,34+skin,40+skin,4+skin)
  self.screen = Art.screen(cart,path,16+skin,28+skin,10+skin)
  self.parts = Art.screen(cart,path,16+skin,22+skin,10+skin,{height=304})
  self.face,self.bright = quad(0,0,256,192,256,304),quad(32,192,32,32,256,304)
  self.box,self.caption = quad(0,112,256,80,256,192),quad(0,144,256,48,256,192)
  -- src/application/pokegear/radio/radio_show.c:235
  local function ink(id,align)
    local colors = Widgets.colors(cart,path,id)
    return {color=colors[1],shadow=colors[2],align=align}
  end
  self.titleInk,self.ink,self.hostInk = ink(10+skin),ink(4+skin),ink(10+skin,"right")
  self.dial = {}
  for i=0,4 do self.dial[i] = Art.cell(cart,path,1,2,i,0) end
end

-- The two lines of the show at their place in the panel.
local function script(self)
  local g = love.graphics
  g.push("all")
  local ax,ay = g.transformPoint(16,152)
  local bx,by = g.transformPoint(240,184)
  g.intersectScissor(ax,ay,bx-ax,by-ay)
  for i=1,2 do
    local line,y = self.lines[i],136+16*i-self.scroll
    if line and y > 136 then self.font:draw(line,16,y,self.ink) end
  end
  g.pop()
end

-- The upper screen's panel, over the clock.
function Radio:drawPanel()
  if not self.dial then load(self) end
  local g = love.graphics
  g.setColor(1,1,1,1)
  g.draw(self.panel,self.box,0,112)
  script(self)
  if self.host then self.font:draw(self.host,32,128,self.ink) end
end

-- With one screen the bar on top also names the host, and the show takes the
-- place of the card row while the dial is in use.
function Radio:draw(single)
  if not self.dial then load(self) end
  local g = love.graphics
  g.setColor(1,1,1,1)
  g.draw(self.screen)
  g.draw(self.parts,self.face)
  for i,b in ipairs(buttons) do
    if self.lit == i then g.draw(self.parts,self.bright,b[1],b[2]) end
  end
  -- The rings widen from the needle after a pause at each start.
  local t = math.floor(self.time*60)%60
  self.dial[t < 36 and 0 or math.floor((t-36)/6)+1](self.x,self.y)
  if self.title then self.font:draw(self.title,single and self.host and 16 or 40,8,self.titleInk) end
  if not single then return end
  if self.host then self.font:draw(self.host,240,8,self.hostInk) end
  if not self.gear.tuning then return end
  g.setColor(0,0,0)
  g.rectangle("fill",0,144,256,48)
  g.setColor(1,1,1)
  g.draw(self.panel,self.caption,0,144)
  script(self)
end

return Radio
