-- English Black, ov094/btlv_input.c. The touch display shows full screen
-- maps. A single display crops the same maps at the seams of the buttons.
local DSArt = require("src.mods.DSArt")
local DSHooks = require("src.mods.DSHooks")
local UiArt = require("src.core.game4.UiArt")
local Clock = require("src.core.game5.Clock")
local Message = require("src.core.game5.battle.Message")
local Motion = require("src.core.game5.battle.Motion")
local Animation = require("src.import.gen5.Animation")
local Tutorial = require("src.core.game5.battle.Tutorial")
local Panel = require("src.core.game5.battle.BattlePanel")
local Controls = {}
Controls.__index = Controls
local battle = "a/0/1/1"
local icons = "a/0/8/3"
local party = "a/0/7/6"
local bag = "a/0/9/9"
local white, black = {1,1,1}, {0,0,0}
local function text(font,s,x,y,align,color)
  font:draw(s,x,y,{align=align,color=color or white,shadow=black})
end

function Controls.new(view,cart)
  return setmetatable({view=view,cart=cart,quads={},icons={},panels={},types={}},Controls)
end

function Controls:drawPart(img,x,y,w,h,dx,dy,dw,dh,opacity)
  local source=self.quads[img]
  if not source then source={} self.quads[img]=source end
  local key=("%d/%d/%d/%d"):format(x,y,w,h)
  if not source[key] then source[key]=love.graphics.newQuad(x,y,w,h,img:getDimensions()) end
  love.graphics.setColor(1,1,1,opacity or 1)
  love.graphics.draw(img,source[key],dx,dy,0,(dw or w)/w,(dh or h)/h)
end

function Controls:cursor(x,y,w,h)
  local g=love.graphics
  self.corner=self.corner or UiArt.tiles(self.cart,battle,119,116,2,2,{palette=4})
  g.setColor(white)
  g.draw(self.corner,x,y)
  g.draw(self.corner,x+w,y,0,-1,1)
  g.draw(self.corner,x,y+h,0,1,-1)
  g.draw(self.corner,x+w,y+h,0,-1,-1)
end

-- The message window uses BG1 tiles 89, palette 90 and fill index 12.
-- BMP_WIN_Create(1,1,19,30,4,...) in ov093/btlv_scu.c.
function Controls:message(line,translucent,age,alpha)
  self.frame=self.frame or UiArt.tiles(self.cart,battle,89,90,8,1)
  alpha=alpha or 1
  local opacity=alpha*(translucent and 9/16 or 1)
  self:drawPart(self.frame,8,0,8,8,0,144,256,8,opacity)
  self:drawPart(self.frame,24,0,8,8,0,152,256,32,opacity)
  self:drawPart(self.frame,48,0,8,8,0,184,256,8,opacity)
  local lines=self.view.font:wrap(line,240)
  if #lines>2 then lines=self.view.font:wrap(line:gsub("%s+"," "),240) end
  local rate=Message.rate(self.view.battle.p.speed)
  local remaining=age and (age<0 and 0 or math.floor(age*rate+1e-6)+1)
  for i,s in ipairs(lines) do
    -- Wrap first so a partially printed word never jumps between rows.
    if remaining then
      local last=0
      for at in s:gmatch("[\1-\127\194-\244][\128-\191]*()") do
        if remaining<=0 then break end
        last,remaining=at-1,remaining-1
      end
      s=s:sub(1,last)
    end
    self.view.font:draw(s,8,152+16*(i-1),{color={1,1,1,alpha},shadow=translucent and {0.42,0.42,0.42,alpha} or black})
  end
end

