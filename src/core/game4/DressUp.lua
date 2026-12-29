-- The Dress-Up Shop (dress_up.c and accessory_portrait.c, a/0/2/6): dressing a
-- Pokémon up with what is in the Fashion Case, and the pictures on the wall.
-- The tray is on the left of the lower screen, the stage on the right. The
-- upper one shows names, and how many of the ten Accessories are on it.
local Art=require("src.core.game4.UiArt")
local Input=require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Mail=require("src.core.game4.Mail")
local Pictures=require("src.core.game4.dressup.Pictures")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Screen=require("src.core.game4.mail.Screen")
local Shiny=require("src.core.game4.battle.Shiny")
local Ui=require("src.core.game4.dressup.Ui")
local DressUp=Screen.class()
local g=love and love.graphics
local path=Pictures.path
local floor,abs,max,min=math.floor,math.abs,math.max,math.min
local inside=Screen.inside
local yield=coroutine.yield
DressUp.limit=10
local placed,grabbed,refused,applied,paged,switched,finished=1514,1515,1666,1661,1664,1660,1506
local bank,names,places=215,216,218

local stage={x=138,y=18,w=108,h=125}
local tray={x=10,y=18,w=108,h=125}
local function within(area,x,y) return x>=area.x and x<area.x+area.w and y>=area.y and y<area.y+area.h end

-- The last accessory of each of the 14 pages.
local last={5,11,17,21,28,33,38,42,49,55,60,71,91,99}
local function pageOf(id) for i,to in ipairs(last) do if id<=to then return i end end end
DressUp.page=pageOf

-- ------- things on the tray and the stage
local function accessory(self,id)
  local picture=Pictures.accessory(self.cart,id)
  return {kind="accessory",id=id,picture=picture,w=picture.w,h=picture.h,x=0,y=0}
end

-- How much of a thing may stick out, by its width and height.
local slack={[16]=0,[32]=10,[64]=20}
local function edges(item)
  local e=item.picture.edge
  if e then return e.left,e.right,e.top,e.bottom end
  local x,y=slack[item.w],slack[item.h]
  return x,x,y,y
end
local function bounds(item)
  local l,r,t,b=edges(item)
  return item.x+l,item.y+t,item.x+item.w-r,item.y+item.h-b
end

-- The Pokémon is hit where it is drawn, everything else up to 4 pixels away.
local function hit(item,x,y)
  if x<item.x or x>=item.x+item.w or y<item.y or y>=item.y+item.h then return false end
  x,y=x-item.x,y-item.y
  if item.kind=="mon" then return item.picture:solid(x,y) end
  for dy=-4,3 do for dx=-4,3 do if item.picture:solid(x+dx,y+dy) then return true end end end
  return false
end

local function remove(list,item)
  for i,one in ipairs(list) do if one==item then return table.remove(list,i) end end
end
local function shift(list,dx,dy) for _,item in ipairs(list) do item.x,item.y=item.x+dx,item.y+dy end end

-- Both lists of the stage go from the front to the back. What touches the
-- Pokémon when it is put down goes in front of it, the rest behind.
local function count(self) return #self.front+#self.back-(self.carry and self.carry.item==self.mon and 0 or 1) end
local function touchesMon(self,item)
  local left,top,right,bottom=bounds(item)
  local dx,dy,mon=floor((right-left)/3),floor((bottom-top)/3),self.mon
  for _,x in ipairs({left,left+dx,left+2*dx,right}) do
    for _,y in ipairs({top,top+dy,top+2*dy,bottom}) do
      if mon.picture:solid(x-mon.x,y-mon.y) then return true end
    end
  end
  return false
end

