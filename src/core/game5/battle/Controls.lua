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
local BattleParty = require("src.core.game5.battle.BattleParty")
local Press = require("src.core.game5.battle.Press")
local Formation = require("src.core.game5.battle.Formation")
local PartyIcon = require("src.core.game5.battle.PartyIcon")
local Controls = {}
Controls.__index = Controls
local battle = "a/0/1/1"
local icons = "a/0/8/3"
local party = "a/0/7/6"
local white, black, gray = {1,1,1}, {0,0,0}, {115/255,115/255,115/255}
local function text(font,s,x,y,align,color,shadow)
  font:draw(s,x,y,{align=align,color=color or white,shadow=shadow or black})
end

-- Overlay 94 0x02205768, colors 3 to 8 of bank 13 of member 92.
local low={{1,214/255,0},{123/255,99/255,0}}
local lower={{1,115/255,0},{115/255,57/255,0}}
local out={{1,8/255,74/255},{123/255,8/255,49/255}}
local function ppColor(left,most)
  if left==0 then return out end
  if left<most then
    if left<=(most>7 and math.floor(most/4) or 1) then return lower end
    if most>2 and left<=(most>7 and math.floor(most/2) or 2) then return low end
  end
  return {white,gray}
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
  local rolled=select(2,line:gsub("\n",""))>1
  local lines=rolled and Message.window(line,age,self.view.battle.p.speed) or self.view.font:wrap(line,240)
  if #lines>2 then lines=self.view.font:wrap(line:gsub("%s+"," "),240) end
  local rate=Message.rate(self.view.battle.p.speed)
  local remaining=not rolled and age and (age<0 and 0 or math.floor(age*rate+1e-6)+1)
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
  local Icons=require("src.core.game5.Icons")
  local key=Icons.key(mon)
  local img=self.icons[key]
  if not img then
    img=Icons.tiles(self.cart,mon,8)
    self.icons[key]=img
  end
  self:drawPart(img,0,32*step,32,32,x,y)
end

-- PLIST_PLATE_DrawMonInfo positions all labels relative to each 128x48
-- plate. The small digits use a dedicated font, including the Lv. glyph.
function Controls:party(p,cursor,time,prompt,entry,from)
  local g,b=love.graphics,self.view.battle
  self.partyArt=self.partyArt or PartyIcon.load(self.cart,partyArt(self.cart))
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
      PartyIcon.draw(self,a,mon,x+26,y+19,time,i==cursor,x+32,y+24)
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
        local sick=not note and PartyIcon.condition(mon)
        if sick then a.cell(12,11,13,sick,x+32,y+42)
        elseif not (note and prompt) and DSArt.level(mon,"party") then text(a.digits,b:msg(157,2,mon.level),x+9,y+35) end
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
local actions={{0,24,256,120},{0,144,80,48},{176,144,80,48},{88,152,80,40}}
-- SHIFT, or the two keys that turn a rotation battle, 0x0220a4a0.
local extras={[5]={0,152,80,40},[6]={80,152,80,40}}
local small={[5]={0,96,60,30},[6]={64,96,60,30}}
local function commandRegions(b,dual)
  if dual then return actions end
  return Motion.isMulti(b) and Panel.row or Panel.regions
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

-- 93 and 96 are the keys of the first and of a later Pokémon, 94 has SHIFT
-- and 100 the keys that turn.
function Controls:keySheet(id)
  self.sheets=self.sheets or {[93]=self.actions}
  self.sheets[id]=self.sheets[id] or UiArt.screen(self.cart,battle,91,id,92,{blocks=true,width=512,height=512})
  return self.sheets[id]
end

local function extraShown(b,i)
  return i==5 and (b.canShift or b.canTurn and b.canTurn[2]) or i==6 and b.canTurn and b.canTurn[3]
end