-- BTLV_SCU_StepBallWindowOpen and Refresh. The two bank-16 pages
-- use fixed tabs for gains, then right-align each new stat total.
local statOrder={1,2,3,5,6,4}
function Controls:stats(b,e)
  self.statFrame=self.statFrame or UiArt.tiles(self.cart,battle,221,214,8,1,{palette=3})
  local x,y=160,32
  local frame=self.statFrame
  self:drawPart(frame,30,0,1,1,x+8,y+8,80,96)
  self:drawPart(frame,24,0,8,8,x,y+8,8,96)
  self:drawPart(frame,32,0,8,8,x+88,y+8,8,96)
  for _,edge in ipairs({{0,y},{40,y+104}}) do
    self:drawPart(frame,edge[1],0,8,8,x,edge[2])
    self:drawPart(frame,edge[1]+8,0,8,8,x+8,edge[2],80,8)
    self:drawPart(frame,edge[1]+16,0,8,8,x+88,edge[2])
  end
  local line=b.data.text:get(16,e.page)
  local ink={color={8/31,8/31,8/31},shadow={22/31,22/31,22/31}}
  for label,tab,sign,slot in line:gmatch("([^\n{]+){bd%x+:(%d+)}(%+?){%x+:(%d+)}") do
    local i=tonumber(slot)+1
    local value=sign..e.values[statOrder[i]]
    local row=40+16*(i-1)
    local left=e.page==16 and 168+tonumber(tab) or 248-self.view.font:width(value)
    self.view.font:draw(label,168,row,ink)
    self.view.font:draw(value,left,row,ink)
  end
end

local function slot(i)
  return (i-1)%2*128, math.floor((i-1)/2)*48
end

function Controls.partyTap(x,y)
  local col=x<128 and 0 or 1
  local row=math.max(0,math.floor((y-8-8*col)/48))
  if x>=0 and x<256 and y>=0 and row<3 then return 1+col+2*row end
end

-- ov091/pokelist.c loads separate 32-pixel grid patterns on BG7 and BG3.
function Controls:partyTop()
  local g=love.graphics
  self.partyGrid=self.partyGrid or UiArt.screen(self.cart,party,14,19,5)
  g.setColor(black)
  g.rectangle("fill",0,0,256,192)
  g.setColor(white)
  g.draw(self.partyGrid,0,0)
end

local function partyArt(cart)
  return {
    grid=UiArt.screen(cart,party,15,20,6),
    slots=UiArt.screen(cart,party,12,18,6,{height=200}),
    selected=UiArt.screen(cart,party,12,18,6,{bank=1,width=128,height=56}),
    both=UiArt.screen(cart,party,12,18,6,{bank=-3,width=128,height=104}),
    bar=UiArt.cell(cart,icons,4,7,0,0,0,4),
    close=UiArt.cell(cart,icons,20,23,0,19,nil,4),
    back=UiArt.cell(cart,icons,20,23,1,19,nil,4),
    frame=UiArt.tiles(cart,"a/0/0/5",9,3,3,3),
    digits=require("src.core.game5.Font").new(cart,3)
  }
end

local hpColors={{{1,0.27,0.38},{0.82,0.13,0.22}},{{1,0.83,0.2},{1,0.58,0.12}},
  {{12/31,1,12/31},{3/31,24/31,4/31}}}

function Controls:icon(mon,x,y,step)
  if DSArt.icon(mon.id,mon,step,x,y) then return end
  local id=mon.egg and 650 or mon.id
  local img=self.icons[id]
  if not img then
    self.iconBank=self.iconBank or self.cart:member("menu_tables",0)
    img=UiArt.tiles(self.cart,"a/0/0/7",id*2+7,0,4,8,{palette=mon.egg and 1 or self.iconBank:byte(id+1)%16,
      ramp=not mon.egg and require("src.mods.DSSprites").monRamp(id) or nil})
    self.icons[id]=img
  end
  self:drawPart(img,0,32*step,32,32,x,y)
end

