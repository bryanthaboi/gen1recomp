-- The credits (credits.c): 43 pages of names on one screen, sixteen little
-- scenes on the other, and "The End". Both screens share six backgrounds with
-- dancing Pokémon, and trade places five times. HallOfFame.lua runs it, with
-- one call of tick for each of the original's 30 updates a second.
local bit = require("bit")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Fade = require("src.core.game4.hall.Fade")
local Font = require("src.core.game4.Font")
local Sprites = require("src.core.game4.hall.Sprites")
local Widgets = require("src.core.game4.battle.Widgets")
local Credits = {}
Credits.__index = Credits

local path, bank = "a/2/6/3", 440
local theme, musicBox = 1016, 1017 -- SEQ_GS_E_ENDING, SEQ_GS_ENDING2
Credits.length = 4976 -- CREDITS_FRAMES
local boxWait = 380 -- MUSIC_BOX_WAIT_FRAMES
local player, friend = 5, 7 -- the two pictures that swap for a girl
local sequences = {pokemon=0,cloud=7}

-- Overlay 76 holds the timing of everything.
local function tables(cart)
  local base = 0x1588
  local r = Binary.reader(cart:tableAt(76,base,0x1918))
  local function words(at,n)
    local list = {}
    for i=1,n do list[i] = r.s32(at-base+(i-1)*4) end
    return list
  end
  local data = {turns=words(0x15C0,5),flips=words(0x15D4,5),near=words(0x15E8,6),far=words(0x1600,6),
    dances={r.sub(0x2E8C-base,6):byte(1,6)},pages={},lines={},files={},scenes={}}
  for i=0,42 do data.pages[i+1] = {start=r.u16(0x16E8-base+i*4),length=r.u16(0x16E8-base+i*4+2)} end
  for i=0,250 do
    local at = 0x1A34-base+i*8
    data.lines[i+1] = {page=r.u16(at),x=r.u8(at+2),y=r.u8(at+3),message=r.s32(at+4)}
  end
  for i=0,41 do
    local f = words(0x1794+i*16,4)
    data.files[i] = {pal=f[1],char=f[2],cell=f[3],anim=f[4]}
  end
  for i=0,15 do
    local at = 0x220C-base+i*0xC8
    local scene = {sprites={},ids={}}
    for j=0,r.u8(at)-1 do scene.ids[j] = r.u8(at+2+j) end
    for j=0,r.u8(at+1)-1 do
      local p = at+8+j*12
      scene.sprites[j+1] = {sprite=r.u8(p+2),seq=r.u8(p+3),x=r.s16(p+4),y=r.s16(p+6),time=r.u32(p+8)}
    end
    data.scenes[i+1] = scene
  end
  return data
end

-- how: girl, and cleared if the player has seen the credits before, which
-- lets Start or a touch end them.
function Credits.new(game,how)
  local self = setmetatable({game=game,cleared=how.cleared,girl=how.girl,data=tables(game.cart),timer=0,ticks=0,
    page={number=0,line=2,state="shown",timer=0},backdrop=1,turn={count=0},flips=0,nameOnTop=true,
    scene=0,state="fadeIn",fade=Fade.new(30),keys={}},Credits)
  self.text = {{message=game.cart.version=="soulsilver" and 1 or 0,heading=true,x=0,y=70}}
  self:nextScene()
  game.audio:play(theme,true)
  return self
end