function Controls:commands(b,dual)
  self:loadActions()
  if dual then
    self:drawPart(self.main,0,0,256,192,0,0)
    self:drawPart(self:keySheet(b.canBack and 96 or 93),0,0,256,192,0,0)
    if (b.light or 0)>0 then
      local g,x=love.graphics,b.cursor==2 and 0 or 168
      g.push("all")
      self.view.tint(self.view,{1,1,1,b.light})
      self:drawPart(self:keySheet(b.canBack and 96 or 93),x,128,88,64,x,128)
      g.pop()
    end
    self:partyBalls(b)
    if b.showCursor and actions[b.cursor] then self:cursor(unpack(actions[b.cursor])) end
    return
  end
  local regions=commandRegions(b,false)
  Panel.commands(self,regions,b.showCursor and b.cursor,b.facility)
  if regions==Panel.row then
    local right=256
    love.graphics.setColor(0.05,0.07,0.12,0.85)
    love.graphics.rectangle("fill",0,142,right,18)
    text(self.view.medium,Formation.prompt(b),right/2,144,"center")
  end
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
    if b.canTurn then
      if b.canTurn[2] then self:drawPart(self:keySheet(100),256,128,80,64,0,128) end
      if b.canTurn[3] then self:drawPart(self:keySheet(100),336,128,80,64,80,128) end
      self:drawPart(self.actions,432,128,80,64,176,128)
    else self:drawPart(b.canShift and self:keySheet(94) or self.actions,256,0,256,192,0,0) end
    self:partyBalls(b)
  else
    Panel.back(self)
    if b.canShift then self:drawPart(self:keySheet(94),257,147,78,45,small[5][1],small[5][2]-15) end
    for i=5,6 do
      if b.canTurn and extraShown(b,i) then
        self:drawPart(self:keySheet(100),i==5 and 256 or 336,162,80,30,small[i][1],small[i][2])
      end
    end
  end
  local keys=dual and extras or small
  if b.showCursor and b.cursor>4 then self:cursor(unpack(keys[b.cursor])) end
  local h=dual and 48 or 32
  for i=1,4 do
    local x,y=slot(i)
    y=dual and 32+y or 128+y*2/3
    local move=b.hero.moves[i]
    local entry=move and b:move(move.id)
    if dual then self:drawPart(self:movePanel(entry and entry.kind),256,224,128,48,x,y)
    else Panel.move(self,x,y,entry and typePal[entry.kind] or 193) end
    if entry then
      self.types[entry.kind]=self.types[entry.kind] or
        UiArt.tiles(self.cart,icons,34+entry.kind,33,4,2,{palette=typeBank[entry.kind]})
      text(dual and self.view.font or self.view.medium,entry.name,x+64,y+(dual and 10 or 1),"center",white,gray)
      love.graphics.setColor(white)
      love.graphics.draw(self.types[entry.kind],x+(dual and 16 or 20),y+(dual and 24 or 13))
      local pp=b:msg(12,2,move.pp,b.data:pp(move))
      if dual then
        text(self.view.font,b:msg(12,1),x+51,y+26,nil,white,gray)
        text(self.view.font,pp,x+90,y+26,"center",unpack(ppColor(move.pp,b.data:pp(move))))
      else
        text(self.view.small,b:msg(12,1).." "..pp,x+58,y+15,nil,ppColor(move.pp,b.data:pp(move))[1])
      end
    end
    if i==b.cursor and b.showCursor then self:cursor(x,y,128,h) end
  end
end

-- The outline around everyone a move reaches, 0x0220a94c. Fifteen kinds of
-- reach for each lane, first for two and then for three a side.
local reach={
  [2]={{160,157,156,153,158,152,154,155,151,155,151,152,154,155,160},
    {161,157,155,153,159,152,154,156,151,156,151,152,154,156,161}},
  [3]={{146,140,149,131,143,128,135,137,126,137,126,127,135,137,133},
    {145,139,148,130,142,127,135,136,126,136,126,127,135,136,145},
    {147,141,150,132,144,129,135,138,126,138,126,127,135,138,134}},
}

local function wide(b) return b.format==2 and 3 or 2 end

-- x, y, width and height of a panel, and where its name goes.
local function panelBounds(b,column,row,dual)
  local n=wide(b)
  local x=n==3 and 8+80*(column-1) or 128*(column-1)
  local w=n==3 and 80 or 128
  if dual then return x,row==1 and 32 or 88,w,row==1 and 53 or 40,(row==1 and 52 or 100) end
  return x,row==1 and 128 or 160,w,32,row==1 and 136 or 168
end

local function answers(i,dual)
  if dual then return 8,i==1 and 32 or 80,240,48 end
  return 8,i==1 and 72 or 104,240,32
end

local function shown(b,team,column,row)
  local lane=row==1 and wide(b)+1-column or column
  for _,mon in ipairs(team) do if b.lanes[mon]==lane and mon.hp>0 then return mon end end
end

local function gendered(b,mon)
  if mon.gender~=0 and mon.gender~=1 then return b:msg(12,5,b:label(mon)) end
  return b:msg(12,3+mon.gender,b:label(mon))
end

function Controls:page(id,banks,palette)
  self.pages=self.pages or {}
  local name=id..":"..palette
  self.pages[name]=self.pages[name] or UiArt.screen(self.cart,battle,91,id,palette,
    {blocks=true,width=512,height=384,banks=banks})
  return self.pages[name]
end