-- PLIST_PLATE_DrawMonInfo positions all labels relative to each 128x48
-- plate. The small digits use a dedicated font, including the Lv. glyph.
function Controls:party(p,cursor,time,prompt,entry,from)
  local g,b=love.graphics,self.view.battle
  self.partyArt=self.partyArt or partyArt(self.cart)
  local a=self.partyArt
  g.setColor(black)
  g.rectangle("fill",0,0,256,192)
  g.setColor(white)
  g.draw(a.grid,0,0)
  for i=1,6 do
    local mon=p.party[i]
    local x,y=slot(i)
    y=y+8+x/16
    if not mon then
      self:drawPart(a.slots,0,152,128,48,x,y)
    else
      local down=mon.hp==0 and not mon.egg
      if i==from then self:drawPart(i==cursor and a.both or a.slots,0,56,128,48,x,y)
      elseif i==cursor then self:drawPart(down and a.slots or a.selected,0,8,128,48,x,y)
      elseif down then self:drawPart(a.slots,128,64,128,48,x,y)
      else self:drawPart(a.slots,0,104,128,48,x,y) end
      local note
      if entry then
        local img,sx,sy,line=entry(i)
        if img then self:drawPart(img,sx,sy,128,48,x,y) end
        note=line
      end
      local step=(mon.egg or mon.hp>0) and math.floor(time*3)%2 or 0
      self:icon(mon,x+8,y-(i==cursor and 6*step or 0),step)
      text(self.view.font,b:label(mon),x+41,y+9)
      -- A line under the bar, or on a plate without one.
      if note then text(self.view.font,note,x+(prompt and 28 or 45),y+31) end
      if not mon.egg then
        if not note or prompt then a.bar(x+84,y+28) end
        local frac=mon.hp/mon.maxHp
        local pair=hpColors[frac<=0.2 and 1 or frac<=0.5 and 2 or 3]
        for row,color in ipairs(note and not prompt and {} or pair) do
          g.setColor(color)
          g.rectangle("fill",x+61,y+26+row,math.max(mon.hp>0 and 1 or 0,math.floor(frac*48)),1)
        end
        if b.data:personal(mon.id).genderRatio~=255 then
          text(self.view.font,b:msg(157,7+(mon.gender or 0)),x+105,y+9,nil,
            mon.gender==1 and {1,0.3,0.4} or {0,0.9,1})
        end
        if not (note and prompt) and DSArt.level(mon,"party") then text(a.digits,b:msg(157,2,mon.level),x+9,y+35) end
        if not note then
          text(a.digits,tostring(mon.hp),x+81,y+35,"right")
          text(a.digits,b:msg(157,6),x+82,y+35)
          text(a.digits,tostring(mon.maxHp),x+91,y+35)
        end
      end
    end
  end
  g.setColor(black)
  g.rectangle("fill",184,168,72,24)
  for row=1,13 do
    local v=(row<12 and 13-row or 14-row)/31
    g.setColor(v,v,v)
    g.rectangle("fill",184,168+row,72,1)
  end
  g.setColor(white)
  if entry and not prompt then return end
  a.close(196,168)
  a.back(224,168)
  for row=0,3 do
    local sy=row==0 and 0 or row==3 and 16 or 8
    self:drawPart(a.frame,0,sy,8,8,0,160+8*row)
    self:drawPart(a.frame,8,sy,8,8,8,160+8*row,168,8)
    self:drawPart(a.frame,16,sy,8,8,176,160+8*row)
  end
  self.view.font:draw(prompt or b:msg(157,9),9,169,{color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}})
end

-- Top-left corners and sizes in ov095's gBtlvScdActionRegionsA.
-- Index 5 is the Triple-battle Shift action shown when b.canShift is true.
local actions={{0,24,256,120},{0,144,80,48},{176,144,80,48},{88,152,80,40},{88,2,80,22}}
local shift={182,128,74,28}
local function commandRegions(b,dual)
  if dual then return actions end
  return Motion.isMulti(b) and Panel.row or Panel.regions
end

local function loadBalls()
  local ok,Balls=pcall(require,"src.core.game5.battle.Balls")
  return ok and Balls or nil
end
local function loadInventory()
  local ok,Inventory=pcall(require,"src.core.game5.Inventory")
  return ok and Inventory or nil
