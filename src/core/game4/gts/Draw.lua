-- src/gts/gts_main_menu.c:310, src/gts/gts_summary.c:220, src/gts/gts_wanted.c:182
local Art = require("src.core.game4.UiArt")
local Forms = require("src.core.game4.Forms")
local Shiny = require("src.core.game4.battle.Shiny")
local Draw = {}
local floor = math.floor
local white = {color={1,1,1},shadow={.5,.5,.5}}
local tints = {{color={.19,.32,.9},shadow={.6,.75,1}},{color={.93,.25,.25},shadow={1,.68,.62}}}

Draw.sets={main={21,22,23,10,stride=1,own=true},room={43,44,45,9,stride=1,own=true}}

-- What is behind a screen: the palette of its color, and layers of tiles, map
-- and palette.
Draw.art={menu={4,{16,38,4},{16,39,4}},empty={4,{16,38,4}},detail={8,{20,28,8}},offer={1,{12,26,1}},form={3},
  grid={2,{13,38,2},{13,27,2}},room={5,{17,40,5}},plate={nil,{18,41,5}},counter={nil,{18,42,5}}}
Draw.formLayer={14,29,3}
function Draw.lit(i,found) return i>1 or found end
function Draw:backdrop(name)
  local art=self.art[name]
  if art[1] then self.kit:back(art[1]) end
  for i=2,3 do
    if art[i] then love.graphics.draw(self.kit:layer(unpack(art[i]))) end
  end
end

function Draw:put(text,x,y,light,align)
  if light then white.align=align end
  self.kit.ui.normal:draw(text,x,y,light and white or align and {align=align} or nil)
end
function Draw:sex(gender,x,y)
  if gender==1 or gender==2 then self.kit.ui.normal:draw(self:text(124+gender),x,y,tints[gender]) end
end

local function cut(text,count)
  while count>0 and (text:byte(count+1) or 0)>=128 and text:byte(count+1)<192 do count=count-1 end
  return text:sub(1,count)
end

