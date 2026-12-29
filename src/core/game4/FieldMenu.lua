-- field/touchscreen_menu.c. The same 256x192 viewport can replace the
-- field on demand or stay visible on the touch display.
local Art = require("src.core.game4.UiArt")
local Actors = require("src.core.game4.Actors")
local Options = require("src.core.game4.Options")
local Dex = require("src.core.game4.Dex")
local Party = require("src.core.game4.Party")
local Bag = require("src.core.game4.Bag")
local Gear = require("src.core.game4.Gear")
local Animation = require("src.import.gen5.Animation")
local Font = require("src.core.game4.Font")
local Widgets = require("src.core.game4.battle.Widgets")
local Choices = require("src.core.game4.field.Choices")
local Contest = require("src.core.game4.field.BugContestMenu")
local Safari = require("src.core.game4.safari.Menu")
local Movement = require("src.core.game4.field.Movement")
local Phone = require("src.core.game4.field.Phone")
local Travel = require("src.core.game4.field.Travel")
local UnionRoom = require("src.core.game4.field.UnionRoom")
local Registered = require("src.core.game4.field.Registered")
local Saving = require("src.core.game4.field.Saving")
local Inventory = require("src.core.game4.Inventory")
local DSScreens = require("src.mods.DSScreens")
local Menu = {}
local Sound = require("src.core.game4.field.Sound")
Menu.__index = Menu
-- Resolve the code at startup. Only build the selected panel and its
-- cartridge artwork when a menu button is pressed.
local apps = {Dex,Party,Bag,Gear}
local path = "a/0/1/4"
local white = {color={1,1,1},shadow={107/255,107/255,107/255}}
local label = {color={1,1,1},shadow={0.42,0.42,0.42},align="center"}
-- By button. Its place is the same number, except in the Bug-Catching Contest
-- and in the Safari Zone, whose own module this gives.
local function visit(p) return Safari.layout(p) and Safari or Contest.layout(p) and Contest or nil end
local captions = {0,1,2,14,3,4,5,[Contest.retire]=8}
local icons = {18,21,24,30,33,36,39,39,[Contest.retire]=42}
local function position(slot,contest)
  if contest and slot==8 then return contest.x or 200, contest.y or 30 end
  return slot <= 4 and 24 or 104, 22 + (slot-1)%4 * 40
end

local function owned(p)
  local total=0
  for _,caught in pairs(p.caught or {}) do if caught then total=total+1 end end
  return tostring(total)
end

local function iconFor(game,slot)
  local p=game.player
  local first=slot==3 and p.sprite==Actors.female and 27 or icons[slot]
  return {
    slot=slot,caption=slot==8 and "RECOMP" or game.dialogue:message(196,captions[slot],p.name),
    Art.cell(game.cart,path,first,16,0,14,0),Art.cell(game.cart,path,first,16,0,14,1),
  }
end

-- Animate one newly granted button in its lower-screen slot or beside
-- the action in single-screen mode.
-- gTouchscreenMenuIconAnims uses the same NANR sequence for every slot.
function Menu.drawUnlock(game)
  local u,g=game.unlock,love.graphics
  if not u.icon then
    u.icon=iconFor(game,u.slot)
    u.anim=assert(Animation.nanr(Art.member(game.cart,path,17)))
  end
  local tick=math.floor((game.time-u.start)*Movement.rate+1e-6)
  local f=Animation.frame(u.anim,4,tick)
  local x,y=196,62
  if game.dualScreen then x,y=position(u.slot) end
  g.push("all")
  g.translate(x+f.translate_x,y+f.translate_y)
  g.scale(f.scale_x/4096,f.scale_y/4096)
  u.icon[1](0,0)
  g.pop()
  game.font:draw(u.icon.caption,x+20,y+26,label)
end

function Menu.new(game)
  local p, cart = game.player, game.cart
  local self = setmetatable({icons={}, cursor=game.lastSelection or 1,
    bg=Art.screen(cart,path,8,9,7,{opaque=true}), buttons={}, time=0},Menu)
  local available = {p.dex,p.starter,p.bag,p.gear,p.trainerCard,p.canSave,p.optionsButton,true,true}
  self.contest=visit(p)
  local layout=self.contest and self.contest.layout(p)
  for place=1,8 do
    local slot=layout and layout[place] or not layout and place
    if slot and available[slot] then self.icons[place]=iconFor(game,slot) end
  end
  if not self.icons[self.cursor] then
    self.cursor=0
    for i=1,8 do if self.icons[i] then self.cursor=i; break end end
  end
  for _,i in ipairs({0,2,4,5,6,12,13}) do self.buttons[i] = Art.cell(cart,path,70,68,i,7) end
  -- With one screen there is no icon to tap, so the ringing phone is chosen.
  if not game.dualScreen and self.icons[4] and Phone.ringing(game) then self.cursor=4 end
  if p.map == UnionRoom.map then UnionRoom.menu(self,game) end
  self:customize(game)
  self.title = game.dialogue:message(196,12)
  self.confirm = game.dialogue:message(196,19)
  return self