-- ------- the tray
local function fill(self)
  self.pages={[0]={},[1]={{},{}},[2]={{}}}
  for i=1,#last do self.pages[0][i]={} end
  for id=0,99 do
    for _=1,Profile.get(self.player,"accessories")[tostring(id)] or 0 do
      local item=accessory(self,id)
      item.x,item.y=tray.x+math.random(0,tray.w-item.w-1),tray.y+math.random(0,tray.h-item.h-1)
      table.insert(self.pages[0][pageOf(id)],item)
    end
  end
  for i,id in ipairs(Profile.get(self.player,"fashion").backdrops) do
    local cell,picture=(i-1)%9,Pictures.backdrop(self.cart,id)
    table.insert(self.pages[1][floor((i-1)/9)+1],{kind="backdrop",id=id,picture=picture,w=picture.w,h=picture.h,
      x=16+32*(cell%3),y=24+40*floor(cell/3)})
  end
  self.group,self.at=0,{[0]=1,[1]=1,[2]=1}
end
local function shown(self) return self.pages[self.group][self.at[self.group]] end

-- The old page falls out while the new one falls in, and with them the
-- bottom of the tray, which comes in two colours.
local function swap(self,group,page)
  if self.swap then return end
  local from=shown(self)
  self.group,self.at[group]=group,page
  self.swap={from=from,to=shown(self),state=0,falling={}}
