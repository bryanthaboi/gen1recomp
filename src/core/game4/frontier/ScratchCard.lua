-- Three scratch cards for a Battle Point (scratch_off_cards.c). Of nine
-- fields three may be scratched open. Three alike win what the upper screen
-- shows for them, and the two wild ones go with anything.
-- The original is played with the stylus alone. Here the D-pad moves a frame
-- and A scratches the field under it.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Page = require("src.core.game4.frontier.Page")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Card = {WILD=4,NUGGET=92}
Card.__index = Card
local floor = math.floor
local path = "a/2/0/5"
local slide, tap, scrape, found, won, lost, start, change = 1376, 1508, 1375, 1506, 1377, 1523, 1378, 1379

local choices={0,56,112,168}
local cards={{0,42,80,154},{88,42,138,154},{144,42,195,154},{204,42,254,154}}
local bounce={{9,9,9,8,7,6,5,4},{2,2,2,1,1,1,1,1},{-8,-8,-8,-7,-7,-6,-5,-4},{-18,-16,-15,-14,-13,-12,-10,-8}}
local cellX,cellY={57,124,191},{18,66,114}
local boundX,boundY={{32,89},{102,157},{170,227}},{{21,54},{68,100},{114,148}}
local originX,originY={42,117,189},{27,74,120}
local names={34,76,118,160}

local function split(i) return (i-1)%3+1,floor((i-1)/3)+1 end
local function inside(i,at)
  local col,row=split(i)
  return Page.within(at,boundX[col][1],boundY[row][1],boundX[col][2],boundY[row][2])
end

-- done gets a list of three with item and kind (1 a Nugget, 3 anything else,
-- 0 nothing).
function Card.open(game,done)
  local self=Page.open(Card,game,{pair=true,text=Dialogue.new(game.cart),state="open",step=0,
    card=0,chosen={},prizes={},shift=0,cursor=1,won={}},done)
  for i=1,3 do self.won[i]={item=0,kind=0} end
  self:fade(false,3)
  return self
end

local function effect(self,id) Sound.effect(self,id) end
local function go(self,state) self.state,self.step=state,0 end

-- ------- a card

-- Two wild fields, three of one kind and two each of the next two.
local function deal(self)
  local cells,order={},{}
  for i=1,9 do order[i]=i end
  for i=9,2,-1 do
    local j=math.random(i)
    order[i],order[j]=order[j],order[i]
  end
  local first=math.random(0,3)
  for i,add in ipairs({Card.WILD,Card.WILD,0,0,0,1,1,2,2}) do
    cells[order[i]]=i<=2 and add or (first+add)%4
  end
  self.cells=cells
  local list,nugget,taken=Binary.reader(self.cart:table("scratch.prizes")),math.random(0,3),{}
  self.prizes={}
  for i=0,3 do
    if i==nugget then self.prizes[i]=Card.NUGGET
    else
      local pick
      repeat pick=math.random(0,22) until not taken[pick]
      taken[pick]=true
      self.prizes[i]=list.u16(pick*2)
    end
  end
  self.touched,self.open,self.opened,self.mask,self.strokes={},{},{},{},{}
  self.count,self.fresh,self.bare,self.lit=0,true,nil,nil
end

local function mark(self,x,y)
  for v=y-3,y+2 do
    for u=x-3,x+2 do
      if u>0 and u<240 and v>0 and v<160 then self.mask[v*240+u]=true end
    end
  end
end