end
function Controls:loadActions()
  -- The affine Poké Ball on BG7 stores rows linearly. BG4 and BG5 are
  -- regular text backgrounds composed of 256 x 256 screen blocks.
  self.main=self.main or UiArt.screen(self.cart,battle,91,104,92,{blocks=true,width=512,height=384})
  self.actions=self.actions or UiArt.screen(self.cart,battle,91,93,92,{blocks=true,width=512})
end

-- The two six-slot rows use cells 0..3 and 4..7 of the common object bank.
-- The top screen uses a larger set while the trainer introduces a party.
function Controls:trainerBalls(b,back,age)
  self.large=self.large or {}
  self.ballTracks=self.ballTracks or Animation.nanr(UiArt.member(self.cart,battle,192))
  local function marker(id,x,y)
    local draw=self.large[id] or UiArt.cell(self.cart,battle,189,191,id,190,0,2)
    self.large[id]=draw
    draw(x,y)
  end
  love.graphics.setColor(white)
  local t=age or (back and b.elapsed or b.age)
  marker(back and 26 or 25,Motion.partyBall(t,back,0),back and 120 or 48)
  for i=1,6 do
    local mon=(back and b.p.party or b.foes)[i]
    local x,moving=Motion.partyBall(t,back,i)
    local sequence=not mon and 9 or (moving and (back and 0 or 3) or 6)+(mon.hp==0 and 1 or 0)
    marker(Animation.frame(self.ballTracks,sequence,t*60).cell_id,x,back and 112 or 40)
  end
end

function Controls:partyBalls(b)
  self.markers=self.markers or {}
  for side=0,b.trainer and 1 or 0 do
    for i=1,6 do
      local mon=(side==0 and b.p.party or b.foes)[i]
      local id=side*4+(not mon and 3 or mon.hp==0 and 1 or 0)
      local draw=self.markers[id] or UiArt.cell(self.cart,battle,115,117,id,116)
      self.markers[id]=draw
      if side==0 then draw(72+16*i,136) else draw(156-8*i,b.mode=="commands" and 48 or 24) end
    end
  end
end

local function drawShiftButton(self,r,active)
  local g=love.graphics
  local x,y,w,h=r[1],r[2],r[3],r[4]
  g.setColor(0.10,0.34,0.44,0.96)
  g.rectangle("fill",x+1,y+1,w-2,h-2)
  g.setColor(0.65,0.88,0.96,0.95)
  g.rectangle("line",x+1,y+1,w-2,h-2)
  text(self.view.medium,"SHIFT",x+w/2,y+math.floor((h-12)/2),"center")
  if active then self:cursor(x,y,w,h) end
  g.setColor(white)
end

function Controls:commands(b,dual)
  self:loadActions()
  if dual then
    self:drawPart(self.main,0,0,256,192,0,0)
    self:drawPart(self.actions,0,0,256,192,0,0)
    self:partyBalls(b)
    if b.canShift then drawShiftButton(self,actions[5],b.showCursor and b.cursor==5) end
    if b.showCursor and actions[b.cursor] and b.cursor~=5 then self:cursor(unpack(actions[b.cursor])) end
    return
  end
  local regions=commandRegions(b,false)
  Panel.commands(self,regions,b.showCursor and b.cursor,b.facility)
  if regions==Panel.row then
    local right=b.canShift and shift[1] or 256
    love.graphics.setColor(0.05,0.07,0.12,0.85)
    love.graphics.rectangle("fill",0,142,right,18)
    text(self.view.medium,b:msg(15,69,b:label(b.hero)),right/2,144,"center")
  end
  if b.canShift then drawShiftButton(self,shift,b.showCursor and b.cursor==5) end
end