end

local names={"dex","party","bag","gear","trainerCard","save","options","recomp"}
function Menu:customize(game)
  if not DSScreens.wantsStartRows(game) then return end
  local items={}
  for place=1,8 do
    local icon=self.icons[place]
    if icon then
      items[#items+1]={id=names[icon.slot] or "slot"..tostring(icon.slot),place=place,label=icon.caption,
        onSelect=function() self:choose(game,place) end}
    end
  end
  local kept,extra=DSScreens.startRows(game,items)
  self.extra=extra
  if kept==items then return end
  local icons=self.icons
  self.icons,self.selects={},{}
  for _,item in ipairs(kept) do
    icons[item.place].caption=item.label
    self.icons[item.place],self.selects[item.place]=icons[item.place],item.onSelect
  end
  if extra[1] then self.icons[8]=self.icons[8] or icons[8] end
  if not self.icons[self.cursor] then
    self.cursor=0
    for i=1,8 do if self.icons[i] then self.cursor=i; break end end
  end
end

function Menu:move(game,key)
  local col = self.cursor > 4 and 1 or 0
  local row = (self.cursor-1)%4
  if key == "left" or key == "right" then col = 1-col end
  for i=1,4 do
    if key == "up" then row = (row+3)%4
    elseif key == "down" then row = (row+1)%4
    elseif i>1 then row = (row+1)%4 end
    local nextId = col*4 + row+1
    if self.icons[nextId] then
      if self.cursor ~= nextId then game:effect("confirm") end
      self.cursor, self.time, game.lastSelection = nextId, 0, nextId
      return
    end
  end
end

function Menu.isRoot(menu)
  return getmetatable(menu)==Menu and not (menu.recomp or menu.panel or menu.options or menu.saving)
end

function Menu:action(game,key)
  if self.recomp then return self.recomp:action(key) end
  if self.panel then return self.panel:keypressed(key) end
  if self.options then return self.options:action(game,key) end
  local cancel = key=="escape" or key=="x"
  if self.saving then self.saving:action(key)
  elseif cancel then game.menu = nil;game:effect(Sound.cancel)
  elseif key=="z" and self.icons[self.cursor] then
    game:effect("confirm")
    game.lastSelection = self.cursor
    local select=self.selects and self.selects[self.cursor]
    if select then return select() end
    return self:choose(game,self.cursor)
  else self:move(game,key) end
end

function Menu:choose(game,place)
  -- The Union Room and the Contest have buttons of their own.
  local slot = self.places and self.places[place]
    or self.contest and self.icons[place].slot or place
  if type(slot) == "string" then return UnionRoom.open(game,slot) end
  if slot ~= 4 and slot ~= 6 then Phone.stop(game) end
  if slot == Contest.retire then
    game.menu = nil
    game.events:begin(self.contest.exit or 10404)
  elseif slot == 6 then
    self.saving = Saving.open(game,function(result)
      self.saving = nil
      if not result then return end
      game.menu = nil
      if result.why then game:unsaved(result.why,result.wait) end
    end)
  elseif slot == 7 then self.options = Options.new(game)
  elseif slot == 8 then self.recomp = require("src.core.game4.Recomp").new(game)
  elseif slot == 5 then require("src.core.game4.TrainerCard").open(game)
  else
    self.panel = apps[slot].new(game.cart,game.player,function()
      self.panel=nil
      if game.player.escapeRope then game.menu=nil end
    end)
    self.panel.audio=game.audio
    self.panel.game=game
    local ring=slot==4 and Phone.answer(game)
    if ring then self.panel:receive(ring)
    elseif slot==3 then self.panel:recall() end
  end
end

-- The Pokégear from the field, on a card or in a call. Closing it leads back there.
function Menu.openGear(game,card,contact)
  local menu=Menu.new(game)
  if menu.places or menu.contest then return false end
  game.menu=menu
  local ringing=Phone.ringing(game)
  menu:choose(game,4)
  menu.panel.onClose=function() game.menu=nil end
  if not ringing then menu.panel:open(card,contact) end
  return true
end