-- Overlay 94 0x022050f0.
function Controls:targets(b,dual)
  self:loadActions()
  local n=wide(b)
  if dual then
    local id=n==3 and 106 or 105
    self:drawPart(self:page(id,{[0]=0,[1]=1},92),256,192,256,192,0,0)
    self:drawPart(self:page(id,n==3 and {[7]=0,[8]=0,[9]=0} or {[7]=0,[8]=0},211),256,192,256,192,0,0)
    self:drawPart(self:page(id,n==3 and {[10]=0,[11]=0,[12]=0} or {[9]=0,[10]=0},212),256,192,256,192,0,0)
    local outline=reach[n][b.reach.lane][b.reach.kind+1]
    self.outlines=self.outlines or {}
    self.outlines[outline]=self.outlines[outline] or UiArt.screen(self.cart,battle,91,outline,92)
    love.graphics.setColor(white)
    love.graphics.draw(self.outlines[outline],0,16)
    self:drawPart(self.actions,256,0,256,192,0,0)
    self:partyBalls(b)
  else Panel.back(self) end
  for row=1,2 do
    for column=1,n do
      local x,y,w,_,at=panelBounds(b,column,row,dual)
      if not dual then Panel.move(self,x,y,row==1 and 211 or 212,w) end
      local mon=shown(b,row==1 and b.enemies or b.allies,column,row)
      if mon then text(dual and self.view.font or self.view.medium,gendered(b,mon),x+w/2,at,"center",white,gray) end
    end
  end
  for i,mon in ipairs(b.picks) do
    local column,row=Formation.panel(b,mon)
    local x,y,w,h=panelBounds(b,column,row,dual)
    if b.showCursor and (b.whole or i==b.cursor) then self:cursor(x,y,w,h) end
  end
  love.graphics.setColor(white)
end

-- Overlay 94 0x02205340.
function Controls:answers(b,dual)
  self:loadActions()
  if dual then
    self:drawPart(self:page(107,nil,92),256,192,256,192,0,0)
    self:partyBalls(b)
  end
  for i,entry in ipairs(b.picks) do
    local x,y,w,h=answers(i,dual)
    if not dual then Panel.move(self,x,y,194,w) end
    text(self.view.font,entry.label,128,dual and 48*i or y+8,"center",white,gray)
    if b.showCursor and i==b.cursor then self:cursor(x,y,w,h) end
  end
  love.graphics.setColor(white)
end

function Controls:clock(b)
  local left=b.duel:left()
  if not left or b.mode=="message" or b.mode=="wait" or b.mode=="done" then return end
  text(self.view.small,("%d:%02d"):format(math.floor(left/60),left%60),128,4,"center")
end

function Controls:bag(b,page)
  local BattleBag=require("src.core.game5.battle.BattleBag")
  BattleBag.draw(self,page and BattleBag.lesson(b,page) or b)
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
      else self:bag(b,page) end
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
  local dark=Press.shade(b)
  b=Press.screen(b) or b
  if BattleParty.owns(b.mode) then BattleParty.draw(self,b,time)
  elseif b.mode=="bag" then self:bag(b)
  elseif shown and b.panel==8 and b.mode=="commands" then self:commands(b,true)
  elseif shown and b.panel==8 and b.mode=="moves" then self:moves(b,true)
  elseif shown and b.panel==8 and b.mode=="target" then self:targets(b,true)
  elseif shown and b.panel==8 and b.mode=="ask" then self:answers(b,true)
  else
    -- BTLV_INPUT_BgZoomTaskMain advances BG7's inverse scale by 0x400
    -- and its scroll by two pixels on each tick, then swaps BG4/5 in.
    local step=math.max(0,math.floor(b.panel+1e-6))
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
  if not BattleParty.owns(b.mode) and b.mode~="bag" then Clock.draw(self.cart) end
  if dark>0 then
    g.setColor(0,0,0,dark)
    g.rectangle("fill",0,0,256,192)
  end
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
  if BattleParty.owns(b.mode) then return BattleParty.tap(b,x,y) end
  local i
  local function inside(r,top,w,h)
    if not top then r,top,w,h=unpack(r) end
    return x>=r and x<r+w and y>=top and y<top+h
  end
  if b.mode=="target" then
    for index,mon in ipairs(b.picks) do
      local column,row=Formation.panel(b,mon)
      if inside(panelBounds(b,column,row,dual)) then i=b.whole and 1 or index end
    end
    if not i and (not dual or x>=176 and y>=144) then return b:press("b") end
    if not i then return end
  elseif b.mode=="ask" then
    for index=1,2 do if inside(answers(index,dual)) then i=index end end
    if not i then return end
  elseif b.mode=="commands" then
    for index,r in ipairs(commandRegions(b,dual)) do
      if inside(r) then i=index break end
    end
    if not i then return end
  elseif b.mode=="bag" then return require("src.core.game5.battle.BattleBag").tap(b,x,y)
  elseif b.mode=="moves" and (extraShown(b,5) and inside((dual and extras or small)[5])
      or extraShown(b,6) and inside((dual and extras or small)[6])) then
    b.cursor=extraShown(b,6) and inside((dual and extras or small)[6]) and 6 or 5
    b:press("a")
    b.showCursor=false
    return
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
