-- Set HEARTGOLD_ROM, SOULSILVER_ROM or both to include the real title sequences.
local TitleArt = require("src.core.game4.TitleArt")
local Title = require("src.core.game4.Title")
local Intro = require("src.core.game4.field.Intro")
local Flight = require("src.core.game4.title.Flight")
local Input = require("src.core.Input")
Input.isDown = function() return false end

local Actors = require("src.core.game4.Actors")
local S = require("tests.harness").suite("HeartGold and SoulSilver title art")

local function word(n) return string.char(n % 256, math.floor(n / 256)) end
local function long(n) return word(n) .. word(0) end
local function zero(n) return string.rep("\0", n) end
local function nitro(file, block, data)
  return file .. word(0xfeff) .. word(0x100) .. long(#data + 24) .. word(16) .. word(1)
    .. block .. long(#data + 8) .. data
end

-- One blank tile and one two-pixel mark mirrored into each corner of a 2x2 map.
local tiles = nitro("RGCN", "RAHC", word(1) .. word(2) .. long(4) .. zero(8)
  .. long(128) .. long(24) .. zero(64) .. zero(17) .. string.char(1, 2) .. zero(45))
local palette = nitro("RLCN", "TTLP", long(4) .. zero(4) .. long(6) .. long(16)
  .. word(0x7fff) .. word(31) .. word(31 * 32))
local map = nitro("RCSN", "NRCS", word(16) .. word(16) .. long(1) .. long(8)
  .. word(1) .. word(0x401) .. word(0x801) .. word(0xc01))
local members = {[0] = map, [3] = tiles, [4] = palette, [34] = tiles, [35] = map}
local cart = {member = function(_, path, i)
  assert(path == "a/0/4/6")
  return assert(members[i])
end}

local original = love
local translation
love = {
  image = {newImageData = function(w, h, format, bytes)
    if bytes then assert(format == "rgba8" and #bytes == 4 * w * h) end
    return {width = w, height = h, bytes = bytes, release = function() end,
      setPixel = function(_, x, y) assert(x >= 0 and x < w and y >= 0 and y < h) end}
  end},
  graphics = {
    newImage = function(data)
      function data:setFilter(min, mag) self.filter = {min, mag} end
      function data:setWrap() end
      function data:getWidth() return self.width end
      return data
    end,
    newMesh = function(_,count)
      return {setTexture=function() end,setDrawRange=function() end,setVertices=function(_,v) assert(#v==count) end}
    end,
    newShader = function() return {send=function() end} end,
    setShader = function() end, setDepthMode = function() end, setMeshCullMode=function() end,
    setBlendMode = function() end,
    newQuad = function(...) return {...} end,
    push = function() end, pop = function() end, scale = function(s) assert(s > 0) end,
    translate = function(x,y) translation={x,y} end,
    rectangle = function() end, setColor = function() end, getColor = function() return 1,1,1,1 end,
    draw = function(image, x) assert(image and (x or image.setVertices)) end,
  },
}
-- Dressing up loads it with the title, before this stub was there.
package.loaded["src.core.game4.Hud"] = nil
local function pixel(image, x, y)
  local offset = (y * image.width + x) * 4
  return image.bytes:sub(offset + 1, offset + 4)
end
local red, green = string.char(255, 0, 0, 255), string.char(0, 255, 0, 255)
local logo, logoX, logoY = TitleArt.logo(cart)
S.same({logoX, logoY}, {1, 2}, "where the crop was")
S.same({logo.width, logo.height}, {14, 12}, "crop only blank borders")
S.same(logo.filter, {"nearest", "nearest"}, "preserve pixel edges")
S.eq(pixel(logo, 0, 0), red, "top left")
S.eq(pixel(logo, 12, 0), green, "horizontal flip")
S.eq(pixel(logo, 1, 11), green, "vertical flip")
S.eq(pixel(logo, 13, 11), red, "both axes flipped")
S.eq(pixel(logo, 4, 4):byte(4), 0, "transparent logo interior")
local bg = TitleArt.background(cart)
S.same({bg.width, bg.height}, {16, 16}, "full background")
S.eq(pixel(bg, 0, 0), string.rep(string.char(255), 4), "opaque background palette zero")
S.eq(pixel(bg, 1, 2), red, "background offset preserved")
members[0] = map:sub(1, -3) .. word(2)
S.raises(function() TitleArt.logo(cart) end, "Invalid title screen tile", "missing tile")
members[0] = map:sub(1, -2)
S.raises(function() TitleArt.logo(cart) end, "invalid Nitro header", "truncated map")

-- A fresh file skips Continue. Follow the optional guide prompts, then
S.same({Flight.glow(0),Flight.glow(61),Flight.glow(62),Flight.glow(122),Flight.glow(143),Flight.glow(144)},{0,61,60,0,0,0},
  "the title's glow fades in and out, and rests")
-- Oak's dialog, trainer choice, keyboard, confirmation and shrink sequence.
local effects,launcherReturns={},0
local game = {
  returnToLauncher = function() launcherReturns=launcherReturns+1 end,
  time = 0, audio = {play = function() end,cry = function(self,id) self.lastCry=id end,
    titleFade=function(self,volume) self.fade=volume end},
  effect = function(_,id) effects[id]=(effects[id] or 0)+1 end,
  dialogue = {message=function(_,bank,id,name,layout)
    return (name or tostring(id))..(layout and bank==219 and id~=37 and id~=40 and "\r" or "")
  end},
  hud = {font={wrap=function(_,line) return {line} end}},
  naming = function(self,kind,actor,accept)
    self.named = actor.sprite
    accept("Test")
  end,
  newGame = function(self, sprite, name) self.player = {sprite=sprite, name=name} end,
  place = function(self) self.placed = true end,
}
local title = setmetatable({mode = "title", index = 1, since=0}, Title)
local function key(button) title:action(game, button) end
local function tap(x, y) title:pointer(game, x * 2, y * 2) end
local function advanceTo(mode,draw,id)
  for _=1,400 do
    if title.mode==mode and (not id or title.intro.id==id) then return end
    game.time=game.time+1/60
    title:update(game,1/60)
    if draw then title:draw(game) end
    if title.mode~=mode or id and title.intro.id~=id then key("z") end
  end
  error("intro stuck in "..title.mode)
end
local function frame(tick)
  local time=title.since+tick/30
  local dt=time-game.time
  game.time=time
  title:update(game,dt)
end
for _,pair in ipairs({{0,5},{3,5},{4,1},{10,1},{11,2},{15,2},{16,3},{18,3},{19,4},{23,4}}) do
  S.eq(Intro.greeting(pair[1]),pair[2],"time of day at "..pair[1])
end
tap(130,170)
S.check(not title.exitAt,"ignore input during title setup")
frame(31)
key("x")
S.eq(launcherReturns,0,"B on the title does not return to the launcher")
S.check(not title.exitAt and title.mode=="title","B does not start the game")
tap(130, 170)
S.eq(game.audio.lastCry,250,"touch plays Ho-Oh's cry")
frame(61)
key("x")
S.eq(launcherReturns,0,"B during the start fade stays in HeartGold")
key("z")
S.eq(game.audio.fade,0.5,"fade halfway through confirmation")
S.eq(title.exitAt,30,"held confirm does not reset fade")
frame(98)
S.eq(title.mode,"title","black transition before the new game")
frame(99)
game.audio.lastCry=nil
S.eq(title.mode, "tutorial", "new game begins with tutorial topics")
tap(130,44)
S.eq(title.mode,"tutorial","ignore space above the single-screen topics")
game.dualScreen=true
tap(130,67)
S.eq(title.mode,"tutorial","ignore gap between touch-screen topics")
tap(130,52)
game.dualScreen=false
advanceTo("understood")
key("down")
key("z")
S.eq(title.intro.step,1,"repeat control guide")
key("x")
S.check(title.mode=="guide" and title.intro.step==2,"B turns the guide's page")
key("escape")
S.eq(title.mode,"tutorial","Start goes back to the topics")
key("x")
S.eq(title.mode,"oak","B on the topics needs no information")
advanceTo("oak",false,34)
for _=1,8 do key("z"); key("x"); tap(128,96) end
S.eq(title.intro.id,34,"Oak finishes walking aside before input resumes")
frame(13)
key("z")
S.eq(title.intro.id,34,"two VBlanks per Oak animation tick")
frame(26)
key("z")
S.eq(title.intro.id,35,"ball release starts")
for _=1,8 do key("z"); key("x"); tap(128,96) end
S.eq(title.intro.id,35,"repeated input cannot skip the ball")
S.eq(effects[1798],nil,"input cannot trigger the ball sound early")
frame(30)
S.eq(effects[1798],1,"opening flash plays one sound")
frame(97)
S.eq(game.audio.lastCry,nil,"no cry before Marill is revealed")
frame(98)
S.eq(game.audio.lastCry,183,"Marill cries at the end of the reveal")
frame(137)
key("z")
S.eq(title.intro.id,35,"Marill remains visible through the cry")
frame(138)
key("z")
S.eq(title.intro.id,35,"the first press only shows the rest of the text")
key("z")
frame(71)
tap(128,96)
S.eq(title.intro.id,36,"Oak finishes returning before the next page")
title.intro.id,title.intro.pages,title.intro.page,title.intro.waits=37,{"1","2"},1,false
title.intro.line,title.intro.shown="1",1
title:update(game,0)
S.eq(title.mode,"oak","the first half of the question waits")
key("z")
S.check(title.intro:isPrinting(),"the second half is printed")
key("z")
S.check(not title.intro:isPrinting() and title.mode=="oak","a button shows all of it")
title:update(game,0)
S.eq(title.mode,"trainer","it does not wait")
S.eq(effects[1798],1,"no repeated ball sound")
tap(128, 120)
S.eq(title.mode, "trainer", "gap between portraits ignored")
do
  local sounds=effects.confirm
  for _,button in ipairs({"x","escape"}) do
    key(button)
    S.eq(title.mode,"trainer",button.." does nothing on the trainer choice")
  end
  S.eq(effects.confirm,sounds,"and makes no sound")
end
tap(192, 120)
S.eq(title.mode, "confirm", "trainer choice needs confirmation")
tap(64, 140)
S.eq(title.mode, "oak", "No returns to Oak's question")
S.eq(title.intro.id, 37, "and he asks it again")
advanceTo("trainer")
S.eq(title.index, 2, "Lyra stays selected")
key("left")
key("z")
tap(64, 60)
S.eq(game.player, nil, "chosen portrait does not confirm")
tap(190, 60)
for _=1,8 do key("z") end
title:update(game,0)
S.check(title.intro.line=="40" and not title.intro:isPrinting(),"a button shows his request at once")
frame(39)
S.eq(title.mode,"oak","Oak's request for a name stays for 40 updates")
frame(40)
S.eq(title.mode,"confirmName","confirm name before starting")
S.eq(game.named,Actors.male,"keyboard shows chosen trainer")
key("x")
S.eq(title.intro.id,37,"B answers No")
advanceTo("confirm")
advanceTo("confirmName")
game.dualScreen=true
title.intro:ask(41)
game.dualScreen=nil
S.check(title.intro:isPrinting(),"the question is printed first")
key("z")
S.eq(title.mode,"confirmName","and has no answer until then")
game.time=game.time+1
title:update(game,1)
S.eq(title.intro.shown,math.huge,"printing ends")
advanceTo("shrink")
for _=1,8 do key("z"); tap(128,96) end
S.eq(game.player,nil,"confirm cannot bypass shrinking")
frame(36)
S.eq(effects[2328],1,"shrinking sound begins at first step")
frame(77)
key("z")
S.eq(game.player,nil,"wait for the final fade")
frame(78)
S.eq(effects[2328],1,"shrinking sound played once")
S.eq(game.player.sprite, Actors.male, "Ethan confirmed from right half")
S.eq(game.player.name,"Test","name passed to new game")

-- src/oaks_speech.c:1899 and 1974
do
  local Movement=require("src.core.game4.field.Movement")
  local two={time=0,dualScreen=true,audio=game.audio,effect=game.effect,dialogue=game.dialogue,
    hud={font=game.hud.font}}
  local t=setmetatable({mode="confirm",index=1,trainer=1,since=0},Title)
  t.intro=Intro.new(two,t)
  t.mode="confirm"
  local function to(tick) two.time=tick/Movement.rate;t:update(two,0) end
  t.intro:ask(38)
  t.intro.shown=math.huge
  t:action(two,"x")
  S.check(not t.intro.line and t.mode=="confirm","No takes the message away and the trainer stays for the fade")
  to(6)
  S.eq(t.mode,"confirm","six steps to black")
  t:action(two,"z")
  t:pointer(two,380,120)
  S.eq(t.mode,"confirm","no answer during the fade")
  to(7)
  S.check(t.mode=="oak" and not t.intro.line,"the Ball comes back behind the black screen")
  to(14)
  S.check(t.intro.line=="37" and t.intro.id==37,"Oak asks once the screen is bright again")
  S.same({Intro.shade(0),Intro.shade(3),Intro.shade(6),Intro.shade(7),Intro.shade(10),Intro.shade(13)},
    {0,0.5,1,1,0.5,0},"the lower screen fades out and in")
end

local save = {name = "Lyra", sprite = Actors.female, playtime = 3780}
title = setmetatable({mode = "title", index = 1, save = save, since=game.time}, Title)
game.title = title
frame(50)
key("escape")
frame(119)
S.eq(title.mode, "menu", "saved file opens Continue")
key("x")
S.eq(title.mode,"title","B backs out of Continue to the title")
key("x")
S.eq(launcherReturns,0,"a second B stays on the title")
frame(50)
key("z")
frame(119)
key("down")
key("down")
key("z")
S.eq(launcherReturns,1,"confirming Launcher still exits")
key("up")
key("z")
S.eq(title.mode, "replace", "New Game warns about existing save")
key("z")
S.eq(title.mode, "menu", "warning defaults to safe return")
tap(90, 40)
S.check(game.placed and game.player == save and not game.title, "Continue uses the selected save")

local function titleSequence(version, logoSize, mascot)
  local rom = os.getenv(version:upper() .. "_ROM")
  if not rom or rom == "" then return end
  local file = assert(io.open(rom, "rb"))
  local real = require("src.import.gen4.Cart").open(file:read("*a"), version)
  file:close()
  logo, bg = TitleArt.logo(real), TitleArt.background(real)
  S.same({logo.width, logo.height}, logoSize, version .. " logo dimensions")
  S.same({bg.width, bg.height}, {256, 192}, "US backdrop dimensions")
  local function coverage(image)
    local opaque = 0
    for i = 4, #image.bytes, 4 do
      if image.bytes:byte(i) == 255 then opaque = opaque + 1 end
    end
    return opaque
  end
  local count = coverage(logo)
  S.check(count > 0 and count < logo.width * logo.height, "US logo has transparent margins")
  S.eq(coverage(bg), bg.width * bg.height, "US sky fills screen")

  game.cart, game.version = real, version
  game.label = require("src.core.GameVersion").info(version).label
  game.dialogue = require("src.core.game4.Dialogue").new(real)
  game.font = require("src.core.game4.Font").new(real)
  game.hud = require("src.core.game4.Hud").new(real,game.font)
  game.recovered = true
  title = Title.new(game, save)
  local draw,placement=love.graphics.draw
  love.graphics.draw=function(image,...)
    if image==title.logo then placement={...} end
    draw(image,...)
  end
  title:draw(game)
  S.eq(placement[6],logoSize[1]/2,version.." single screen centers its cropped logo")
  S.check(coverage(title.credits) > 0, "title credits are visible")
  frame(50)
  game.dualScreen,game.screen=true,function() end
  title:draw(game)
  S.same(placement,{title.logoX,title.logoY-8},version.." upper screen uses the cartridge's logo position")
  game.dualScreen,game.screen=false,nil
  love.graphics.draw=draw
  key("z")
  S.eq(game.audio.lastCry, mascot, version .. " title cry")
  for _,tick in ipairs({55,67,110,117}) do frame(tick);title:draw(game) end
  frame(118)
  title:draw(game)
  S.eq(title.labels[1], "CONTINUE", "menu text from the US cartridge")
  tap(100, 120)
  title:draw(game)
  tap(100, 124)
  title:draw(game)
  for i=1,2 do
    tap(100,71+(i-1)*46)
    advanceTo("tutorial",true)
  end
  tap(100,163)
  advanceTo("oak",true,35)
  for _,step in ipairs({{0,160,80},{34,152,70},{48,72,45},{82,116,150},{98,116,150}}) do
    frame(step[1])
    title:draw(game)
    S.same(translation,{step[2],step[3]},"Marill position on frame "..step[1])
  end
  advanceTo("trainer",true)
  title:draw(game)
  local art = title.art
  for i = 1, 2 do
    S.check(coverage(art[i].portrait) > 0, "trainer artwork " .. i)
    S.check(coverage(art[i].border) > 0 and coverage(art[i].light) > 0,
      "trainer palette masks " .. i)
  end
  tap(192, 120)
  title:draw(game)
  tap(64, 60)
  advanceTo("confirmName",true)
  title:draw(game)
  tap(64,60)
  advanceTo("shrink",true)
  for i=1,77 do
    frame(i)
    title:draw(game)
    tap(100,96)
  end
  for _,tilesId in ipairs({17,26,27,28,29}) do
    S.check(coverage(title.intro.images[tilesId][9])>0,"visible shrink pose "..tilesId)
  end
  frame(78)
  S.eq(game.player.sprite, Actors.female, "Lyra confirmed from left half")
end
titleSequence("heartgold", {226,119}, 250)
titleSequence("soulsilver", {220,120}, 249)
love = original
S.finish()