function Menu:pointer(game,x,y)
  if self.recomp then return self.recomp:pointer(x,y) end
  if self.panel then return self.panel:mousepressed(x*2,y*2,1) end
  if self.options then return self.options:pointer(game,x,y) end
  if self.saving then return self.saving:pointer(x,y) end
  for slot in pairs(self.icons) do
    local left, top = position(slot,self.contest)
    local narrow=slot==8 and self.contest
    if x>=left-(narrow and 0 or 8) and x<left+(narrow and 42 or 52) and y>=top and y<top+40 then
      self.cursor = slot
      return self:action(game,"z")
    end
  end
  local item=(self.lower or not game.dualScreen) and Registered.hit(game.player,x,y)
  if item then
    game.menu=nil
    return Registered.use(game,item)
  end
  if game.dualScreen and not self.lower then
    if y<16 and x<164 then self:action(game,"x") end
    return
  end
  if x>=168 and y>=144 then return self:action(game,"z") end
  if game.player.shoes and not Travel.riding(game.player) and x>=184 and y>=86 and y<134 then
    game.player.run = not game.player.run
    Sound.effect(game,1504)
  elseif y<16 and x<164 then self:action(game,"x") end
end

function Menu:update(dt)
  self.time = self.time+dt
  if self.panel then self.panel:update(dt) end
  if self.options then self.options:update(dt) end
  if self.saving then self.saving:update(dt) end
end

-- TouchscreenMenu_UpdatePhoneRing. The Pokégear hops, and a window with a
-- telephone at its left edge names the caller. x and y are in tiles.
local frame={{0xA9,0xAA,0xAB,0xAC,0xAD},{0x64,0x65,0x66,false,0x68},{0x84,0x85,0x86,false,0x88},
  {0xA4,0xA5,0xA6,0xA7,0xA8}}
local callerText={color={1,1,1},shadow={107/255,107/255,107/255}}
function Menu.drawCaller(game,x,y)
  local ring=Phone.ringing(game)
  if not ring then return end
  local g=love.graphics
  local name=Gear.callerName(game,ring.contact)
  local width=math.min(9,math.floor(game.font:width(name)/8)+2)
  local art=game.callerArt
  if not art then
    -- Color 6 is the green of the lower screen, which must not cover the map.
    art={image=Art.tiles(game.cart,path,8,7,32,6,{palette=2,clear=6})}
    for _,row in ipairs(frame) do
      for _,id in ipairs(row) do
        if id then art[id]=g.newQuad(id%32*8,math.floor(id/32)*8,8,8,256,48) end
      end
    end
    game.callerArt=art
  end
  x=x or 31-width
  g.setColor(24/255,132/255,66/255)
  g.rectangle("fill",x*8,y*8,width*8,16)
  g.setColor(1,1,1)
  for i,row in ipairs(frame) do
    local top=(y-2+i)*8
    for column=1,3 do g.draw(art.image,art[row[column]],(x-4+column)*8,top) end
    if row[4] then for column=0,width-1 do g.draw(art.image,art[row[4]],(x+column)*8,top) end end
    g.draw(art.image,art[row[5]],(x+width)*8,top)
  end
  game.font:draw(name,x*8+3,y*8,callerText)
end

function Menu:drawIcon(game,slot,x,y,active)
  local icon=self.icons[slot]
  local ring=slot==4 and Phone.ringing(game)
  if not ring then return icon[active and 2 or 1](x,y) end
  if not icon.anim then
    icon.anim,icon.hops=assert(Animation.nanr(Art.member(game.cart,path,17))),{}
  end
  local cell=Animation.frame(icon.anim,5,math.floor(game.time*Movement.rate)).cell_id
  icon.hops[cell]=icon.hops[cell] or Art.cell(game.cart,path,icons[4],16,cell,14)
  icon.hops[cell](x,y)
end

-- src/field/touchscreen_menu.c:668
local function translucent(on)
  local g=love.graphics
  g.setBlendMode("alpha",on and "premultiplied" or "alphamultiply")
  if on then g.setColor(6/16,6/16,6/16,7/16) else g.setColor(1,1,1,1) end
end

-- src/start_menu.c:469, src/start_menu.c:671
function Menu.drawStrip(game)
  local menu=game.menu
  if not menu or getmetatable(menu)~=Menu or menu.recomp or menu.panel or menu.options then return end
  local strip=game.menuStrip
  if not strip then
    strip={image=Art.screen(game.cart,path,12,13,15,{bank=14}),cell=Art.cell(game.cart,path,64,62,0,61),
      anim=assert(Animation.nanr(Art.member(game.cart,path,63)))}
    game.menuStrip=strip
  end
  love.graphics.setColor(1,1,1)
  love.graphics.draw(strip.image,0,0)
  local f=Animation.frame(strip.anim,0,math.floor(menu.time*Movement.rate))
  strip.cell(100+f.translate_x,144+f.translate_y)