function Draw:speech()
  local words=self.words
  if words then
    local settings=self.player.settings
    local frame=settings and settings[6] or 0
    local text=cut(words.text,math.min(#words.text,self.shown))
    local scene=self.scene
    local short=scene and not scene.swap and #self.game.hud.font:wrap(words.text,216)==1
    if short then self.game.hud:line(text,frame) else self.game.hud:message(text,frame) end
    if words.waits then self.game.hud:arrow(self.tick/30,frame) end
    if self.busy then
      self.icons=self.icons or {}
      local i=floor(self.tick/16)%8
      self.icons[i]=self.icons[i] or Art.tiles(self.cart,"a/0/3/8",23,26+frame,2,2,{first=4*i})
      love.graphics.setColor(1,1,1)
      love.graphics.draw(self.icons[i],240,168)
    end
  end
  local menu=self.menu
  if menu then
    self.game.hud:window(152,menu.top,96,16*#menu)
    for i,row in ipairs(menu) do
      if i==menu.at then self:put("‣",153,menu.top+16*i-16) end
      self:put(row,164,menu.top+16*i-16)
    end
  end
  local q=self.question
  if q then
    self.buttons=self.buttons or {}
    love.graphics.setColor(1,1,1)
    for i=0,1 do
      local id=2+i*2+(not q.dim and (i==1)==q.no and 1 or 0)
      self.buttons[id]=self.buttons[id] or Art.screen(self.cart,"a/1/5/2",1,id,0,{bank=-i})
      love.graphics.draw(self.buttons[id],200,80+32*i)
    end
  end
end

-- src/gts/gts_summary.c:176
function Draw:plate(caption)
  local kit=self.kit
  self:backdrop("plate")
  kit:sprite("room",42,55,168,{tick=self.tick/2})
  local y=152
  for line in self:text(caption):gmatch("[^\r\n]+") do
    self:put(line,104,y)
    y=y+16
  end
end

function Draw:menuPage(page)
  local kit=self.kit
  self:backdrop("menu")
  self:put(self:text(39),16,10,true)
  for i,id in ipairs(page.rows) do kit:print(self:text(id),72,8+40*i,4,1,10,9,nil,4) end
  kit:sprite("main",43,128,16+40*page.at,{tick=self.tick/2})
end

-- shown is what a search answers, or one of this game's own Pokémon.
function Draw:sheet(mon)
  local shown={species=mon.species,level=mon.level,gender=mon.gender,form=mon.form or 0,nickname=mon.nickname,ot=mon.ot,
    item=mon.item or 0,shiny=mon.shiny,pid=mon.pid}
  return shown
end
function Draw:own(mon)
  local built=require("src.core.game4.battle.Roster").mon(self.cart,mon)
  return self:sheet({species=mon.species,level=mon.level,gender=({[0]=1,2,3})[built.gender] or 3,form=Forms.of(mon),
    nickname=mon.nickname,ot=mon.ot or self.player.name,item=mon.item,shiny=Shiny.of(self.player,mon),pid=mon.pid})
end

-- src/gts/gts_wanted.c:744
function Draw:range(min,max)
  if min==1 and max==100 then return self:text(159) end
  if max==100 and min%10==0 then return self:text(min==100 and 139 or 129+min/10) end
  if min==1 and max==9 then return self:text(129) end
  if min%10==1 and max==min+9 then return self:text(159+max/10) end
  return min.."-"..max
end

function Draw:detail4(page)
  local g,mon=love.graphics,page.mon
  self:backdrop("detail")
  self:put(mon.nickname or self:species(mon.species),8,8)
  self:sex(mon.gender,72,8)
  self:put(self:text(106),88,8)
  self:put(tostring(mon.level),112,8)
  self:put(self:text(59),8,32,true)
  self:put(self:species(mon.species),64,32)
  self:put(self:text(180),8,56,true)
  self:put(mon.ot or "",64,56)
  self:put(self:text(73),8,80,true)
  self:put(self:item(mon.item),64,80)
  self:put(self:text(49),8,104,true)
  self:put(page.trainer or "",88,104)
  local want=page.wanted
  if want then
    self:put(self:text(101),8,128,true)
    self:put(self:species(want.species),8,144)
    self:sex(want.gender,72,144)
    self:put(self:range(want.min,want.max),88,144)
  end
  g.setColor(1,1,1)
  self:portrait(mon,168,18)
end

function Draw:portrait(mon,x,y)
  love.graphics.draw(self.kit:picture(mon.species,mon.form,false,mon.gender==2,mon.shiny,1,mon.pid),x,y)
end

-- src/gts/gts_search_result.c:488
function Draw:counter(page)
  local g,want=love.graphics,page.wanted
  g.push()
  g.translate(0,32)
  self:lobby(page.at)
  g.pop()
  self:backdrop("counter")
  self:put(self:text(77),8,8,true)
  self:put(self:species(want.species),16,24)
  self:sex(want.gender,89,24)
  self:put(self:range(want.min,want.max),120,24)
  self:put(self:text(88),60,168,true,"center")
  self:put(self:text(109),188,168,true,"center")
end

-- The row for the country is left out, and the button for what was found has a
-- color of its own (src/gts/gts_select_mon.c:483).
local function edited(bank)
  return function(col,row,entry,source)
    if row>=15 and row<=20 then return source[(row==15 and 1 or 21)*source.w+31] end
    if col>=18 and row>=2 and row<=5 then return entry%4096+4096*bank end
  end
end

-- src/gts/gts_search.c:712
function Draw:form(page)
  local g,kit,want=love.graphics,self.kit,page.wanted
  self:backdrop("form")
  local tiles,map,pal=unpack(self.formLayer)
  g.draw(kit:layer(tiles,map,pal,{key=page.found and "found" or "none",at=edited(page.found and 0 or 2)}))
  for i,id in ipairs({61,63,65}) do self:put(self:text(id),8,40*i-32,true) end
  if want.species then self:put(self:species(want.species),16,24) end
  if want.gender==0 then self:put(self:text(173),16,64) else self:sex(want.gender,16,64) end
  self:put(self:range(want.min,want.max),16,104)
  for i,id in ipairs({69,67,238}) do
    kit.ui.bold:draw(self:text(id),176,40*i-16,self.lit(i,page.found) and {color=white.color,shadow=white.shadow} or nil)
  end
  -- src/gts/gts_search.c:128
  local x,y=page.at<4 and 0 or 192,page.at<4 and 40*page.at-40 or 40*page.at-168
  if not self.selector then kit:sprite("main",page.at<4 and 45 or 46,x,y,{tick=self.tick/2}) end
end

-- src/gts/gts_wanted.c:555
function Draw:offer(page)
  local want,mon=page.wanted,page.mon
  self:backdrop("offer")
  self:put(self:text(101),16,24,true)
  if want.species then self:put(self:species(want.species),24,40) end
  if want.gender and want.gender>0 then self:sex(want.gender,94,40) end
  if want.min then self:put(self:range(want.min,want.max),111,56,false,"right") end
  self:put(self:text(104),16,88,true)
  self:put(mon.nickname or self:species(mon.species),24,104)
  self:sex(mon.gender,94,104)
  self:put(self:text(108,{false,false,false,tostring(mon.level)}),111,120,false,"right")
end

function Draw:shut(level)
  if level<=0 then return end
  local g=love.graphics
  g.setColor(0,0,0,math.min(16,level)/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function Draw:upperScreen()
  local scene=self.scene
  if scene and scene.upper then scene.upper(self,scene) else self:lobby() end
  if scene and scene.caption then self:plate(scene.caption) end
  self:shut(scene and scene.swap and self.dark or self.high)
end
function Draw:lowerScreen()
  local scene=self.scene
  if scene and scene.lower then
    scene.lower(self,scene)
    if self.selector then
      -- src/gts/gts_select_mon.c:535
      love.graphics.setColor(1,1,1,9/16)
      love.graphics.rectangle("fill",0,0,256,192)
      love.graphics.setColor(1,1,1)
      self:selection()
    end
  else
    self:backdrop("empty")
  end
  self:speech()
  self:shut(self.dark)
end

function Draw:draw()
  local g,game,sub=love.graphics,self.game,self.detail
  g.setColor(1,1,1)
  if sub then
    if game.dualScreen and sub.pointer then game:screen(1) end
    return sub:draw()
  end
  if self:dual() then
    game:screen(1)
    self:upperScreen()
    game:screen(2)
    self:lowerScreen()
  elseif self.view==1 then
    self:upperScreen()
    self:speech()
  else self:lowerScreen() end
  g.setColor(1,1,1)
end

return Draw
