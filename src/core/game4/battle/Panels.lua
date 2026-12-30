local Art = require("src.core.game4.UiArt")
local DSArt = require("src.mods.DSArt")
local Inventory = require("src.core.game4.Inventory")
local Widgets = require("src.core.game4.battle.Widgets")
local Panels = require("src.core.game4.battle.PanelInput")
local Shiny = require("src.core.game4.battle.Shiny")
local BallCapsules = require("src.core.game4.BallCapsules")
local bag, party = "a/0/7/7", "a/0/7/1"
local hpInks = {9*16+1, 9*16+3, 9*16+5}
local floor = math.floor
local buttons = Panels.buttons
local pocketButtons=buttons.bag
local white = {color={1,1,1},shadow={0.24,0.24,0.24}}
local centered = {align="center",color=white.color,shadow=white.shadow}
local labels = {{0,1},{7},{2,3},{6}}
local stats = {"attack","defense","specialAttack","specialDefense","speed"}
local pocketIndices={0,2,1,3}
local partyBase={party=0,shift=18,summary=4,moves=2,detail=6,restore=8,learn=10,forget=14}
-- The four small buttons with the moves, and where the cursor is around them.
local tabs={{11,19},{16,19},{11,21},{16,21}}
local tabCursors={{84,149,48,24},{124,149,48,24},{84,165,48,24},{124,165,48,24}}
local bagBase={bag=0,pocket=1024,item=2048}

local function bagScreen(self)
  local map = Widgets.map(self.cart,bag,0,bagBase[self.page])
  if self.page=="bag" then
    for i,slot in ipairs(pocketIndices) do
      local x,y = pocketButtons[i][1]/8,pocketButtons[i][2]/8
      map:copy(1,0,0,16,9,x,y,0)
      map:copy(1,20,47+4*slot,4,4,x+6,y)
    end
    map:copy(1,0,self.used and 27 or 42,26,5,0,19,self.used and 3 or 5)
  elseif self.page=="pocket" then
    for i=0,5 do
      local filled=self:_available(i+1)
      map:copy(1,16,filled and 0 or 18,16,6,i%2*16,1+floor(i/2)*6,filled and 8+pocketIndices[self.pocket] or 5)
    end
    local single=self.sheets==1
    map:copy(1,single and 15 or 0,47,5,5,0,19,single and 5 or 2)
    map:copy(1,single and 15 or 0,52,5,5,5,19,single and 5 or 2)
  else
    map:copy(1,0,27,26,5,0,19,8+pocketIndices[self.pocket])
  end
  map:copy(1,0,57,5,5,27,19,2)
  return map:render(2,3,true)
end

local function drawItem(self,ui,id,x,y)
  local icon=Inventory.icon(self.cart,id)
  if icon then love.graphics.draw(icon,x,y) end
  ui.normal:draw(Inventory.name(self.cart,id) or "",x+34,y-2,white)
  ui.normal:draw("x"..Inventory.count(self.player,id),x+100,y+14,
    {align="right",color=white.color,shadow=white.shadow})
end

-- On the screens of a battle the cursor goes away while they are touched.
local function pointer(self,ui,rect)
  if not (self.battle and self.battle.touch) then
    ui:cursor(rect or buttons[self.page][self.cursor],self.time,self.battle~=nil)
  end
end