end

-- src/field/save_stats_printer.c:70, src/field/save_stats_printer.c:248
function Menu:drawProgress(game)
  local p,text=game.player,game.dialogue
  self.inks=self.inks or Widgets.colors(game.cart,"a/0/1/6",7)
  local c=self.inks
  local label,value={color=c[15],shadow=c[2]},{color=c[14],shadow=c[2],align="right"}
  local _,_,place=Gear.location(p)
  local seconds=p.playtime or 0
  local caught=owned(p)
  local values={text:message(279,place),p.name,tostring(p.badges or 0),caught,
    tostring(math.floor(seconds/3600)),("%02d"):format(math.floor(seconds/60)%60)}
  game.font:draw(text:message(423,0,values,{inks=true}),132,16,{align="center",inks=c})
  for row=1,4 do
    if row~=3 or caught~="0" then
      game.font:draw(text:message(423,4+row),56,16+row*16,label)
      game.font:draw(text:message(423,8+row,values),208,16+row*16,value)
    end
  end
end

function Menu:draw(game)
  local g = love.graphics
  if self.recomp then return self.recomp:draw() end
  if self.panel then return self.panel:draw() end
  if self.options then return self.options:draw(game) end
  local font, p = game.font, game.player
  if self.saving then
    self.saveBg = self.saveBg or Art.screen(game.cart,path,76,77,75,{opaque=true})
    g.draw(self.saveBg)
    self:drawProgress(game)
    return self.saving:draw()
  end
  g.draw(self.bg)
  if self.mask~=0 then
    self.buttons[13](54,0)
    font:draw(self.title,72,0,white)
  end
  -- While something else goes on only what can still be touched is solid.
  local open=game.dualScreen and not self.lower
  if self.dim then translucent(true) end
  if not self.contest or self.contest.items then self:drawItems(game) end
  if not open and p.shoes and not Travel.riding(p) then
    self.buttons[p.run and 5 or 4](184,86)
    if not p.run then self.buttons[12](210,94) end
  end
  translucent(false)
  if not open then
    self.buttons[6](168,144)
    self.bold=self.bold or Font.new(game.cart,4)
    self.bold:draw(self.confirm,192,160,white)
  end
  for slot, icon in pairs(self.icons) do
    local x,y = position(slot,self.contest)
    local active = slot==self.cursor
    local dy = active and math.floor(math.sin(math.min(self.time*14,math.pi))*6) or 0
    translucent(self.dim or open and not active)
    self:drawIcon(game,slot,x,y-dy,active)
    translucent(false)
    if slot==8 then
      -- A small plus distinguishes the port's wrench from Options.
      local bx,by=x+28,y+12-dy
      g.setColor(41/255,90/255,148/255)
      g.rectangle("fill",bx+1,by,9,11)
      g.rectangle("fill",bx,by+1,11,9)
      g.setColor(49/255,132/255,222/255)
      g.rectangle("fill",bx+1,by+1,9,9)
      g.setColor(1,1,1)
      g.rectangle("fill",bx+2,by+4,7,3)
      g.rectangle("fill",bx+4,by+2,3,7)
    end
    font:draw(icon.caption,x+20,y+26,label)
  end
  if self.contest then self.contest.draw(self,game) end
  -- RECOMP takes the place beside the Pokégear. The window then goes to the
  -- top right corner, where it is on the map too.
  if self.icons[8] and not self.contest then Menu.drawCaller(game,nil,1) else Menu.drawCaller(game,11,19) end
end

-- The registered items. A used one hops: cells 54 and animation 2 of 55.
-- With two screens they rest while the menu is open.
function Menu:drawItems(game)
  if not self.lower and game.dualScreen then return end
  local g,hop=love.graphics,game.itemHop
  for slot,id in ipairs(Registered.list(game.player)) do
    local top=40*slot-32
    self.buttons[slot==1 and 0 or 2](200,top)
    local icon,y=Inventory.icon(game.cart,id),0
    if hop and hop.slot==slot then
      if not self.hops then
        self.hops=assert(Animation.nanr(Art.member(game.cart,path,55)))
        self.hopCells=require("src.import.gen5.Cells").parse(Art.member(game.cart,path,54)).cells
      end
      local tick=math.floor((game.time-hop.start)*Movement.rate)
      if tick>=0 and tick<26 then y=self.hopCells[Animation.frame(self.hops,2,tick).cell_id+1].oams[1].y end
    end
    if icon then g.draw(icon,220,top+3+y) end
  end