function Credits:nextScene()
  self.scene = self.scene+1
  self.actors,self.cast = {},{}
  local scene = self.data.scenes[self.scene]
  if not scene then return end
  for _,s in ipairs(scene.sprites) do self.actors[#self.actors+1] = {sprite=scene.ids[s.sprite],seq=s.seq,x=s.x,y=s.y,time=s.time} end
end

-- The two heroes trade pictures and colours, but not what they do.
function Credits:pictures(id)
  if not self.cast[id] then
    local files = self.data.files
    local look = files[self.girl and (id == player and friend or id == friend and player) or id]
    local act = files[id]
    self.cast[id] = Sprites.new(self.game.cart,path,look.char,act.cell,act.anim,look.pal)
  end
  return self.cast[id]
end

local function pages(self)
  local page,rows = self.page,self.data.pages
  local row = rows[page.number+1]
  if not row then return end
  if page.state == "shown" then
    page.timer = page.timer+1
    if page.timer >= row.length then page.state,self.text = "ending",nil end
  elseif page.state == "ending" then
    -- The lines of the next page are written while the window is off.
    page.number = page.number+1
    page.lines = {}
    local line = self.data.lines[page.line]
    while line and line.page == page.number do
      page.lines[#page.lines+1] = line
      page.line = page.line+1
      line = self.data.lines[page.line]
    end
    page.state = "hidden"
  elseif page.state == "hidden" then
    if self.timer == row.start then page.state,self.text = "opening",page.lines end
  else page.state,page.timer = "shown",0 end
end

-- Clouds cover the Pokémon while the background changes.
local function backdrops(self)
  local turn = self.turn
  if turn.count >= 5 then return end
  if not turn.state then
    if self.timer == self.data.turns[turn.count+1] then turn.state,turn.timer = "clouds",0; self.clouds = self.ticks end
  elseif turn.state == "clouds" then
    self.backdrop = self.backdrop%6+1
    self.danceFrom = self.ticks
    turn.state,turn.timer = "clearing",0
  else
    turn.timer = turn.timer+1
    if turn.timer >= 30 then self.clouds,turn.state,turn.count = nil,nil,turn.count+1 end
  end
end

local function scenes(self)
  if not self.data.scenes[self.scene] then return end
  local over = 0
  for _,a in ipairs(self.actors) do
    if self.timer == a.time then a.from = self.ticks end
    if a.from and self:pictures(a.sprite):over(a.seq,(self.ticks-a.from)*2) then over = over+1 end
  end
  if over == #self.actors then self:nextScene() end
end

local function leave(self,steps,state)
  self.fade,self.state = Fade.new(steps,true),state
end

function Credits:tick()
  local keys,audio = self.keys,self.game.audio
  self.keys = {}
  self.ticks = self.ticks+1
  if not self.fade.done then self.fade:tick() end
  if self.state == "fadeIn" then
    if self.fade.done then self.state = "names" end
  elseif self.state == "names" then
    if self.cleared and (keys.start or keys.touch) then
      if audio.fadeMusic then audio:fadeMusic(0,52) end
      return leave(self,30,"fadeOut")
    end
    self.timer = self.timer+1
    pages(self)
    backdrops(self)
    if self.timer == self.data.flips[self.flips+1] then
      self.flips,self.nameOnTop = self.flips+1,not self.nameOnTop
    end
    scenes(self)
    if self.timer >= Credits.length then leave(self,30,"fadeOut") end
  elseif self.state == "fadeOut" then
    if self.fade.done then self.fade,self.state,self.wait = Fade.new(1),"theEnd",-1 end
  elseif self.state == "theEnd" then
    if not self.fade.done then return end
    self.wait = self.wait+1
    if self.wait < 1 then return end
    if keys.start or keys.a or keys.touch then return leave(self,60,"leaving") end
    if self.wait == boxWait then audio:play(musicBox,true) end
  elseif self.fade.done then self.done = true end
end

function Credits:action(key)
  if key == "escape" then self.keys.start = true elseif key == "z" then self.keys.a = true end
end

function Credits:pointer() self.keys.touch = true end

-- ------- drawing

local function load(self)
  local cart = self.game.cart
  local ink = Widgets.colors(cart,"a/0/1/6",7)
  local inks = {}
  for i=0,2 do inks[i] = {color=ink[2*i+1],shadow=ink[2*i+2]} end
  -- The headings start with a colour, which the text reader leaves out.
  local r = Binary.reader(cart:member("a/0/2/7",bank))
  local function color(index)
    local at = 4+index*8
    local offset = bit.bxor(r.u32(at),r.u16(2)*765*(index+1)%65536*65537)
    local function code(i) return bit.bxor(r.u16(offset+2*i),((index+1)*596947+i*18749)%65536) end
    return inks[code(0) == 0xfffe and code(1) == 0xff00 and code(3)] or inks[0]
  end
  self.art = {near={},far={},font=Font.new(cart),color=color,plain=inks[0],
    ground=Widgets.colors(cart,path,4)[0],dancers=Sprites.new(cart,path,1,2,3,0)}
end

local function background(self,g,name,id)
  local set = self.art[name]
  if not set[id] then set[id] = Art.screen(self.game.cart,path,5,self.data[name][id],4) end
  g.draw(set[id])
end

-- Six Pokémon at the sides of each screen, and a cloud in front of each.
local function dancers(self)
  local art = self.art.dancers
  local seq = self.data.dances[self.backdrop]
  for i=0,5 do
    local x,y = i < 3 and 16 or 240,i%3*80+16
    art:draw(seq,(self.ticks-(self.danceFrom or 0))*2,x,y)
    if self.clouds then art:draw(sequences.cloud,(self.ticks-self.clouds)*2,x,y) end
  end
end

local function panel(self,g,names)
  local art = self.art
  g.setColor(art.ground)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  background(self,g,"far",self.backdrop)
  if names then
    for _,line in ipairs(self.text or {}) do
      local text = self.game.dialogue:message(bank,line.message,nil,true) or ""
      if line.heading then
        -- The name of the game and its second line are centred.
        local first,rest = text:match("^([^\n]*)\n\n([^\n]*)")
        local ink = art.color(line.message)
        art.font:draw(first,120,line.y,{color=ink.color,shadow=ink.shadow,align="center"})
        art.font:draw(rest,120,line.y+32,{color=art.plain.color,shadow=art.plain.shadow,align="center"})
      else art.font:draw(text,24+line.x,line.y,art.color(line.message)) end
    end
  else
    for _,a in ipairs(self.actors) do
      if a.from then self:pictures(a.sprite):draw(a.seq,(self.ticks-a.from)*2,a.x,a.y) end
    end
  end
  background(self,g,"near",self.backdrop)
  dancers(self)
end

-- With one screen both share it, one above the other as they were, because
-- names and scenes run side by side.
function Credits:draw()
  local g,game = love.graphics,self.game
  if not self.art then load(self) end
  local ended = self.state == "theEnd" or self.state == "leaving"
  g.setColor(1,1,1)
  if ended then
    self.art.last = self.art.last or Art.screen(game.cart,path,6,19,4)
    if game.dualScreen then
      game:screen(2)
      g.setColor(0,0,0)
      g.rectangle("fill",0,0,256,192)
      game:screen(1)
    end
    g.setColor(self.art.ground)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
    g.draw(self.art.last)
    return self.fade:draw(g)
  end
  for i=1,2 do
    g.push()
    if game.dualScreen then game:screen(i)
    else
      -- Whoever waits beyond the edge of a screen isn't seen yet.
      g.setScissor(128,(i-1)*192,256,192)
      g.scale(.5);g.translate(128,(i-1)*192)
    end
    panel(self,g,(i == 1) == self.nameOnTop)
    self.fade:draw(g)
    g.pop()
  end
  if not game.dualScreen then g.setScissor() end
end

return Credits