local function drawBag(self,ui)
  if self.page=="bag" then
    for i,label in ipairs(labels) do
      local x,y = pocketButtons[i][1]+64,pocketButtons[i][2]+(#label==1 and 39 or 31)
      ui.bold:draw(ui.text:message(5,label[1]),x,y,centered)
      if label[2] then ui.bold:draw(ui.text:message(5,label[2]),x,y+16,centered) end
    end
    if self.used then
      local icon=Inventory.icon(self.cart,self.used)
      if icon then love.graphics.draw(icon,8,162) end
      ui.bold:draw(ui.text:message(5,8),40,165,white)
    end
  elseif self.page=="pocket" then
    local label=labels[self.pocket]
    for i,id in ipairs(label) do
      ui.normal:draw(ui.text:message(5,id),126,148+i*16-(#label-1)*8,{align="center"})
    end
    ui.normal:draw(self.sheet.."/"..self.sheets,188,164,{align="center"})
    for i=1,6 do
      local item=self.items[6*(self.sheet-1)+i]
      if item then drawItem(self,ui,item,buttons.pocket[i][1]+8,buttons.pocket[i][2]+8) end
    end
  else
    local item=self.item
    local icon=Inventory.icon(self.cart,item)
    if icon then love.graphics.draw(icon,24,23) end
    ui.bold:draw(Inventory.name(self.cart,item) or "",64,32)
    ui.normal:draw("x"..Inventory.count(self.player,item),228,32,{align="right"})
    local lines=ui.normal:wrap(Inventory.description(self.cart,item) or "",228)
    ui.normal:draw(table.concat(lines,"\n",1,math.min(4,#lines)),24,65)
    ui.bold:draw(ui.text:message(5,31),104,164,centered)
  end
  pointer(self,ui)
end

local function partyScreen(self)
  local base=partyBase[self.page]
  local map=Widgets.map(self.cart,party,base+1)
  if self.page=="party" then
    for i=0,5 do
      local mon=self.mons[i+1]
      -- The first places are those of the ones that are out.
      local battle=self.battle
      local active=mon and (i==0 or i==1 and battle and battle.double and (not battle.partner or battle.frontier))
      local x,y=i%2*16,floor(i/2)*6+i%2
      map:copy(20,active and 0 or 16,mon and 0 or 18,16,6,x,y,mon and (mon.hp==0 and not mon.egg and 2 or self.theirs[i+1] and 1) or nil)
      if mon and mon.egg then
        -- Replace the HP bar with the adjacent background tiles.
        for col=6,14 do map:copy(20,21,2,1,2,x+col,y+2) end
      end
    end
    if self.forced then map:copy(20,26,39,5,5,27,19) end
  elseif self.page=="summary" or self.page=="moves" then
    local arrow=self:_beside(1) and 0 or 15
    map:copy(20,arrow,49,5,5,0,19)
    map:copy(20,arrow,54,5,5,5,19)
  elseif self.page=="shift" and self.mon.egg then
    map:copy(20,13,44,13,5,0,19)
    map:copy(20,13,44,13,5,13,19)
  elseif self.page=="detail" then
    for i,at in ipairs(tabs) do map:copy(20,i==self.moveSlot and 10 or 0,59,5,2,at[1],at[2]) end
  end
  if self.page=="moves" or self.page=="restore" then
    for i=0,3 do
      local empty=not self.mon.moves[i+1]
      map:copy(21,empty and 16 or 0,empty and 57 or 51,16,6,i%2*16,6+floor(i/2)*6)
    end
  end
  return map:render(22,23)
end

local function partyName(self,ui,mon,x,y,width)
  local center=self.page=="shift"
  local normal=self.page~="party" and not center
  local font=normal and ui.normal or ui.bold
  local name=ui:species(mon)
  local gender=Widgets.gender(mon)
  local symbol=gender and ui.text:message(6,16+gender)
  local sw=symbol and ui.normal:width(symbol) or 0
  local right=x+width
  if center then
    local w=font:width(name)+sw+(symbol and 8 or 0)
    x=x+floor((width-w)/2)
    right=x+w
  end
  font:draw(name,x,y,normal and self.summaryInk or self.partyInk)
  if symbol then
    local index=9*16+10+gender*2
    ui.normal:draw(symbol,right-sw,y+(center and 1 or 0),
      {color=self.partyColors[index],shadow=self.partyColors[index+1]})
  end
end

-- What is asked, in the window below.
local function ask(self,ui,id)
  local frame=self.player.settings and self.player.settings[6] or 0
  ui:partyMessage(ui.text:message(6,id,nil,true),frame,22,2,self.promptInk)
end

local function drawParty(self,ui)
  for i,mon in pairs(self.mons) do
    local x,y=buttons.party[i][1],buttons.party[i][2]
    ui:icon(mon,x,y,self.time)
    if self.battle then
      BallCapsules.held(self.cart,self.records[i],x+24,y+24)
      BallCapsules.mark(self.cart,self.records[i],x+32,y+24)
    end
    partyName(self,ui,mon,x+32,y+7,88)
    if not mon.egg then
      Widgets.partyBar(x+64,y+25,mon,self.partyColors,hpInks)
      if mon.status or mon.hp==0 then ui:status(mon,x+8,y+32)
      elseif DSArt.level(mon,"party") then
        for n=0,1 do love.graphics.draw(ui.numbers,ui.digits[11+n],x+8+n*8,y+32) end
        ui:number(mon.level,x+24,y+32)
      end
      ui:number(mon.hp,x+80,y+32,true)
      love.graphics.draw(ui.numbers,ui.digits[10],x+80,y+32)
      ui:number(mon.maxHp,x+88,y+32)
    end
  end
  ask(self,ui,self.medicine and 7 or 6)
  pointer(self,ui)
end

local function summary(self,ui,mon)
  local base = mon.growth.u32(4*mon.level)
  local target = mon.growth.u32(4*math.min(100,mon.level+1))
  local xp = mon.experience or base
  if DSArt.level(mon,"summary") then
    ui.normal:draw(ui.text:message(6,23),8,32,self.summaryInk)
    ui.normal:draw(tostring(mon.level),40,32,self.summaryInk)
  end
  ui.normal:draw(ui.text:message(6,25),8,48,white)
  ui.normal:draw(tostring(target-xp),147,48,{align="right"})
  ui:expBar(80,66,64,xp-base,target-base)
  ui.normal:draw(ui.text:message(6,28),168,32,self.summaryInk)
  local slash=ui.text:message(6,31)
  local middle=220-floor(ui.normal:width(slash)/2)
  ui.normal:draw(tostring(mon.hp),middle,32,{align="right"})
  ui.normal:draw(slash..mon.maxHp,middle,32)
  Widgets.partyBar(200,49,mon,self.partyColors,hpInks)
  for i,key in ipairs(stats) do
    ui.normal:draw(ui.text:message(6,30+i*2),166,40+i*16,white)
    ui.normal:draw(tostring(mon[key]),248,40+i*16,{align="right"})
  end
  local ability = mon.bornAbility or mon.ability
  ui.normal:draw(ui.text:message(720,ability) or "",8,72,white)
  local lines = ui.normal:wrap(ui.text:message(722,ability,nil,true) or "",140)
  ui.normal:draw(table.concat(lines,"\n",1,math.min(2,#lines)),8,88)
  local held=self.records[self.selected].item
  if self.battle then BallCapsules.held(self.cart,self.records[self.selected],20,132) end
  ui.normal:draw(held and Inventory.name(self.cart,held) or ui.text:message(6,20),32,128,white)
end

local function details(self,ui)
  local mon = self.mon
  local worn = self.battle and self.records[self.selected]
  if self.page=="shift" then
    ui:icon(mon,112,56,self.time)
    BallCapsules.held(self.cart,worn,136,80)
    BallCapsules.mark(self.cart,worn,144,80)
    partyName(self,ui,mon,80,39,96)
    local ink={align="center",color=self.partyInk.color,shadow=self.partyInk.shadow}
    ui.bold:draw(ui.text:message(6,15),128,101,ink)
    if not mon.egg then
      ui.bold:draw(ui.text:message(6,18),52,165,ink)
      ui.bold:draw(ui.text:message(6,19),156,165,ink)
    end
    pointer(self,ui)
    return
  end
  ui:icon(mon,4,0,self.time)
  BallCapsules.held(self.cart,worn,32,20)
  BallCapsules.mark(self.cart,worn,40,20)
  ui:status(mon,186,16)
  partyName(self,ui,mon,40,8,72)
  ui:typeIcon(mon.primary,114,8)
  if mon.secondary~=mon.primary then ui:typeIcon(mon.secondary,148,8) end
  -- Only the summary outside battle marks shiny Pokémon. It is made with just
  -- the record, so its owner has to be told.
  if self.owner and not mon.egg and Shiny.of(self.owner,mon) then
    ui.star=ui.star or Shiny.star(self.cart)
    love.graphics.draw(ui.star,244,10)
  end
  if self.page=="forget" or self.page=="detail" then
    local move=self.page=="detail" and mon.moves[self.moveSlot] or mon.moves[self.forget] or self.newMove
    local p=move.power>0 and tostring(move.power) or "---"
    local accuracy=move.accuracy>0 and tostring(move.accuracy) or "---"
    ui.bold:draw(ui:move(move),32,40,white)
    ui:typeIcon(move.type,120,40)
    ui.normal:draw(ui.text:message(6,14),160,40,white)
    ui.normal:draw((mon.pp[move.key] or move.maxPP).."/"..move.maxPP,224,40,
      {align="right",color=white.color,shadow=white.shadow})
    ui.normal:draw(ui.text:message(6,53),8,64,white)
    ui:categoryIcon(move.category,8,80)
    ui.normal:draw(ui.text:message(6,move.category==0 and 54 or move.category==1 and 56 or 55),48,80)
    ui.normal:draw(ui.text:message(6,48),10,105,white)
    ui.normal:draw(p,103,105,{align="right"})
    ui.normal:draw(ui.text:message(6,51),10,129,white)
    ui.normal:draw(accuracy,103,129,{align="right"})
    local lines=ui.normal:wrap(ui.text:message(749,move.id,nil,true) or "",120)
    ui.normal:draw(table.concat(lines,"\n",1,math.min(5,#lines)),128,63)
    if self.page=="detail" then return pointer(self,ui,tabCursors[self.cursor]) end
    ui.bold:draw(ui.text:message(6,58),104,164,centered)
    pointer(self,ui)
    return
  end
  if self.page == "summary" then
    summary(self,ui,mon)
  else
    for i=1,self.newMove and 5 or #mon.moves do
      local move=mon.moves[i] or self.newMove
      local x,y = buttons.learn[i][1],buttons.learn[i][2]
      ui.bold:draw(ui:move(move),x+64,y+5,centered)
      ui:typeIcon(move.type,x+12,y+23)
      ui.normal:draw(("%s %d/%d"):format(ui.text:message(6,14),mon.pp[move.key] or move.maxPP,move.maxPP),x+58,y+23,white)
    end
  end
  if self.page=="summary" or self.page=="moves" then
    ui.bold:draw(ui.text:message(6,self.page == "summary" and 19 or 18),148,164,centered)
  elseif self.page=="restore" and self.medicine~=40 and self.medicine~=41 then ask(self,ui,94) end
  if not (self.page=="restore" and self.rise) then pointer(self,ui) end
end

function Panels:draw()
  if not self.ui then
    self.ui=Widgets.new(self.cart)
    self.partyColors=Widgets.colors(self.cart,party,23)
    local c=self.partyColors
    self.partyInk={color=c[9*16+7],shadow=c[9*16+8]}
    local prompt=Widgets.colors(self.cart,"a/0/1/6",8)
    self.promptInk={color=prompt[1],shadow=prompt[2]}
    self.summaryInk={color=prompt[15],shadow=prompt[7]}
    local pal=self.cart:member(party,23)
    local offset=40+9*32
    pal=pal:sub(1,42)..pal:sub(offset+31,offset+32)..pal:sub(offset+29,offset+30)..pal:sub(47)
    self.ui.numbers=Art.tiles(self.cart,"a/0/1/6",5,pal,23,1)
  end
  local g,ui,page=love.graphics,self.ui,self.page
  local base=partyBase[page]
  local key=page..":"..self.selected..":"..(self.pocket or 0)..":"..(self.sheet or 0)..":"..self.moveSlot
  if not self.screens[key] then
    if base then
      self.screens[key]={Widgets.map(self.cart,party,base):render(22,23,true),partyScreen(self)}
    else self.screens[key]={bagScreen(self)} end
  end
  g.setColor(1,1,1)
  for _,image in ipairs(self.screens[key]) do g.draw(image) end
  if not base then drawBag(self,ui)
  elseif page=="party" then drawParty(self,ui)
  else details(self,ui) end
  if self.notice then
    local hud=self.battle and self.battle.hud
    local bank=self.bank or base and 6 or 5
    if hud then hud:message(ui.text:message(bank,self.notice,(self.named or self.mon or {}).name)) end
  end
end

return Panels