end

local facing={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function canTalk(game)
  local p,world=game.player,game.world
  local d=facing[p.dir]
  if not d or not world then return false end
  local x,z=p.x+d[1],p.z+d[2]
  local f=game.follower
  if f and f.x==x and f.z==z then return true end
  if (world:tile(p.map,x,z) or 0)%256==128 then x,z=x+d[1],z+d[2] end
  for _,o in ipairs(world:objects(p.map)) do
    if o.x==x and o.z==z and o.script>0 and o.script<8800 then return true end
  end
  return false
end

-- The DS keeps a live touch menu below the overworld even outside Start.
-- Reuse the artwork until story scripts change the available applications.
local function lower(game)
  local p=game.player
  local menu=game.lowerMenu
  local gear=p.gear and not (game.events and game.events.pendingGear)
  local mask=(p.dex and 1 or 0)+(p.starter and 2 or 0)+(p.bag and 4 or 0)+(gear and 8 or 0)
    +(p.trainerCard and 16 or 0)+(p.canSave and 32 or 0)+(p.optionsButton and 64 or 0)
    +(p.map==UnionRoom.map and 128 or 0)+(Contest.layout(p) and 256 or Safari.layout(p) and 512 or 0)
  if not menu or menu.lower~=p or menu.mask~=mask then
    menu=Menu.new(game)
    if not gear and not menu.places then menu.icons[4]=nil end
    menu.cursor,menu.lower,menu.mask=nil,p,mask
    -- Reserve the extra RECOMP icon for the explicitly opened menu.
    menu.icons[8]=nil
    menu.check,menu.talk=game.dialogue:message(196,18),game.dialogue:message(196,17)
    menu.nextLabel,menu.rod=game.dialogue:message(196,23),game.dialogue:message(196,22)
    game.lowerMenu=menu
  end
  return menu
end

function Menu.drawLower(game)
  if Choices.shown(game) then return Choices.draw(game) end
  love.graphics.setColor(1,1,1,1)
  local menu=lower(game)
  menu.dim=not (game.events and game.events.menuGranted) and
    (game.dialog or game.unlock or (game.events and game.events.thread))
  menu.confirm=game.dialog and menu.nextLabel
    or game.fishing and (game.fishing.anim=="cast" and menu.rod or menu.nextLabel)
    or not menu.dim and canTalk(game) and menu.talk or menu.check
  local slot=game.unlock and game.unlock.slot
  local icon=slot and menu.icons[slot]
  if slot then menu.icons[slot]=nil end
  local machine,mine,dark=game.dowsing,nil,0
  if machine then mine,dark=machine:veil() end
  if mine then machine:draw(menu.confirm) else menu:draw(game) end
  if dark>0 then
    love.graphics.setColor(0,0,0,dark)
    love.graphics.rectangle("fill",0,0,256,192)
    love.graphics.setColor(1,1,1)
  end
  if slot then
    menu.icons[slot]=icon
    Menu.drawUnlock(game)
  end
  if game.prompt and not game.pages[1] and not game:isPrinting() then game.hud:yesNo(game.no) end
end

function Menu.touchLower(game,x,y)
  if game.fade or game.unlock or game.dialog or (game.events and game.events.thread) then return end
  local icon
  local machine=game.dowsing
  if machine and (machine.shade or machine:touch(x,y)) then return end
  for slot in pairs(not machine and lower(game).icons or {}) do
    local left,top=position(slot)
    if x>=left-8 and x<left+52 and y>=top and y<top+40 then icon=true end
  end
  local check,shoes=x>=168 and y>=144,x>=184 and y>=86 and y<134
  local item=not machine and Registered.hit(game.player,x,y)
  local m=game.motion
  if m then
    -- Finish the step, not the whole walk, and then do it.
    if (icon or check or shoes or item) and not m.update and m.dest and not m.dest.warp then
      game.route,game.lowerTap=nil,{x,y}
    end
  elseif check then return game:action("z")
  elseif item then return Registered.use(game,item)
  elseif shoes then
    local menu=lower(game)
    local icons=menu.icons
    if machine then menu.icons={} end
    menu:pointer(game,x,y)
    menu.icons=icons
  elseif icon then
    game:action("escape")
    if game.menu then game.menu:pointer(game,x,y) end
  end
end
return Menu
