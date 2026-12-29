-- English ov194 name entry. The cartridge holds the five character grids,
-- the controls (including their labels), and the blinking field and cursor.
local Art = require("src.core.game4.UiArt")
local Nitro = require("src.core.game4.Nitro")
local Animation = require("src.import.gen5.Animation")
local Binary = require("src.import.gen5.Binary")
local Text = require("src.core.game5.Text")
local DSMenus = require("src.mods.DSMenus")
local Naming = {}
Naming.__index = Naming
local UI = "a/1/1/8"
local floor = math.floor

-- Use the same key rectangles for hit testing, controller navigation, the
-- palette changes on the control row, and positioning the cursor sprites.
local function layout(cart,page)
  local r = Binary.reader(cart:member("a/1/1/9",page))
  local width,height = r.u16(0),r.u16(2)
  local qwerty = page >= 3
  local rows = {}
  local function add(row,x,y,w,action,ch)
    row[#row+1] = {x=x,y=y,w=w,action=action,ch=ch}
  end
  for i=0,height-1 do
    local row = {}
    local x,y = qwerty and 40+i*8 or 24, qwerty and 64+i*32 or 40+i*24
    if qwerty and i==2 then add(row,24,y,32,"shift") end
    for j=0,width-1 do
      local code = r.u16(4+(i*width+j)*2)
      if code ~= 0x203b then
        add(row,x+j*16,y,16,"type",Text.character(code))
      end
    end
    if qwerty then
      if i==0 then add(row,200,y,32,"delete")
      elseif i==1 then add(row,192,y,40,"ok")
      else add(row,184,y,32,"shift") end
    end
    rows[#rows+1] = row
  end
  local bottom = {}
  for tab=0,3 do add(bottom,24+tab*24,160,24,tab) end
  if qwerty then
    add(bottom,120,160,96,"type"," ")
  else
    add(bottom,120,160,56,"delete")
    add(bottom,176,160,56,"ok")
  end
  rows[#rows+1] = bottom
  return rows
end

function Naming.new(cart,font,small)
  return setmetatable({cart=cart, font=font, small=small, text=Text.new(cart), pages={}},Naming)
end

local function custom(self,page,rows)
  local base,keys = {},{}
  for i,row in ipairs(rows) do
    for _,key in ipairs(row) do
      if key.action=="type" and i<#rows then
        if not keys[i] then base[i],keys[i] = {},{} end
        keys[i][#keys[i]+1],base[i][#base[i]+1] = key,key.ch
      end
    end
  end
  local grid = DSMenus.names(base,{lower=page==1 or page==3,title=self.prompt,maxLen=self.limit,page=page+1},
    function(ch) return self.font.glyphs[ch]~=nil end)
  if grid~=base then
    for i,row in ipairs(keys) do
      for j,key in ipairs(row) do key.ch = grid[i][j] end
    end
  end
  return rows
end

local function changePage(self,page)
  self.pages[page] = self.pages[page] or custom(self,page,layout(self.cart,page))
  self.page,self.rows = page,self.pages[page]
  self.row,self.col,self.x = 1,1,nil
end

-- box is the present name of a PC Box.
function Naming:begin(p,nickname,box)
  local phrase=type(box)=="table" and box or nil
  if phrase then box=phrase.value end
  self.gender,self.species,self.box = p.gender,nickname,box
  self.limit = box and 8 or nickname and 10 or 7
  self.chars,self.error,self.pages = {},nil,{}
  self.tick,self.change,self.flash,self.touch = nil,nil,nil,false
  self.base = nickname and self.text:get(70,nickname) or box or ""
  if box then for ch in box:gmatch("[^\128-\191][\128-\191]*") do self.chars[#self.chars+1] = ch end end
  self.prompt = self.text:get(81,phrase and phrase.prompt or box and 2 or nickname and 1 or 0):gsub("{0101:0}",function() return self.base end)
  changePage(self,0)
end

local function effect(self,id)
  if self.audio then self.audio:effect(id) end
end

local function accept(self,start)
  local name = table.concat(self.chars):match("^%s*(.-)%s*$")
  local _,digits = name:gsub("%d","")
  if digits>4 or (name=="" and not self.species and not self.box and not start) then
    self.error = self.text:get(81,digits>4 and 9 or 8):gsub("\n"," ")
    effect(self,1367)
    return
  end
  effect(self,1357)
  if name=="" then
    if self.species or self.box then return true,nil end
    name = self.gender=="girl" and "Hilda" or "Hilbert"
  end
  return true,name
end

local function activate(self,action,ch)
  if type(action)=="number" then
    if action==math.min(self.page,3) then return end
    if self.tick then self.change = {from=self.page,tick=self.tick} end
    changePage(self,action)
    self.row,self.col = #self.rows,action+1
    effect(self,1611)
  elseif action=="shift" then
    local row,col = self.row,self.col
    changePage(self,self.page==3 and 4 or 3)
    self.row,self.col = row,col
    effect(self,1356)
  elseif action=="type" then
    if #self.chars==self.limit then return effect(self,1367) end
    self.chars[#self.chars+1] = ch
    effect(self,1356)
    if #self.chars==self.limit then
      self.row = self.page>=3 and 2 or #self.rows
      self.col,self.x = #self.rows[self.row],nil
    end
  elseif action=="delete" then
    if #self.chars==0 then return effect(self,1367) end
    table.remove(self.chars)
    effect(self,1363)
  elseif action=="ok" then
    return accept(self)
  end
end

function Naming:press(key)
  self.error,self.touch,self.change = nil,false,nil
  local row = self.rows[self.row]
  local current = row[self.col]
  if key=="start" then return accept(self,true) end
  if key=="a" then
    self.flash = current
    self.flashTick = self.tick
    return activate(self,current.action,current.ch)
  end
  if key=="b" then return activate(self,"delete") end
  if key=="select" then return activate(self,(math.min(3,self.page)+1)%4) end
  if key=="left" or key=="right" then
    self.col = (self.col+(key=="left" and -2 or 0))%#row+1
    self.x = nil
  elseif key=="up" or key=="down" then
    self.x = self.x or current.x+current.w/2
    self.row = (self.row+(key=="up" and -2 or 0))%#self.rows+1
    if self.page<3 and self.row==#self.rows then
      local col = self.col-1
      self.col = col<6 and floor(col*2/3)+1 or col<10 and 5 or 6
    else
      local distance = math.huge
      for i,k in ipairs(self.rows[self.row]) do
        local d = math.max(k.x-self.x,self.x-(k.x+k.w-1),0)
        if d<distance then self.col,distance = i,d end
      end
    end
  else return end
  effect(self,1352)
end

function Naming:tap(x,y)
  self.error,self.touch,self.change = nil,true,nil
  if x>=0 and x<56 and y>=4 and y<36 then
    self.chars = {}
    for ch in self.base:gmatch("[^\128-\191][\128-\191]*") do
      self.chars[#self.chars+1] = ch
    end
    effect(self,1356)
    return
  end
  for i,row in ipairs(self.rows) do
    for j,k in ipairs(row) do
      if x>=k.x and x<k.x+k.w and y>=k.y and y<k.y+24 then
        self.row,self.col,self.x = i,j,nil
        self.flash,self.flashTick = k,self.tick
        return activate(self,k.action,k.ch)
      end
    end
  end
end

local function build(cart)
  local art = {background=Art.screen(cart,UI,1,0,2,{opaque=true}),icons={},cells={},
    anim=assert(Animation.nanr(Art.member(cart,UI,6)))}
  for id=0,10 do art.cells[id] = Art.cell(cart,UI,8,7,id,9,0,4) end
  art.monitor = Art.cell(cart,UI,8,7,4,9,1,4)
  -- ov194 replaces the screen entries' palette bits at runtime. Repeat
  -- the selected bank for all map entries to build both button states.
  local raw = Art.member(cart,UI,2)
  for bank=1,2 do
    local palette = raw:sub(1,40)..raw:sub(41+bank*32,72+bank*32):rep(16)
    art[bank] = {tabs=Art.screen(cart,UI,1,4,palette),
      qwerty=Art.screen(cart,UI,1,10,palette),pad=Art.screen(cart,UI,1,5,palette)}
  end
  return art
end

local function icons(self)
  if self.species then
    local frames = {}
    for i=0,1 do
      frames[i+1] = Art.tiles(self.cart,"a/0/0/7",self.species*2+7,0,4,4,
        {palette=self.species==495 and 1 or 0,first=i*16,
          ramp=require("src.mods.DSSprites").monRamp(self.species)})
    end
    return frames
  end
  local set = Nitro.textures(self.cart:member("a/0/4/9",self.gender=="boy" and 6 or 9))
  local tex = set.textureByIndex[3]
  local data = love.image.newImageData(tex.width,tex.height,"rgba8",
    Nitro.pixels(set,tex,set.paletteByIndex[0]))
  local image = love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return {image}
end

local lit,shade = {247/255,247/255,247/255},{123/255,123/255,123/255}
local style = {align="center",color=lit,shadow=shade}

-- NAMEIN_GRAPHIC_AnimateGrid slides the keys down 48 px, swaps maps
-- while hidden, then brings the new map up. A new input finishes the swap.
local function drawGrid(self)
  local g,art,page = love.graphics,self.art,self.page
  local fade,offset = 1,0
  if self.change then
    local elapsed = self.tick-self.change.tick
    if elapsed<10 then page = self.change.from end
    local phase = math.max(0,math.min(7,elapsed,18-elapsed))
    fade,offset = 1-phase/7,floor(phase*48/7)
    if elapsed>=18 then self.change = nil end
  end
  local panel = page>=3 and "qwerty" or "tabs"
  local fixedTabs = self.change and self.change.from<3 and self.page<3
  local keys = {align="center",color={lit[1],lit[2],lit[3],fade},shadow={shade[1],shade[2],shade[3],fade}}
  if fixedTabs then
    g.draw(art[1].tabs)
    g.push("all")
    local x,y = g.transformPoint(0,40)
    local x2,y2 = g.transformPoint(256,160)
    g.intersectScissor(x,y,x2-x,y2-y)
  end
  g.setColor(1,1,1,fade)
  if page<3 then g.draw(art[1].pad,0,offset) end
  if not fixedTabs then g.draw(art[1][panel],0,offset) end
  for _,row in ipairs(self.pages[page]) do
    if fixedTabs and row[1].y==160 then
      g.pop()
      offset = 0
    end
    for _,k in ipairs(row) do
      local selected = k.action==math.min(self.page,3) or (k.action=="shift" and page==4)
      local pressed = k==self.flash and self.flashTick and self.tick-self.flashTick<11
      if selected or pressed then
        local layer = page<3 and k.y<160 and "pad" or panel
        k.quad = k.quad or g.newQuad(k.x,k.y,k.w,24,256,192)
        g.draw(art[2][layer],k.quad,k.x,k.y+offset)
      end
      if k.ch and k.ch~=" " then self.font:draw(k.ch,k.x+(k.w-1)/2,k.y+5+offset,keys) end
    end
  end
  g.setColor(1,1,1)
end

function Naming:drawBackdrop()
  self.backdrop = self.backdrop or Art.screen(self.cart,UI,1,3,2,{opaque=true})
  love.graphics.setColor(1,1,1)
  love.graphics.draw(self.backdrop)
end

function Naming:draw(time,dual)
  self.art = self.art or build(self.cart)
  local g,art,tick = love.graphics,self.art,floor(time*60)
  self.tick = tick
  local function sprite(seq,x,y)
    art.cells[Animation.frame(art.anim,seq,tick).cell_id](x,y)
  end
  g.setColor(1,1,1)
  g.draw(art.background)
  if self.box then art.monitor(34,20)
  else
    local id = self.species or self.gender
    art.icons[id] = art.icons[id] or icons(self)
    local frames = art.icons[id]
    g.draw(frames[floor(tick/18)%#frames+1],self.species and 14 or 18,4)
  end
  -- Fit the original top-screen question into the unused strip above
  -- the entry field in the single-screen presentation.
  if not dual then self.small:draw(self.error or self.prompt,154,1,style) end
  local base = 64+math.max(0,64-self.limit*7)
  for i=1,self.limit do
    local x = base+(i-1)*14
    if self.chars[i] then self.font:draw(self.chars[i],x+7.5,16,style) end
    sprite(i==#self.chars+1 and 0 or 1,x,37)
  end
  drawGrid(self)
  if not self.touch and not self.change then
    local key = self.rows[self.row][self.col]
    sprite(3,key.x+7,key.y+9)
    sprite(4,key.x+key.w-7,key.y+9)
  end
end

return Naming