-- A field counts as open once 380 of its 500 inner pixels are.
local function check(self,i)
  local col,row=split(i)
  local count=0
  for v=originY[row],originY[row]+19 do
    for u=originX[col],originX[col]+24 do
      if self.mask[v*240+u] then count=count+1 end
    end
  end
  if count<380 or self.opened[i] then return end
  effect(self,found)
  self.opened[i]=true
  self.open[#self.open+1]=i
end

local function scratch(self,samples)
  local at=samples[#samples]
  local cell
  for i=1,9 do if inside(i,at) then cell=i break end end
  if not cell then return end
  if self.count<3 and not self.touched[cell] then self.touched[cell],self.count=true,self.count+1 end
  if self.touched[cell] then
    for _,sample in ipairs(samples) do mark(self,sample[1],sample[2]) end
    check(self,cell)
    for _,sample in ipairs(samples) do
      if inside(cell,sample) then self.strokes[#self.strokes+1]=sample end
    end
    if self.time-(self.scraped or -99)>=8 then
      self.scraped=self.time
      effect(self,scrape)
    end
  end
  return true
end

-- What three open fields come to: the kind that won, or nil.
function Card.match(a,b,c)
  local kind
  for _,cell in ipairs({a,b,c}) do
    if cell~=Card.WILD then
      if kind and kind~=cell then return end
      kind=cell
    end
  end
  return kind
end

local function pair(self)
  local a,b=self.cells[self.open[1]],self.cells[self.open[2]]
  return a and b and (a==b or a==Card.WILD or b==Card.WILD)
end

-- Over a field in rows, close enough to open all of it.
local function stroke(self)
  local at,col,row=self.coin.at,split(self.coin.cell)
  local samples={}
  for _=1,4 do
    local line=floor(at/28)
    if line>3 then break end
    local x=at%28
    samples[#samples+1]={originX[col]+(line%2==0 and x or 27-x),originY[row]+3+line*5}
    at=at+2
  end
  self.coin.at=at
  if #samples==0 then self.coin=nil return end
  return samples
end

local function samples(self,keys)
  if self.coin then return stroke(self) end
  local x,y=self:stylus()
  if not x and keys.touch then x,y=keys.touch[1],keys.touch[2] end
  if not x then self.pen=nil return end
  x,y=floor(x),floor(y)
  local from=self.pen or {x,y}
  self.pen={x,y}
  local list={}
  for i=1,4 do list[i]={floor(from[1]+(x-from[1])*i/4),floor(from[2]+(y-from[2])*i/4)} end
  return list
end

-- ------- states, a frame at a time

local states={}

function states.open(self)
  if not self.fading then go(self,"slide in") end
end

states["slide in"]=function(self)
  if self.step==1 then
    self.slides,self.shift,self.prompt={-256,-256,-256,-256},-256,true
    self.zoom,self.out,self.leading=nil,0,4
    effect(self,slide)
  elseif self.leading>0 then
    self.slides[self.leading]=self.slides[self.leading]+32
    if self.slides[self.leading]>=0 then
      self.leading=self.leading-1
      if self.leading>0 then effect(self,slide) end
    end
  else go(self,"choose") end
end

function states.choose(self,keys)
  local pick
  if keys.touch then
    for i,rect in ipairs(cards) do if Page.within(keys.touch,unpack(rect)) then pick=i break end end
  elseif keys.left or keys.right then
    self.keyed=true
    self.cursor=(self.cursor-1+(keys.left and -1 or 1))%4+1
    effect(self,Sound.select)
  elseif keys.a then
    if self.keyed then pick=self.cursor else self.keyed=true end
  end
  if not pick then return end
  effect(self,tap)
  self.card=self.card+1
  self.chosen[self.card],self.cursor,self.prompt=pick,pick,nil
  go(self,"zoom")
end

function states.zoom(self)
  if self.step==1 then self.zoom={card=self.chosen[self.card],x=0,y=0,scale=1}
  elseif self.step<=9 then
    local zoom=self.zoom
    zoom.x,zoom.y=zoom.x+bounce[zoom.card][self.step-1],zoom.y-4
    zoom.scale=zoom.scale+1/16
    if self.step==9 then effect(self,slide) end
  elseif self.step<=25 then self.out=self.out+16
  elseif self.card<3 then go(self,"slide in")
  else
    self.card,self.slides,self.zoom=1,nil,nil
    go(self,"show")
  end
end

function states.show(self)
  if self.step==1 then
    deal(self)
    self.shift=-256
  elseif self.step==2 then effect(self,slide)
  else
    self.shift=math.min(0,self.shift+16)
    if self.shift==0 then go(self,"ready") end
  end
end

function states.ready(self)
  if self.step==1 then
    self.button,self.note=true,9
    effect(self,start)
  elseif self.step==33 then
    self.note=nil
    self.cursor=1
    go(self,"scratch")
  end
end

-- ScratchOffCards_ShowResult and what follows
local function finish(self)
  local kind=Card.match(self.cells[self.open[1]],self.cells[self.open[2]],self.cells[self.open[3]])
  if not kind then
    effect(self,lost)
    self.note=11
    return go(self,"lost")
  end
  local item=self.prizes[kind]
  self.won[self.card]={item=item,kind=item==Card.NUGGET and 1 or 3}
  self.result={kind=kind,since=self.time,mosaic=0}
  for _,cell in ipairs(self.open) do if self.cells[cell]==Card.WILD then self.result.wild=true end end
  effect(self,won)
  go(self,"won")
end

local function ask(self)
  effect(self,tap)
  self.asking={no=false}
  self.pressing=self.time
  go(self,"ask")
end

local function wander(self,keys)
  local at=self.cursor
  local to=at
  if keys.up then to=at==10 and (self.above or 8) or at>3 and at-3 or at
  elseif keys.down then to=at>6 and 10 or at+3
  elseif at<10 and keys.left and (at-1)%3>0 then to=at-1
  elseif at<10 and keys.right and (at-1)%3<2 then to=at+1 end
  if not (keys.up or keys.down or keys.left or keys.right) then return end
  if not self.keyed then self.keyed=true return end
  if to==at then return end
  if to==10 then self.above=at end
  self.cursor=to
  effect(self,Sound.select)
end

function states.scratch(self,keys)
  wander(self,keys)
  if keys.a and not self.coin then
    if not self.keyed then self.keyed=true
    elseif self.cursor==10 then return ask(self)
    elseif self.count<3 or self.touched[self.cursor] then self.coin={cell=self.cursor,at=0} end
  end
  local list=samples(self,keys)
  if list then
    scratch(self,list)
    if #self.open>=3 then
      self.coin=nil
      return finish(self)
    end
  end
  if pair(self) then self.lit=((self.lit or 0)+1)%8 end
  if keys.b or self.card==3 and Page.within(keys.touch,94,164,164,191)
      or self.card<3 and Page.within(keys.touch,76,164,180,191) then ask(self) end
end

function states.won(self)
  local result=self.result
  local wait=result.wild and 30 or 0
  if result.wild and self.step>wait then
    local at=self.step-wait-1
    if at==0 then effect(self,change) end
    if at<=4 then result.mosaic=math.min(4,at+1)
    else
      result.changed=true
      result.mosaic=math.max(0,9-at)
    end
    if at<10 then return end
  end
  if self.sprites then
    local _,over=self.sprites.win.frame(0,self.time-result.since)
    if not over then return end
  elseif self.step<wait+60 then return end
  self.result=nil
  go(self,"next")
end

function states.lost(self)
  if self.step==61 then self.bare,self.note=true,nil
  elseif self.step==92 then go(self,"next") end
end

function states.ask(self,keys)
  local asking=self.asking
  if asking.time then
    asking.time=asking.time+1
    if asking.time<9 then return end
    self.asking,self.pressing=nil,nil
    return go(self,asking.no and "let go" or "next")
  end
  local function answer(no)
    asking.no,asking.time=no,0
    effect(self,tap)
  end
  if Page.within(keys.touch,192,64,239,95) then answer(false)
  elseif Page.within(keys.touch,192,96,239,127) then answer(true)
  elseif keys.a then answer(asking.no)
  elseif keys.b then answer(true)
  elseif keys.up or keys.down then
    asking.no=not asking.no
    effect(self,Sound.select)
  end
end
states["let go"]=function(self)
  if not self:stylus() then go(self,"scratch") end
end

states.next=function(self)
  self.card=self.card+1
  self.lit,self.coin,self.pen=nil,nil,nil
  if self.card>3 then go(self,"leave")
  else
    self.button,self.lit=nil,nil
    effect(self,slide)
    go(self,"slide out")
  end
end
states["slide out"]=function(self)
  self.shift=self.shift+16
  if self.shift>=256 then go(self,"show") end
end

function states.leave(self)
  if self.step==10 then self:fade(true,1)
  elseif self.step>10 and not self.fading then self:close(self.won) end
end

function Card:frame(keys)
  self.step=self.step+1
  states[self.state](self,keys)
end

-- ------- drawing

local function load(self)
  local cart=self.cart
  local function sprites(first,palette) return Page.sprites(cart,path,first+2,first+1,first,palette or first+3) end
  self.ui,self.fonts=Widgets.new(cart),{regular=Font.new(cart,0),font=Font.new(cart,1),bold=Font.new(cart,2)}
  self.ink=Widgets.colors(cart,"a/0/1/6",7)
  self.sprites={cards=sprites(0x0A),parts=sprites(0x0E),win=sprites(0x12),cells=sprites(0x1E),pairs={}}
  for i=0,7 do self.sprites.pairs[i]=sprites(0x0E,0x16+i) end
  self.table=Art.screen(cart,path,0x23,0x25,0x22,{opaque=true})
  self.foil=Art.screen(cart,path,7,9,0,{blocks=true})
  self.grounds,self.lists={},{}
end

-- The kinds stop a step before the card they slide in with, and stand 16 dots
-- left of the places meant for them until it slides out.
local function lag(self) return self.state=="slide out" and self.shift or math.min(-16,self.shift) end

-- The covering of the fields, with what was scratched off.
local function covering(self,g)
  if not self.cover then
    self.cover=g.newCanvas(256,192,{dpiscale=1})
    self.cover:setFilter("nearest","nearest")
  end
  if not self.fresh and #self.strokes==0 then return self.cover end
  g.push("all")
  g.reset()
  g.setCanvas(self.cover)
  if self.fresh then
    g.clear(0,0,0,0)
    g.draw(self.foil,0,0)
    self.fresh=nil
  end
  g.setBlendMode("replace")
  g.setColor(0,0,0,0)
  for _,at in ipairs(self.strokes) do g.rectangle("fill",at[1]-3,at[2]-3,6,6) end
  self.strokes={}
  g.pop()
  return self.cover
end

local function write(self,g,font,text,x,y)
  font:draw(text,x,y,{align="center",color=self.ink[1],shadow=self.ink[2]})
  g.setColor(1,1,1)
end

-- OBJ mosaic: blocks take the colour of their first pixel.
local function blocks(self,g,seq,x,y,size)
  if size==0 then return self.sprites.cells.draw(seq,0,x,y) end
  self.small=self.small or g.newCanvas(64,64,{dpiscale=1})
  self.small:setFilter("nearest","nearest")
  g.push("all")
  g.reset()
  g.setCanvas(self.small)
  g.clear(0,0,0,0)
  g.scale(1/(size+1))
  self.sprites.cells.draw(seq,0,32,32)
  g.pop()
  g.draw(self.small,x-32,y-32,0,size+1,size+1)
end

local function drawCards(self,g)
  local ui=self.ui
  for i=4,1,-1 do
    if not (self.zoom and self.zoom.card==i) then
      self.sprites.cards.draw(i-1,0,choices[i]+self.slides[i]+self.out,36)
    end
  end
  local zoom=self.zoom
  if zoom then
    g.push()
    g.translate(choices[zoom.card]+self.slides[zoom.card]+self.out+zoom.x,36+zoom.y)
    g.scale(zoom.scale)
    self.sprites.cards.draw(zoom.card-1,0,0,0)
    g.pop()
  end
  if self.state=="choose" and self.keyed then
    local rect=cards[self.cursor]
    ui:cursor({rect[1],rect[2],rect[3]-rect[1],rect[4]-rect[2]},self.time/30)
  end
end

local function prompt(self,g)
  self.ui:partyMessage(nil,self.p.settings and self.p.settings[6] or 0,27,4)
  local text=self.text:message(432,12,{tostring(self.card+1)},true)
  self.fonts.font:draw(table.concat(self.fonts.font:wrap(text,216),"\n"),17,153,{color=self.ink[1],shadow=self.ink[2]})
  g.setColor(1,1,1)
end

function Card:main(g)
  if not self.sprites then load(self) end
  local s=self.sprites
  -- Nothing covers the backdrop before the first card.
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  if self.slides then
    drawCards(self,g)
    if self.prompt and not self.game.dualScreen then prompt(self,g) end
    return
  end
  if not self.cells then return end
  local bank=self.chosen[self.card] or self.chosen[3]
  if self.state=="slide out" then bank=self.chosen[self.card-1] end
  self.grounds[bank]=self.grounds[bank] or Page.view(self.cart,path,4,6,0,0,0,{{0,0,32,24,bank+3}})
  g.draw(self.grounds[bank],self.shift,0)
  if self.lit and self.open[2] then
    for i=1,2 do
      local col,row=split(self.open[i])
      s.pairs[self.lit].draw(2,0,cellX[col]-36+self.shift,cellY[row]-10,3)
    end
  end
  for i=1,9 do
    local col,row=split(i)
    s.cells.draw(self.cells[i],0,cellX[col]+lag(self),cellY[row])
  end
  if not self.bare then
    g.setBlendMode("alpha","premultiplied")
    g.draw(covering(self,g),self.shift,0)
    g.setBlendMode("alpha")
  end
  if self.button then
    local final=(self.state=="leave" and 3 or self.card)>=3
    s.parts.draw(final and 0 or 1,self.pressing and self.time-self.pressing or 0,final and 88 or 68,160)
    write(self,g,self.fonts.bold,self.text:message(432,final and 5 or 4),128,169)
  end
  if self.note or self.result then s.parts.draw(3,0,68,68) end
  if self.note then write(self,g,self.fonts.regular,self.text:message(432,self.note,{tostring(self.card)}),128,77) end
  local result=self.result
  if result then
    s.win.draw(0,self.time-result.since,38,56)
    for i,cell in ipairs(self.open) do
      local kind=self.cells[cell]
      if kind==Card.WILD then blocks(self,g,result.changed and result.kind or kind,52+(i-1)*56,68,result.mosaic)
      else s.cells.draw(kind,0,52+(i-1)*56,68) end
    end
  end
  if self.state=="scratch" and self.keyed then
    local col,row=split(math.min(9,self.cursor))
    self.ui:cursor(self.cursor==10 and {76,164,104,27}
      or {boundX[col][1],boundY[row][1],boundX[col][2]-boundX[col][1],boundY[row][2]-boundY[row][1]},self.time/30)
  end
  if self.asking then
    local hud=self.game.hud
    hud:window(16,8,216,32)
    g.setColor(self.ink[15])
    g.rectangle("fill",16,8,216,32)
    self.fonts.regular:draw(table.concat(self.fonts.regular:wrap(self.text:message(432,6,nil,true),216),"\n"),17,9,
      {color=self.ink[1],shadow=self.ink[2]})
    g.setColor(1,1,1)
    g.push()
    g.translate(-16,-16)
    hud:yesNo(self.asking.no)
    g.pop()
  end
end

function Card:upper(g)
  if not self.sprites then load(self) end
  g.draw(self.table,0,0)
  if self.slides then
    if self.prompt then prompt(self,g) end
    return
  end
  if not self.cells then return end
  local bank=self.chosen[self.state=="slide out" and self.card-1 or math.min(3,self.card)]
  self.lists[bank]=self.lists[bank] or Page.view(self.cart,path,0x26,0x28,0x22,0,0,{{0,0,32,24,bank}})
  g.draw(self.lists[bank],self.shift,0)
  for i=0,3 do self.sprites.cells.draw(i,0,60+lag(self),26+i*42) end
  if self.button then
    for i=0,3 do
      write(self,g,self.fonts.regular,self.text:message(432,1,{self.text:message(222,self.prizes[i])}),180,names[i+1])
    end
  end
end

return Card
