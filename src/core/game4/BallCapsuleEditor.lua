-- The Ball Capsule editor that the PC opens (ball_capsule_editor.c): the
-- twelve capsules, the seal case and the preview. The capsules are on the
-- lower screen with the chosen one above them. While one is decorated the
-- case comes down and the message goes up. The scene is a coroutine with one
-- update for each tick, as in Hatch.lua, and its order is that of the original
-- state machine. BallCapsuleView.lua draws it.
local Ball=require("src.core.game4.battle.Ball")
local Capsules=require("src.core.game4.BallCapsules")
local Input=require("src.core.Input")
local Movement=require("src.core.game4.field.Movement")
local Particles=require("src.core.game4.battle.Particles")
local Party=require("src.core.game4.Party")
local Portrait=require("src.core.game4.battle.Portrait")
local Preferences=require("src.core.game4.Preferences")
local Records=require("src.core.game4.Records")
local Sound=require("src.core.game4.field.Sound")
local View=require("src.core.game4.BallCapsuleView")
local Editor={}
Editor.__index=Editor
local floor,min,max=math.floor,math.min,math.max
local yield=coroutine.yield
local decide,refuse,turn,burst=1501,1522,1732,1733
local pickUp,putDown,finish,answer=1515,1514,1506,1508
local steps={up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Lines of message bank 11, which are also the entries of the menu.
local EDIT,QUIT,SET,REMOVE,SWITCH=0,1,2,3,4

local function effect(self,id) Sound.effect(self.game,id) end

-- ------- input

-- The next update. Returns a new key, or where a new touch is. A direction
-- that is held comes again after eight ticks and then every four.
local function tick(self)
  yield()
  local down=self.down
  local again
  for dir in pairs(steps) do
    down[dir]=Input.state and Input:isDown(dir) and (down[dir] or 0)+1 or 0
    if down[dir]>8 and (down[dir]-9)%4==0 then again=dir end
  end
  local event=table.remove(self.queue,1)
  if not event then return again end
  return event.key,event.x,event.y
end

local function wait(ticks) for _=1,ticks do yield() end end

local function clear(self) self.queue={} end

function Editor:action(key)
  if self.party then return self.party:keypressed(key) end
  self.queue[#self.queue+1]={key=key=="escape" and "x" or key}
end

function Editor:pointer(x,y)
  if self.party then return self.party:mousepressed(x*2,y*2,1) end
  self.penX,self.penY=floor(x),floor(y)
  self.queue[#self.queue+1]={x=self.penX,y=self.penY}
end

-- Where the stylus is while it touches the screen. Touches reach the port as
-- a mouse too. Beside the picture it stays at the edge where it left.
function Editor:stylus()
  local mouse=require("src.core.ds.Companion").mouse()
  if not (mouse and mouse.isDown and mouse.isDown(1)) then return end
  local x,y=mouse.getPosition()
  x,y=Preferences.touch(x,y,self.game.dualScreen)
  if x then self.penX,self.penY=floor(x/2),floor(y/2) end
  return self.penX,self.penY
end

-- Any of the buttons or a touch.
local function pause(self)
  clear(self)
  repeat
    local key,x=tick(self)
  until x or key and key~="l" and key~="r"
end

local function fade(self,out)
  for i=1,6 do
    self.black=out and i/6 or 1-i/6
    yield()
  end
  clear(self)
end

-- PaletteData_BeginPaletteFade in steps of two, to 10 of 16 parts black.
local function darken(self,on)
  for i=2,10,2 do
    self.dark=on and i or 10-i
    yield()
  end
end

-- ------- the seals on the capsule: eight slots, false where there is none.
-- The one with the lowest rank is in front.

local function snapshot(self)
  self.stored={}
  for i=1,Capsules.slots do
    local seal=self.slots[i]
    self.stored[i]=seal and {id=seal.id,x=seal.x,y=seal.y}
  end
end

local function open(self)
  local design=Capsules.design(self.player,self.number) or {}
  self.slots={}
  for i=1,Capsules.slots do
    local seal=design[i]
    self.slots[i]=seal and {id=seal.id,x=seal.x,y=seal.y,rank=0} or false
  end
  snapshot(self)
end

local function changed(self)
  for i=1,Capsules.slots do
    local a,b=self.slots[i],self.stored[i]
    if (a and true)~=(b and true) or a and (a.id~=b.id or a.x~=b.x or a.y~=b.y) then return true end
  end
  return false
end

local function seals(slots)
  local list={}
  for i=1,Capsules.slots do if slots[i] then list[#list+1]=slots[i] end end
  return list
end

local function store(self)
  Capsules.store(self.player,self.number,seals(self.slots))
  Capsules.tidy(self.player)
  snapshot(self)
end

-- BallCapsuleEditor_SortSeals. The original's way of sorting also turns
-- around those of the same rank, so it is kept.
local function sort(self)
  if not self.unsorted then return end
  self.unsorted=false
  local list=self.slots
  local function rank(i) return list[i] and list[i].rank or 255 end
  for i=1,Capsules.slots-1 do
    for j=Capsules.slots,i+1,-1 do
      if rank(j-1)>=rank(j) then list[j-1],list[j]=list[j],list[j-1] end
    end
  end
  for i=1,Capsules.slots do if list[i] then list[i].rank=i-1 end end
end

local function front(self,index)
  for i=1,Capsules.slots do
    local seal=self.slots[i]
    if seal then seal.rank=i==index and 0 or seal.rank==0 and 1 or seal.rank+2 end
  end
end

local function name(self,id)
  local _,line=Capsules.seal(self.cart,id)
  return self.game.dialogue:message(15,line)
end

-- ------- the seal case

-- gBallCapsuleEditorHitboxes for the case, a middle and half a size for the
-- buttons: two for the pages, the preview, OK and Cancel.
local buttons={{27,124,13,10},{67,124,13,10},{32,171,16,12},{104,171,28,12},{192,171,28,12}}
Editor.buttons=buttons
local PREVIEW,OK,CANCEL=3,4,5

local function targets(self)
  local list=self.areas
  if not list then
    list={}
    local r=require("src.import.gen5.Binary").reader(self.cart:tableAt(57,0x4634,0x20))
    for i=0,7 do
      list[i+1]={x=r.u8(i*4+2),y=r.u8(i*4),w=r.u8(i*4+3)-r.u8(i*4+2),h=r.u8(i*4+1)-r.u8(i*4),case=i+1}
    end
    for i,b in ipairs(buttons) do list[8+i]={x=b[1]-b[3],y=b[2]-b[4],w=2*b[3],h=2*b[4],button=i} end
    self.areas=list
  end
  local all={}
  for i,area in ipairs(list) do all[i]=area end
  for i=1,Capsules.slots do
    local seal=self.slots[i]
    if seal then all[#all+1]={x=seal.x-10,y=seal.y-10,w=20,h=20,slot=i} end
  end
  return all
end
Editor.targets=targets

-- The kind at a place of the page, 1 to 8.
function Editor:kind(place) return self.kinds[self.page*8+place] end

-- A new seal in the hand, from the case.
local function take(self,place,x,y)
  local id,free=self:kind(place),nil
  for i=Capsules.slots,1,-1 do if not self.slots[i] then free=i end end
  if not free then
    self.message=15
    return effect(self,refuse)
  elseif not id then return
  elseif not Capsules.change(self.player,id,-1) then
    self.message=16
    return effect(self,refuse)
  end
  self.slots[free]={id=id,x=x,y=y,rank=0}
  front(self,free)
  self.held,self.from,self.message=free,place,name(self,id)
  effect(self,pickUp)
end

local function lift(self,index)
  front(self,index)
  self.held,self.from,self.message=index,1,name(self,self.slots[index].id)
  effect(self,pickUp)
end

-- More than 60 pixels from the middle is beside the capsule, and the seal
-- goes back into the case.
local function drop(self)
  local seal=self.slots[self.held]
  local away=floor(math.sqrt((seal.x-Capsules.x)^2+(seal.y-Capsules.y)^2))
  if away>60 then
    local owned,key=Capsules.case(self.player).owned,tostring(seal.id)
    owned[key]=min(Capsules.most,(owned[key] or 0)+1)
    self.slots[self.held]=false
    if self.pad then self.focus={case=self.from} end
  elseif self.pad then self.focus={slot=self.held} end
  self.held,self.pad,self.message=nil,nil,""
  effect(self,putDown)
end

-- A held seal follows the stylus until it is lifted. With the pad it moves by
-- one pixel, then faster, and A lets go.
local function carry(self,key,x)
  if x then self.pad=nil end
  local seal=self.slots[self.held]
  if key=="x" or key=="select" or key=="z" and not self.pad then effect(self,refuse) end
  if not self.pad then
    local u,v=self:stylus()
    if not u then return drop(self) end
    seal.x,seal.y=u,v
    self.message=name(self,seal.id)
  elseif key=="z" then drop(self)
  else
    for dir,d in pairs(steps) do
      local by=self.down[dir]>6 and 2 or key==dir and 1 or 0
      seal.x,seal.y=max(0,min(255,seal.x+d[1]*by)),max(0,min(191,seal.y+d[2]*by))
    end
  end
end

local function push(self,button)
  self.pressed={button=button,tick=0}
  if button<=2 then
    self.page=(self.page+(button==1 and -1 or 1))%self.pages
    return effect(self,turn)
  end
  effect(self,button==OK and finish or decide)
  return button
end

local function touch(self,x,y)
  local found
  self.focus=nil
  for _,area in ipairs(targets(self)) do
    if x>=area.x and x<area.x+area.w and y>=area.y and y<area.y+area.h then
      if area.case then return take(self,area.case,x,y) end
      if area.button then return push(self,area.button) end
      found=found or area.slot
    end
  end
  if found then lift(self,found) end
end

-- The original only takes seals with the stylus and leaves the +Control Pad
-- free. Here it moves a frame from one thing on the screen to the next, and A
-- is a touch there. Without the frame A is OK, as it was.
function Editor:focused()
  local focus=self.focus
  for _,area in ipairs(focus and targets(self) or {}) do
    if area.case==focus.case and area.button==focus.button and area.slot==focus.slot then return area end
  end
end

local function seek(self,dir)
  local at=self:focused()
  if not at then self.focus={case=1} return effect(self,Sound.select) end
  local d=steps[dir]
  local best,nearest
  for _,area in ipairs(targets(self)) do
    local dx,dy=area.x+area.w/2-at.x-at.w/2,area.y+area.h/2-at.y-at.h/2
    local ahead,beside=dx*d[1]+dy*d[2],math.abs(dx*d[2]+dy*d[1])
    if ahead>2 and (not nearest or ahead+2*beside<nearest) then best,nearest=area,ahead+2*beside end
  end
  if not best then return end
  self.focus={case=best.case,button=best.button,slot=best.slot}
  effect(self,Sound.select)
end

local function press(self,key)
  local at=key=="z" and self:focused()
  if at then
    if at.button then return push(self,at.button) end
    if at.case then take(self,at.case,Capsules.x,Capsules.y) else lift(self,at.slot) end
    self.pad=self.held and true or nil
  elseif steps[key] then seek(self,key)
  elseif key=="z" then return push(self,OK)
  elseif key=="x" then return push(self,CANCEL)
  elseif key=="select" then return push(self,PREVIEW) end
end

-- "Quit without changing the Capsule design?"
local function ask(self)
  darken(self,true)
  clear(self)
  local q={choice=1}
  self.question=q
  while true do
    local key,x,y=tick(self)
    if x and x>=200 and x<248 and y>=48 and y<112 then
      q.choice=y<80 and 1 or 2
      break
    elseif key=="z" then break
    elseif key=="x" then q.choice=2 break
    elseif key=="up" or key=="down" then
      q.choice=3-q.choice
      effect(self,Sound.select)
    end
  end
  effect(self,answer)
  for t=0,7 do
    q.plain=floor(t/2)%2==1
    yield()
  end
  self.question=nil
  darken(self,false)
  return q.choice==1
end

-- "Confirming...": the wearer, or else the first that isn't an Egg, comes out
-- of its Ball on the upper screen as an opponent would.
local function preview(self)
  local party=self.player.party
  local mon=party[Capsules.wearer(self.player,self.number) or 0]
  for _,record in ipairs(party) do if not mon and not record.egg then mon=record end end
  if not mon then return end
  self.message=13
  darken(self,true)
  local a={kind="send",mon=mon,ball=mon.ball or 4,open=Ball.foeOpen,gone=Ball.foeGone,wait=0,frame=0,clouds={}}
  Ball.start(a,nil,self.game.time)
  a.toX,a.toY=Ball.target(false)
  local x,y=Ball.light(false)
  local show={mon=mon,anim=a,size=0}
  self.show=show
  a.seals={Capsules.show(self.cart,seals(self.slots),x,y,a.open)}
  local over=a.open+a.seals[1].length
  repeat
    if a.frame==a.open then effect(self,burst) end
    show.size=max(0,min(8,a.frame-a.open))
    yield()
    a.frame=a.frame+1
  until a.frame>=max(a.gone,a.open+8)
  show.size,show.entry=8,a.frame
  local length=math.ceil(30*Portrait.timing(self.cart,mon.species,false).duration)
  while a.frame<max(over,show.entry+length)+30 do
    yield()
    a.frame=a.frame+1
  end
  -- It goes back the way a partner does.
  a={kind="recall",ball=a.ball,frame=0,closed=33,length=33,clouds={},toX=a.toX,toY=a.toY}
  show.anim,show.entry=a,nil
  for i=0,1 do Particles.add(a,self.cart,{bank=2052,id=i,at=7},0,{x=a.toX,y=a.toY},{x=a.toX,y=a.toY}) end
  while a.frame<a.closed do
    show.size=max(0,7-a.frame)
    yield()
    a.frame=a.frame+1
  end
  self.show=nil
  darken(self,false)
  self.message=""
  clear(self)
end

local function edit(self)
  local case=Capsules.case(self.player)
  local owned,before={},seals(self.stored)
  for key,count in pairs(case.owned) do owned[key]=count end
  self.unsorted=false
  fade(self,true)
  self.editing,self.message=true,""
  fade(self)
  self.active=true
  local chosen
  while true do
    local key,x,y=tick(self)
    chosen=nil
    if self.held then carry(self,key,x)
    elseif x then chosen=touch(self,x,y)
    elseif key then chosen=press(self,key) end
    self.active=chosen==nil
    if chosen==PREVIEW then
      preview(self)
      self.active=true
    elseif chosen==OK then break
    elseif chosen==CANCEL then
      if not changed(self) then break end
      if ask(self) then
        -- Everything is as it was, and that is what gets saved.
        case.owned=owned
        Capsules.store(self.player,self.number,before)
        open(self)
        chosen=OK
        break
      end
      self.active=true
    end
  end
  self.active,self.focus=false,nil
  if chosen==OK then
    self.message=12
    if changed(self) then self.unsorted=true end
    store(self)
    Records.score(self.player,7)
    wait(20)
  end
  fade(self,true)
  self.editing,self.message,self.prompt=false,nil,7
  fade(self)
end

-- ------- the twelve capsules

-- BallCapsuleEditor_GetTouchedCapsule: 0 is the button to leave.
local function capsuleAt(x,y)
  for i=0,Capsules.count-1 do
    if (x-40-i%4*56)^2+(y-24-floor(i/4)*56)^2<24*24 then return i+1 end
  end
  if x>=192 and y>=168 then return 0 end
end

local function beside(number,key)
  local i=number-1
  if key=="right" then i=(i+1)%Capsules.count
  elseif key=="left" then i=(i-1)%Capsules.count
  elseif key=="up" and i>=4 then i=i-4
  elseif key=="down" and i<8 then i=i+4 end
  return i+1
end

-- TouchscreenListMenu with what can be done to this capsule.
local function choose(self)
  local sealed=Capsules.design(self.player,self.number)
  local menu={choice=1,items={EDIT,SWITCH,QUIT}}
  if sealed then table.insert(menu.items,1,Capsules.wearer(self.player,self.number) and REMOVE or SET) end
  self.menu,self.prompt=menu,8
  effect(self,Sound.select)
  local count=#menu.items
  while true do
    local key,x,y=tick(self)
    if x and x>=184 and x<248 then
      local top=(24-3*count)*8
      local row=floor((y-top)/24)
      if row>=0 and row<count and (y-top)%24<16 then menu.choice,key=row+1,"z" end
    end
    if key=="z" or key=="x" or key=="up" or key=="down" then effect(self,Sound.select) end
    if key=="x" then
      self.menu=nil
      return
    elseif key=="z" then
      for left=8,0,-1 do
        menu.lit=floor((left+1)/2)%2==0
        yield()
      end
      self.menu=nil
      clear(self)
      return menu.items[menu.choice]
    elseif key=="up" then menu.choice=(menu.choice-2)%count+1
    elseif key=="down" then menu.choice=menu.choice%count+1 end
  end
end

local function say(self,line)
  self.message=line
  pause(self)
  self.message=nil
end

local function switch(self)
  self.other,self.prompt=self.number,10
  while true do
    local key,x,y=tick(self)
    local at=x and capsuleAt(x,y)
    if at==0 then key="x" elseif at then self.other,key=at,"z" end
    if key=="x" or key=="z" and self.other==self.number then
      effect(self,decide)
      break
    elseif key=="z" then
      Capsules.switch(self.player,self.number,self.other)
      self.number=self.other
      effect(self,Sound.select)
      say(self,11)
      break
    elseif steps[key] then
      at=beside(self.other,key)
      if at~=self.other then
        self.other=at
        effect(self,Sound.select)
      end
    end
  end
  self.other=nil
end

-- Returns whether a Pokémon is to get the capsule.
local function design(self)
  Capsules.tidy(self.player)
  open(self)
  self.prompt=7
  fade(self)
  while true do
    self.prompt=7
    local key,x,y=tick(self)
    local at=x and capsuleAt(x,y) or steps[key] and beside(self.number,key)
    if at==0 then key="x" end
    if key=="x" then
      effect(self,decide)
      fade(self,true)
      return false
    end
    if at and (x or at~=self.number) then
      sort(self)
      store(self)
      self.number=at
      open(self)
      if not x then effect(self,Sound.select) end
    end
    if key=="z" or at and x then
      local item=choose(self)
      if item==SET then
        sort(self)
        store(self)
        fade(self,true)
        return true
      elseif item==EDIT then edit(self)
      elseif item==SWITCH then switch(self)
      elseif item==REMOVE then
        Capsules.remove(self.player,self.number)
        say(self,9)
      end
    end
  end
end

-- ------- the party, to choose who gets the capsule
-- (PARTY_MENU_CONTEXT_ATTACH_CAPSULE)

local setMenu={{128,24,128,32,149},{200,152,56,40,135},text=43}
local function attach(self)
  local done=false
  local function close() done=true end
  local party=Party.new(self.cart,self.player,close,close,35)
  local input=party.keypressed
  party.audio,party.game=self.game.audio,self.game
  function party.keypressed(menu,key)
    if self.black>0 or done then return end
    local confirm,back=key=="z" or key=="return" or key=="space",key=="x" or key=="escape" or key=="backspace"
    local record=self.player.party[menu.cursor]
    if menu.notice then
      if confirm or back then close() end
    elseif not confirm or not menu.buttons and not record then return input(menu,key)
    elseif not menu.buttons then
      if record.egg then return Sound.effect(menu,refuse) end
      Sound.effect(menu,Sound.select)
      menu.buttons,menu.choice=setMenu,1
    elseif menu.choice==2 then return input(menu,"x")
    else
      Sound.effect(menu,Sound.select)
      menu.buttons=nil
      menu.notice=record.capsule and 119 or 118
      record.capsule=record.capsule or self.number
    end
  end
  self.party=party
  fade(self)
  while not done do yield() end
  fade(self,true)
  self.party=nil
end

-- ------- the screen itself

local function scene(self)
  while design(self) do attach(self) end
end

function Editor.new(game,done)
  local p=game.player
  local kinds=Capsules.kinds(p)
  return setmetatable({game=game,cart=game.cart,player=p,done=done,number=1,page=0,
    kinds=kinds,pages=max(1,math.ceil(#kinds/8)),slots={},stored={},queue={},down={},
    black=1,dark=0,prompt=7,time=0,tick=0,arrows=0,thread=coroutine.create(scene)},Editor)
end

function Editor:update(dt)
  if not self.thread then return end
  if self.party then self.party:update(dt) end
  self.time=self.time+dt
  while self.thread and (self.tick+1)/Movement.rate<=self.time+1e-6 do
    self.tick=self.tick+1
    if self.active then self.arrows=self.arrows+1 end
    local pressed=self.pressed
    if pressed then
      pressed.tick=pressed.tick+1
      if pressed.tick>=6 then self.pressed=nil end
    end
    local ok,problem=coroutine.resume(self.thread,self)
    if not ok then error(debug.traceback(self.thread,problem),0) end
    if coroutine.status(self.thread)=="dead" then
      self.thread=nil
      self.done()
    end
  end
end

function Editor:draw()
  if self.party then self.party:draw() else View.draw(self) end
  View.cover(self)
end

return Editor