end
local function falls(s,list,from,many)
  for _=1,many do
    if from==0 then break end
    s.falling[#s.falling+1]={item=list[from],left=3}
    from=from-1
  end
  return from
end
local function tickSwap(self)
  local s=self.swap
  if not s then return end
  if s.tab then
    s.tab=s.tab+1
    if s.tab>5 then self.tab,s.tab,s.landed=1-self.tab,nil,true end
  end
  if s.state==0 then
    shift(s.to,0,-132)
    s.tab,s.old,s.new,s.state=0,#s.from,#s.to,1
  elseif s.state==1 then
    s.old=falls(s,s.from,s.old,s.old+1)
    s.many,s.state=floor(s.new/2)+1,2
  elseif s.state==2 then
    s.new=falls(s,s.to,s.new,s.many)
    if s.new==0 then s.state,s.wait=3,0 end
  elseif s.state==3 then
    s.wait=s.wait+1
    if s.wait>3 and s.landed then s.state=4 end
  else
    shift(s.from,0,-132)
    self.swap=nil
    return
  end
  for i=#s.falling,1,-1 do
    local one=s.falling[i]
    one.item.y,one.left=one.item.y+44,one.left-1
    if one.left==0 then table.remove(s.falling,i) end
  end
end

-- The next page with something on it.
local function turn(self,by)
  local pages=self.pages[self.group]
  for i=1,#pages-1 do
    local page=(self.at[self.group]-1+i*by)%#pages+1
    if #pages[page]>0 then return swap(self,self.group,page) end
  end
end

-- ------- moving things
local function short(v) return v<0 and math.ceil(v) or floor(v) end
local function sendBack(self,item,x,y,list)
  local dx,dy=short((x-item.x)/4),short((y-item.y)/4)
  table.insert(self.flights,{item=item,dx=dx,dy=dy,x=x,y=y,left=4,list=list})
end
local function tickFlights(self)
  if self.swap then return end
  for i=#self.flights,1,-1 do
    local f=self.flights[i]
    f.left=f.left-1
    if f.left<0 or f.dx==0 and f.dy==0 then
      f.item.x,f.item.y=f.x,f.y
      table.insert(f.list,1,f.item)
      table.remove(self.flights,i)
      if not self.carry then self.over=false end
    else f.item.x,f.item.y=f.item.x+f.dx,f.item.y+f.dy end
  end
end

local function find(lists,x,y)
  for _,list in ipairs(lists) do
    for _,item in ipairs(list) do if hit(item,x,y) then return item,list end end
  end
end

local function grab(self,x,y)
  local item,list
  local on=within(stage,x,y)
  if on then item,list=find({self.front,self.back},x,y)
  elseif within(tray,x,y) then item,list=find({shown(self)},x,y) end
  if not item then return end
  remove(list,item)
  self.carry={item=item,list=list,on=on,dx=x-item.x,dy=y-item.y,x=item.x,y=item.y}
  self.over=true
  if item.kind=="backdrop" then self.backdrop=item.id end
  self:effect(item.kind=="backdrop" and applied or grabbed)
  if item.kind~="mon" then
    self:say(self.text:message(item.kind=="backdrop" and places or names,item.id) or "")
  end
end

-- What is on the Pokémon goes with it, and stops it at the edge.
local function carryMon(self,x,y)
  local mon=self.mon
  shift(self.front,x-mon.x,y-mon.y)
  mon.x,mon.y=x,y
end
local function moveMon(self,x,y)
  local mon=self.mon
  local l,r,t,b=edges(mon)
  if x+l<=stage.x then x=stage.x-l elseif x+80-r>=stage.x+stage.w then x=stage.x+stage.w-80+r end
  if y+t<=stage.y then y=stage.y-t elseif y+80-b>=stage.y+stage.h then y=stage.y+stage.h-80+b end
  carryMon(self,x,y)
  local farX,farY=0,0
  for _,item in ipairs(self.front) do
    local left,top,right,bottom=bounds(item)
    local dx=max(0,stage.x-left)
    if dx==0 then dx=min(0,stage.x+stage.w-right) end
    local dy=max(0,stage.y-top)
    if dy==0 then dy=min(0,stage.y+stage.h-bottom) end
    if abs(dx)>abs(farX) then farX=dx end
    if abs(dy)>abs(farY) then farY=dy end
  end
  carryMon(self,x+farX,y+farY)
end

local function drag(self,x,y)
  local held=self.carry
  if not held or held.item.kind=="backdrop" then return end
  x,y=x-held.dx,y-held.dy
  if held.item==self.mon then moveMon(self,x,y) else held.item.x,held.item.y=x,y end
end

local function letGo(self)
  local held=self.carry
  if not held then return end
  local item=held.item
  self.carry=nil
  if item==self.mon then
    table.insert(self.front,item)
    self.over=false
    return self:effect(grabbed)
  elseif item.kind=="backdrop" then return sendBack(self,item,held.x,held.y,held.list) end
  local left,top,right,bottom=bounds(item)
  if within(stage,left,top) and within(stage,right,bottom) then
    if count(self)<DressUp.limit then
      table.insert(touchesMon(self,item) and self.front or self.back,1,item)
      self.over=false
      return self:effect(placed)
    end
    self:effect(refused)
    self:say(self.text:message(bank,3))
    return sendBack(self,item,held.x,held.y,held.on and self.pages[0][pageOf(item.id)] or held.list)
  end
  local x,y=item.x,item.y
  if within(tray,x,y) and within(tray,x+item.w,y+item.h) then self:effect(grabbed)
  else
    x,y=held.x,held.y
    if held.on then x,y=tray.x+math.random(0,tray.w-item.w-1),tray.y+math.random(0,tray.h-item.h-1) end
    self:effect(refused)
  end
  sendBack(self,item,x,y,self.pages[0][pageOf(item.id)])
end

-- ------- the buttons: 1 next, 2 back, 3 Accessories, 4 backdrops, 5 DONE!
local buttons={{48,152,40,24,x=48},{8,152,40,24,x=8},{96,156,40,34,x=96},{136,156,40,34,x=136},{184,156,72,34,x=184}}
local keys={z=5,x=5,up=2,down=1,left=3,right=4}

local function tab(self,group)
  if self.group==group then return end
  -- A page that is still falling is left where it belongs.
  while self.swap do tickSwap(self) end
  self.group=group
end

-- state is 0 when it is pressed, 1 when it is let go, 2 while it is held and 3
-- when the stylus slides off. Everything happens at the press.
local function button(self,which,state)
  local looks=self.looks
  if which==3 or which==4 then
    looks[7-which],looks[which]=0,state==2 and 2 or 1
    if state==0 then
      self:effect(switched)
      tab(self,which-3)
    end
    return
  end
  looks[which]=state==0 and 1 or state==2 and 2 or 0
  if which==5 then
    if state==0 then self.label={15,4}
    elseif state==1 then self.label={19,self.label[2]}
    elseif state==3 then self.label={19,3} end
  end
  if state~=0 then return end
  self:effect(which==5 and finished or paged)
  if which==5 then self.done=not self.swap
  else turn(self,which==1 and 1 or -1) end
end

-- The original leaves all moving to the stylus. For a pad there is a hand:
-- the arrows move it, A takes hold and lets go, L and R go to the next thing,
-- and B or Select puts it away, which gives the buttons back their own job.
local function stops(self)
  local list={}
  for _,item in ipairs(shown(self)) do list[#list+1]=item end
  for _,items in ipairs({self.front,self.back}) do for _,item in ipairs(items) do list[#list+1]=item end end
  table.sort(list,function(a,b)
    local ax,bx=a.x+a.w/2,b.x+b.w/2
    if ax~=bx then return ax<bx end
    if a.y~=b.y then return a.y<b.y end
    return a.id<b.id
  end)
  return list
end
-- A place where touching gets this thing, near its middle, or none.
local function spotOf(self,item)
  local cx,cy=floor(item.x+item.w/2),floor(item.y+item.h/2)
  local on=within(stage,cx,cy)
  for r=0,40,4 do
    for dy=-r,r,4 do for dx=-r,r,4 do
      local x,y=cx+dx,cy+dy
      if max(abs(dx),abs(dy))==r and hit(item,x,y) and within(on and stage or tray,x,y) then
        if find(on and {self.front,self.back} or {shown(self)},x,y)==item then return x,y end
      end
    end end
  end
end
local directions={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function moveHand(self)
  local hand,key=self.hand,self.key
  if self.touch then
    self.hand=nil
    return
  end
  if key=="select" or key=="x" and hand and not hand.down then
    self.hand=not hand and {x=192,y=80} or nil
    self:effect(Screen.select)
    return
  end
  if not hand then return end
  for name,d in pairs(directions) do
    local ticks=self.held[name] or 0
    local step=ticks>12 and 3 or ticks>0 and 2 or key==name and 4 or 0
    hand.x,hand.y=min(251,max(2,hand.x+step*d[1])),min(189,max(2,hand.y+step*d[2]))
  end
  local by=key=="r" and 1 or key=="l" and -1
  if by and not hand.down then
    local list=stops(self)
    local at=hand.stop or by>0 and 0 or 1
    for _=1,#list do
      at=(at-1+by)%#list+1
      local x,y=spotOf(self,list[at])
      if x then
        hand.x,hand.y,hand.stop=x,y,at
        self:effect(Screen.select)
        break
      end
    end
  end
  -- What can't be carried is only tapped.
  hand.new=false
  if hand.down then
    local carries=self.carry and self.carry.item.kind~="backdrop"
    hand.down=hand.down+1
    if carries and (key=="z" or key=="x") or not carries and hand.down>6 then hand.down=nil end
  elseif key=="z" then hand.down,hand.new=1,true end
end

-- Where the stylus or the hand is, and whether it has just come down.
local function stylus(self)
  if self.touch then return floor(self.touch.x),floor(self.touch.y),true end
  local hand=self.hand
  if hand then
    if hand.down then return hand.x,hand.y,hand.new end
    return
  end
  local x,y=self:touching()
  if x then return floor(x),floor(y),false end
end

local function press(self,x,y,new)
  local at=self.pressed
  if at and not self.keyed then
    local b=buttons[at]
    if x and inside({x=x,y=y},b[1],b[2],b[3],b[4]) then button(self,at,2)
    else
      self.pressed=nil
      button(self,at,x and 3 or 1)
    end
  elseif new then
    for i,b in ipairs(buttons) do
      if inside({x=x,y=y},b[1],b[2],b[3],b[4]) then
        self.pressed=i
        button(self,i,0)
        break
      end
    end
  end
end

-- DressUpButtonPanel_HandleKeys: a key holds its button for two more frames.
local function pressKey(self)
  if self.keyed then
    self.keyed=self.keyed-1
    button(self,self.pressed,self.keyed==1 and 2 or 1)
    if self.keyed==0 then self.keyed,self.pressed=nil,nil end
  elseif not self.pressed and keys[self.key] then
    self.pressed,self.keyed=keys[self.key],2
    button(self,self.pressed,0)
  end
end

local function edit(self)
  local x,y,new=stylus(self)
  if new then grab(self,x,y) elseif x then drag(self,x,y) else letGo(self) end
  if not (x or self.hand or self.carry) then pressKey(self) end
  if not self.keyed then press(self,x,y,new) end
  moveHand(self)
  self.note=self.note and self.note>1 and self.note-1 or nil
end

-- ------- the scene
local function step(self,frames)
  for _=1,frames or 1 do
    yield()
    tickSwap(self)
    tickFlights(self)
  end
end

function DressUp:say(text)
  self.message={text=text}
  self.note=text~="" and 150 or nil
end

-- Both screens one after the other, the lower one first.
local function curtain(self,out)
  for side=1,2 do
    for i=1,6 do
      self.cover[side]=out and i/6 or 1-i/6
      self.dark=min(self.cover[1],self.cover[2])
      yield()
    end
  end
end

-- What a script would say in two lines: a page ends with a new one, or goes
-- on with its lower line on top.
local function explain(self)
  local text=self.text:message(bank,47,nil,true) or ""
  local top=""
  self.above=true
  for part,mark in (text.."\r"):gmatch("([^\r\f]*)([\r\f])") do
    local whole=top..part
    self.message={text=whole,shown=#top}
    local speed=TextSpeed(self.player.settings)/60
    repeat
      yield()
      local quick=self.key=="z" or self.key=="x" or self.touch or Input:isDown("a") or Input:isDown("b")
      self.message.shown=min(#whole,self.message.shown+(quick and 3 or speed))
    until self.message.shown>=#whole
    self.message.arrow=true
    self:wait()
    top=mark=="\f" and part:match("[^\n]*$").."\n" or ""
  end
  self.message={text=""}
  self.above=false
end

local function veil(self,out)
  for i=1,8 do
    self.veil=out and i/8 or 1-i/8
    step(self)
  end
end
local function slide(self,by)
  for i=0,8 do
    if i<8 then
      shift(self.front,8*by,-5*by)
      shift(self.back,8*by,-5*by)
    end
    if i>0 then self.panX,self.panY=self.panX+8*by,self.panY-5*by end
    step(self)
  end
end

local function finish(self)
  self.hand,self.over=nil,false
  swap(self,2,1)
  repeat step(self) until not self.swap and #self.flights==0
  veil(self,true)
  for _=1,8 do
    self.low=self.low+8
    step(self)
  end
  slide(self,-1)
  self.framed,self.question=1,self.text:message(bank,1)
  self.prompt={x=200,y=32,no=false,lit=true}
  veil(self,false)
  self.waving=self.tick
end
local function resume(self)
  self.waving,self.prompt=nil,{x=200,y=32,no=true,lit=true}
  veil(self,true)
  self.framed,self.question,self.prompt=0,nil,nil
  self.looks={0,0,1,0,0}
  self.label={19,3}
  self.panY=40
  slide(self,1)
  for _=1,8 do
    self.low=self.low-8
    step(self)
  end
  veil(self,false)
  swap(self,0,1)
  repeat step(self) until not self.swap
end

-- What is kept (DressUp_SaveDesign): everything where it stands now, from the
-- front to the back. rank says how many things are in front of the Pokémon.
local function design(self)
  local mon,record,p=self.mon,self.record,self.player
  local out={species=record.species,form=record.form,pid=record.pid,otId=record.otId or p.trainerId,
    otSecret=record.otSecret or not record.otId and p.secretId or nil,
    gender=record.gender,shiny=Shiny.of(p,record) or nil,nickname=record.nickname,
    trainer=p.name,x=mon.x+40,y=mon.y+40,backdrop=self.backdrop,word=Mail.none,items={},rank=0}
  for _,list in ipairs({self.front,self.back}) do
    for _,item in ipairs(list) do
      if item==mon then out.rank=#out.items
      else out.items[#out.items+1]={id=item.id,x=item.x,y=item.y} end
    end
  end
  return out
end

function DressUp:run()
  curtain(self,false)
  if self.explains then explain(self) end
  if not self.game.stylus then self.hand={x=192,y=80} end
  while true do
    self.done=nil
    repeat
      step(self)
      edit(self)
    until self.done
    if self.carry then letGo(self) end
    finish(self)
    if self:ask(200,32) then
      self.question=self.text:message(bank,2)
      local kept=self:ask(200,32) and design(self) or nil
      self.prompt={x=200,y=32,no=not kept,lit=true}
      if kept then
        Profile.get(self.player,"fashion").pictures["1"]=kept
        Records.score(self.player,8)
      end
      curtain(self,true)
      return kept~=nil
    end
    resume(self)
  end
end

-- done gets whether a picture was saved.
function DressUp.open(game,record,explains,done)
  local cart=game.cart
  local picture=Pictures.mon(cart,record.species,record.gender,record.form,Shiny.of(game.player,record),record.pid)
  local mon={kind="mon",id=0,picture=picture,w=80,h=80,x=152,y=16}
  local self=Screen.open(DressUp,game,{record=record,explains=explains,mon=mon,front={mon},back={},flights={},
    looks={0,0,2,0,0},label={19,3},tab=0,backdrop=0,framed=0,veil=0,low=0,panX=0,panY=0,cover={1,1}},done)
  self.message={text=""}
  fill(self)
  return self
end

-- ------- drawing
local function clip(area)
  if not area then return g.setScissor() end
  local x,y=g.transformPoint(area.x,area.y)
  local right,bottom=g.transformPoint(area.x+area.w,area.y+area.h)
  g.setScissor(x,y,right-x,bottom-y)
end
local function drawItem(item) g.draw(item.picture:image(),item.x,item.y) end
local function drawList(list)
  for i=#list,1,-1 do drawItem(list[i]) end
end

local function drawBackdrop(self,id,x,y,since)
  local other=since and floor((self.tick-since)/17)%2==1
  g.draw(Pictures.screen(self.cart,0x86+4*id,(other and 0x89 or 0x88)+4*id,0x87+4*id),x,y)
end

local function drawThings(self)
  local held,swapping=self.carry,self.swap
  if swapping then
    if swapping.state>0 then drawList(swapping.to) end
    drawList(swapping.from)
  else drawList(shown(self)) end
  drawList(self.back)
  -- A Pokémon that is moved stays behind what is on it.
  if held and held.item==self.mon then drawItem(self.mon) end
  drawList(self.front)
  for _,f in ipairs(self.flights) do drawItem(f.item) end
  if held and held.item~=self.mon then drawItem(held.item) end
end

-- A background as large as the space it scrolls in.
local function scrolled(image,x,y)
  x,y=x%256,y%256
  for _,left in ipairs({x,x-256}) do for _,top in ipairs({y,y-256}) do g.draw(image,left,top) end end
end

local panel={}
for i=1,5 do panel[i]={path=path,tiles=0x68+3*i,cells=0x67+3*i,anims=0x66+3*i,colors=0x68} end

-- The letters of DONE! have edges as well: their third colour, which Font
-- leaves out.
local function drawLabel(self,text,x,y,palette)
  local font=self:font(2)
  local colors=self:colors(path,0x78)
  local first=16*(palette-3)
  self.edges=self.edges or Ui.outline(font,text)
  g.setColor(colors[first+3])
  g.draw(self.edges,x,y)
  g.setColor(1,1,1)
  font:draw(text,x,y,{color=colors[first+1],shadow=colors[first+2]})
end

function DressUp:drawLower()
  self.side=1
  local cart=self.cart
  local function frame()
    local light=1-self.veil
    g.setColor(light,light,light)
    scrolled(Pictures.screen(cart,0x79+2*self.framed,0x7A+2*self.framed,0x85),self.panX,
      self.framed==0 and self.panY or 0)
    g.setColor(1,1,1)
  end
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  local light=1-self.veil
  g.setColor(light,light,light)
  if self.framed==0 then
    local fallen=self.swap and self.swap.tab
    g.draw(Pictures.screen(cart,0x81+2*self.tab,0x82+2*self.tab,0x85),8,17+25*(fallen or 0))
    if fallen then
      g.draw(Pictures.screen(cart,0x83-2*self.tab,0x84-2*self.tab,0x85),8,25*fallen-111)
    end
  end
  g.setColor(1,1,1)
  drawBackdrop(self,self.backdrop,136+self.panX,16+self.panY,self.waving)
  if self.over then
    frame()
    clip({x=10,y=18,w=236,h=125})
    drawThings(self)
    clip()
  else
    drawThings(self)
    frame()
  end
  for i,b in ipairs(buttons) do self:sprite(panel[i],0,b.x,144+self.low,nil,self.looks[i]) end
  local text=self.text:message(bank,0)
  drawLabel(self,text,184+floor((72-self:font(2):width(text))/2),144+self.low+self.label[1],self.label[2])
  if self.question then
    g.push()
    g.translate(0,-160)
    self:drawWindow(self.question,2)
    g.pop()
    self:drawPrompt()
    g.setColor(0,0,0,self.veil)
    g.rectangle("fill",0,0,256,32)
    g.rectangle("fill",200,32,48,64)
    g.setColor(1,1,1)
  end
  if self.hand then self:drawHand(self.hand) end
  -- With one screen a name shows for a while where the upper frame is.
  if not self.game.dualScreen and self.note then
    g.push()
    g.translate(0,-160)
    self:drawWindow(self.message.text,2)
    g.pop()
  end
end

-- A window in the player's frame at the bottom.
function DressUp:drawWindow(text,rows)
  local kept=self.message
  self.message={text=text}
  self:drawMessage(rows)
  self.message=kept
end

function DressUp:drawHand(hand) Ui.hand(self,hand) end

local icons={path=path,tiles=103,cells=102,anims=101,colors=225}
function DressUp:drawUpper()
  self.side=2
  g.draw(Pictures.screen(self.cart,0xE0,0xE2,0xE1,{opaque=true}))
  local used=count(self)
  for i=0,DressUp.limit-1 do self:sprite(icons,i<used and 0 or 1,38+18*i,104) end
  self:drawMessage(4)
  if self.message.arrow then self.hud:arrow(self.tick/60,self.hud.frameId) end
end

function DressUp:shade()
  g.setColor(0,0,0,self.cover and self.cover[self.side or 1] or self.dark)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

-- ------- the pictures on the wall
local Wall=Screen.class()
function Wall:run()
  yield()
  self:fade(false,6)
  repeat yield() until self.key=="z" or self.key=="x" or self.touch
  self:effect(Screen.decide)
  self:fade(true,6)
end

-- entry is 0 for the player's own picture. The others come from friends.
function DressUp.saved(p,entry) return Profile.get(p,"fashion").pictures[tostring(entry+1)] end
function DressUp.show(game,entry,done)
  local picture=assert(DressUp.saved(game.player,entry),"There is no such picture")
  return Screen.open(Wall,game,{saved=picture,above=true},done)
end

local sign={path=path,tiles=0xE9,cells=0xE8,anims=0xE7,colors=0xEA}
-- A picture at its place in the frame. It was kept as it stood 40 pixels lower.
function DressUp.paint(self,picture)
  local cart=self.cart
  local mon=Pictures.mon(cart,picture.species,picture.gender,picture.form,picture.shiny,picture.pid)
  drawBackdrop(self,picture.backdrop,72,16)
  for i=#picture.items,0,-1 do
    if i==picture.rank then g.draw(mon:image(),picture.x-40,picture.y-80) end
    local item=picture.items[i]
    if item then g.draw(Pictures.accessory(cart,item.id):image(),item.x,item.y-40) end
  end
end
function Wall:drawUpper()
  local cart,picture=self.cart,self.saved
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  DressUp.paint(self,picture)
  g.draw(Pictures.screen(cart,0x7D,0x80,0x7E,{bank=1}))
  self:sprite(sign,5,48,144)
  local font,colors=self:font(0),self:colors("a/0/1/6",7)
  local ink={color=colors[1],shadow=colors[2]}
  for i,text in ipairs({picture.trainer or "",self.text:message(bank,45,Mail.word(cart,picture.word) or "") or ""}) do
    font:draw(text,128-floor(font:width(text)/2),131+20*i,ink)
  end
end
function Wall:drawLower()
  g.draw(self:picture("lower",Art.screen,"a/2/3/7",1,9,0,{opaque=true}))
end

return DressUp