-- The four NSCR panels reference palette banks 9..12. The game replaces
-- each palette with the one for the selected move's type at runtime.
local typePal={[0]=194,[1]=200,[2]=203,[3]=201,[4]=202,[5]=206,[6]=205,[7]=207,[8]=209,
  [9]=195,[10]=196,[11]=198,[12]=197,[13]=199,[14]=208,[15]=204,[16]=210}
local typeBank={[0]=0,[1]=0,[2]=1,[3]=1,[4]=0,[5]=0,[6]=2,[7]=1,[8]=0,
  [9]=0,[10]=1,[11]=2,[12]=0,[13]=1,[14]=1,[15]=2,[16]=0}
function Controls:movePanel(kind)
  local id=typePal[kind] or 193
  if not self.panels[id] then
    local raw=self.cart:member(battle,111)
    -- Screen block 3 starts at (256,256). The button starts one tile row
    -- higher, so retain all four blocks and sample the first panel.
    self.panels[id]=UiArt.screen(self.cart,battle,91,raw,id,
      {blocks=true,width=384,height=272,bank=9})
  end
  return self.panels[id]
end

function Controls:moves(b,dual)
  self:loadActions()
  if dual then
    self:drawPart(self.main,256,192,256,192,0,0)
    self:drawPart(self.actions,256,0,256,192,0,0)
    self:partyBalls(b)
  else
    Panel.back(self)
  end
  local h=dual and 48 or 32
  for i=1,4 do
    local x,y=slot(i)
    y=dual and 32+y or 128+y*2/3
    local move=(b.learning or b.hero).moves[i]
    local entry=move and b:move(move.id)
    if dual then self:drawPart(self:movePanel(entry and entry.kind),256,224,128,48,x,y)
    else Panel.move(self,x,y,entry and typePal[entry.kind] or 193) end
    if entry then
      self.types[entry.kind]=self.types[entry.kind] or
        UiArt.tiles(self.cart,icons,34+entry.kind,33,4,2,{palette=typeBank[entry.kind]})
      text(dual and self.view.font or self.view.medium,entry.name,x+64,y+(dual and 10 or 1),"center")
      love.graphics.setColor(white)
      love.graphics.draw(self.types[entry.kind],x+(dual and 16 or 20),y+(dual and 24 or 13))
      local pp=b:msg(12,2,move.pp,b.data:pp(move))
      if dual then
        text(self.view.font,b:msg(12,1),x+51,y+26)
        text(self.view.font,pp,x+90,y+26,"center")
      else
        text(self.view.small,b:msg(12,1).." "..pp,x+58,y+15)
      end
    end
    if i==b.cursor and b.showCursor then self:cursor(x,y,128,h) end
  end
end

local function pickBounds(i,count,dual)
  local x=math.floor(256*(i-1)/count)
  return x,dual and 58 or 129,math.floor(256*i/count)-x,60
end

local function isAllyPick(b,mon)
  if not b or not mon then return false end
  if mon==b.hero then return true end
  if b.allies then
    for _,candidate in ipairs(b.allies) do if candidate==mon then return true end end
  end
  return false
end

local laneLabels={"L","C","R"}
local function pickTag(b,entry,ally)
  if b.mode=="ask" then return "" end
  if b.mode=="rotate" then return entry==b.allies[1] and "FRONT" or "BACK" end
  if b.mode=="shift" then
    local lane=type(entry)=="table" and (entry.slot or (b.lanes and b.lanes[entry])) or nil
    return lane and ("LANE "..(laneLabels[lane] or lane)) or "SHIFT"
  end
  local lane=b.lanes and b.lanes[entry]
  local prefix=ally and "ALLY" or "FOE"
  if b.format==2 and lane then return prefix.." "..(laneLabels[lane] or lane) end
  return prefix
end

-- Use the same positions and hit regions for one- and two-screen layouts.
function Controls:targets(b,dual)
  local g=love.graphics
  local header=b.mode=="rotate" and "ROTATE" or b.mode=="shift" and "SHIFT" or b.mode=="ask" and "" or "TARGET"
  if dual then
    g.setColor(0.08,0.12,0.16,0.92)
    g.rectangle("fill",0,36,256,18)
    text(self.view.small,header,128,40,"center")
  end
  for i,entry in ipairs(b.picks) do
    local x,y,w,h=pickBounds(i,#b.picks,dual)
    local mon=entry.hp and entry or entry.mon
    local ally=entry.side=="ally" or (mon and isAllyPick(b,mon))
    if b.mode=="rotate" or b.mode=="shift" or b.mode=="ask" then g.setColor(0.08,0.28,0.35)
    elseif ally then g.setColor(0.11,0.24,0.44)
    else g.setColor(0.39,0.13,0.16) end
    g.rectangle("fill",x+1,y+1,w-2,h-2)
    local label=entry.label or (mon and b:label(mon)) or ("Slot "..i)
    local nameFont=#b.picks>=4 and self.view.small or self.view.medium
    if #b.picks>=4 and #label>7 then label=label:sub(1,7) end
    text(self.view.small,pickTag(b,entry,ally),x+w/2,y+3,"center",{0.82,0.9,1})
    text(nameFont,label,x+w/2,y+16,"center")
    if mon and mon.maxHp and mon.maxHp>0 then
      text(self.view.small,mon.hp.."/"..mon.maxHp,x+w/2,y+33,"center")
      local frac=math.max(0,math.min(1,mon.hp/mon.maxHp))
      g.setColor(frac<=0.2 and {0.95,0.25,0.35} or frac<=0.5 and {0.95,0.8,0.2} or {0.2,0.8,0.5})
      g.rectangle("fill",x+10,y+48,math.floor((w-20)*frac),4)
    end
    if i==b.cursor then self:cursor(x,y,w,h) end
  end
  g.setColor(white)
end

function Controls:clock(b)
  local left=b.duel:left()
  if not left or b.mode=="message" or b.mode=="wait" or b.mode=="done" then return end
  text(self.view.small,("%d:%02d"):format(math.floor(left/60),left%60),128,4,"center")
end

function Controls:bag(b,dual,page)
  self.bagBg=self.bagBg or UiArt.screen(self.cart,bag,0,2,1)
  self.bagSlots=self.bagSlots or UiArt.screen(self.cart,bag,0,3,1,{blocks=true,width=512,height=448})
  self.ball=self.ball or UiArt.tiles(self.cart,"a/0/2/5",8,9,4,4)
  self.potion=self.potion or UiArt.tiles(self.cart,"a/0/2/5",24,25,4,4)
  self.ballIcons=self.ballIcons or {}
  local ballId=b.ballId or 4
  local function icon(id,default)
    if self.ballIcons[id] then return self.ballIcons[id] end
    local Inventory=loadInventory()
    local ok,tiles,palette=pcall(function()
      if Inventory and Inventory.icon then return Inventory.icon(self.cart,id) end
    end)
    self.ballIcons[id]=ok and tiles and palette and UiArt.tiles(self.cart,"a/0/2/5",tiles,palette,4,4) or default
    return self.ballIcons[id]
  end
  local ballIcon=icon(ballId,self.ball)
  local Balls=loadBalls()
  local itemId,_,others=17,1,{}
  if Balls and Balls.item then itemId,_,others=Balls.item(b) end
  local itemIcon=itemId==17 and self.potion or icon(itemId,self.potion)
  local itemCount=itemId==17 and b.p.potions or Balls and Balls.itemCount(b) or 0
  local ballCount=(b.ballCount and b:ballCount())
    or (Balls and Balls.count and Balls.count(b))
    or (b.p.balls or 0)
  local multiBalls=(Balls and Balls.multiple and Balls.multiple(b)) or b.multipleBalls==true
  local y=dual and 8 or 133
  if dual then
    self:drawPart(self.bagBg,0,0,256,192,0,0)
    if page=="pockets" then
      self:drawPart(self.bagSlots,0,0,256,192,0,0)
      for i,label in ipairs({0,7,2,6}) do
        local x=64+(i-1)%2*128
        local y=i>2 and 100 or 28
        local two=label==0 or label==2
        text(self.view.font,b:msg(17,label),x,y+(two and 0 or 8),"center")
        if two then text(self.view.font,b:msg(17,label+1),x,y+16,"center") end
      end
      self:drawPart(self.bagSlots,8,152,200,40,8,152,200,40,0.65)
      return
    elseif page=="balls" then
      self:drawPart(self.bagSlots,256,0,256,192,0,0)
      love.graphics.setColor(0,0,0,0.72)
      love.graphics.rectangle("fill",128,8,128,48)
      love.graphics.rectangle("fill",0,56,256,88)
      love.graphics.setColor(white)
      love.graphics.draw(self.ball,16,24)
      text(self.view.font,b:msg(54,4),64,12,"center")
      text(self.view.font,b:msg(17,10,30),64,33,"center")
      text(self.view.font,b:msg(17,7),120,160,"center")
      text(self.view.font,"1/1",182,160,"center")
      return
    elseif page=="details" then
      -- Juniper demonstrates the item detail page with her own supply.
      self:drawPart(self.bagSlots,0,256,256,192,0,0)
      love.graphics.draw(self.ball,24,28)
      local font=self.view.font
      local ink={color=white,shadow={0.3,0.3,0.3},spacing=16}
      font:draw(b:msg(54,4),56,32,ink)
      font:draw(b:msg(17,10,30),160,32,ink)
      font:draw(b:msg(53,4),20,72,ink)
      text(font,b:msg(17,31),108,168,"center")
      return
    end
    self:drawPart(self.bagSlots,0,278,256,100,0,58)
    self:drawPart(self.bagSlots,216,152,40,40,216,152)
    text(self.view.font,b:msg(53,b.cursor==1 and ballId or itemId),16,86)
  else
    self:drawPart(self.bagBg,0,126,256,64,0,128)
  end
  for i=1,2 do
    local x=(i-1)*128
    self:drawPart(self.bagSlots,256+x,8,128,48,x,y)
    love.graphics.draw(i==1 and ballIcon or itemIcon,x+8,y+8)
    text(self.view.medium,b:msg(54,i==1 and ballId or itemId),x+43,y+7)
    text(self.view.medium,b:msg(17,10,i==1 and ballCount or itemCount or 0),x+107,y+22,"right")
    if i==1 and multiBalls or i==2 and #others>1 then
      text(self.view.small,"< >",x+43,y+28)
    end
    if i==b.cursor then self:cursor(x,y,128,48) end
  end
end

-- The waiting screen fades the first two 16-color banks toward dark
-- gray in 5-bit color. Apply it once before sampling the affine map.
local function waitingScreen(cart)
  local raw=UiArt.member(cart,battle,92)
  local palette={raw:sub(1,-513)}
  local function dim(c) return math.floor((c%32+6)/4) end
  for i=#raw-511,#raw-449,2 do
    local v=raw:byte(i)+256*raw:byte(i+1)
    local rgb=dim(v)+32*dim(math.floor(v/32))+1024*dim(math.floor(v/1024))
    palette[#palette+1]=string.char(rgb%256,math.floor(rgb/256))
  end
  palette[#palette+1]=raw:sub(-448)
  return UiArt.screen(cart,battle,113,114,table.concat(palette),{width=512,height=512})
end

function Controls:lower(b,time)
  local g=love.graphics
  -- Sub BG backdrop color from the first palette of file 92.
  g.setColor(8/31,6/31,6/31)
  g.rectangle("fill",0,0,256,192)
  g.setColor(white)
  local track=b.effect and Tutorial[b.effect.kind]
  if track then
    local page,x,y,age,left=Tutorial.step(track,math.floor(b.elapsed*60+1e-6))
    if page then
      if page=="commands" then self:commands(b,true)
      elseif page=="moves" then self:moves(b,true)
      else self:bag(b,true,page) end
      if page=="commands" or page=="moves" then Clock.draw(self.cart) end
      self.hand=self.hand or UiArt.cell(self.cart,"a/2/0/5",17,24,0,11)
      g.setColor(white)
      self.hand(x,y+(left<=8 and 5 or math.floor(2*math.sin(age/5))))
      local fade=math.max(0,1-math.min(age,left)/6)
      if fade>0 then
        g.setColor(0,0,0,fade)
        g.rectangle("fill",0,0,256,192)
        g.setColor(white)
      end
      return
    end
  end
  local shown=DSHooks.bottomVisible(b)
  if b.picks and shown then self:targets(b,true)
  elseif b.mode=="party" then self:party(b.p,b.cursor,time,b:msg(18,9))
  elseif b.mode=="bag" then self:bag(b,true)
  elseif shown and b.panel==8 and b.mode=="commands" then self:commands(b,true)
  elseif shown and b.panel==8 and (b.mode=="moves" or b.mode=="learn") then self:moves(b,true)
  else
    -- BTLV_INPUT_BgZoomTaskMain advances BG7's inverse scale by 0x400
    -- and its scroll by two pixels on each tick, then swaps BG4/5 in.
    local step=math.floor(b.panel+1e-6)
    local zoom=1/(3-step/4)
    self.waiting=self.waiting or waitingScreen(self.cart)
    self:drawPart(self.waiting,0,0,1,1,0,0,256,192)
    g.draw(self.waiting,128,104-2*step,0,zoom,zoom,256,256)
    if step>0 then
      self.underlay=self.underlay or UiArt.screen(self.cart,battle,113,114,92,{width=512,height=512})
      g.setColor(1,1,1,step/8)
      g.draw(self.underlay,128,104-2*step,0,zoom,zoom,256,256)
    end
  end
  if b.mode~="party" and b.mode~="bag" then Clock.draw(self.cart) end
  g.setColor(white)
end

-- Playback answers its own prompts. Only this key ends a Battle Video.
function Controls:quit()
  self.keys=self.keys or require("src.core.game5.menu.Buttons").new(self.cart,self.view.font)
  self.keys:draw(self.view.battle:msg(5,4),184,0,72,false,true)
  love.graphics.setColor(white)
end

function Controls:tap(b,x,y,dual)
  if b.tape and b.tape.playing then return b:press(x>=184 and y<24 and "b" or "a") end
  b.showCursor=false
  if b.mode=="message" then b:press("a") return end
  if not b.script then return end
  local i
  if b.picks then
    for index=1,#b.picks do
      local left,top,w,h=pickBounds(index,#b.picks,dual)
      if x>=left and x<left+w and y>=top and y<top+h then i=index break end
    end
  elseif b.mode=="party" then i=Controls.partyTap(x,y)
  elseif b.mode=="commands" then
    local regions=commandRegions(b,dual)
    local extra=dual and actions[5] or shift
    if b.canShift and x>=extra[1] and x<extra[1]+extra[3] and y>=extra[2] and y<extra[2]+extra[4] then
      i=5
    else
      for index=1,4 do
        local r=regions[index]
        if x>=r[1] and x<r[1]+r[3] and y>=r[2] and y<r[2]+r[4] then i=index break end
      end
    end
    if not i then return end
  elseif b.mode=="bag" then
    if x>=216 and y>=152 then return b:press("b") end
    if y>=8 and y<56 then i=x<128 and 1 or 2 end
    if dual and not i then return end
  elseif dual then
    if x>=176 and y>=144 then return b:press("b") end
    if y>=32 and y<128 then i=(x<128 and 1 or 2)+(y>=80 and 2 or 0) end
    if not i then return end
  elseif y>=128 then
    i=(x<128 and 1 or 2)+(y>=160 and 2 or 0)
  end
  if not i then b:press("b")
  elseif i<=b.count then b.cursor=i b:press("a") b.showCursor=false end
end

return Controls
