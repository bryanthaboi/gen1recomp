-- Voltorb Flip in the Game Corners (voltorb_flip.c, voltorb_flip_tasks.c and
-- voltorb_flip_input.c). The original steps through a table of tasks once per
-- 30 Hz update. Each is one row of flow here, run by a coroutine that yields
-- between updates. The cards are on the lower screen, the Coins on the upper.
local Animation=require("src.import.gen5.Animation")
local Board=require("src.core.game4.voltorb.Board")
local Input=require("src.core.Input")
local Lz=require("src.import.gen5.Lz")
local Movement=require("src.core.game4.field.Movement")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Sound=require("src.core.game4.field.Sound")
local Words=require("src.core.game4.voltorb.Words")
local VoltorbFlip={bank=39}
VoltorbFlip.__index=VoltorbFlip
local yield,floor,max,min=coroutine.yield,math.floor,math.max,math.min
local VOLTORB,most=Board.VOLTORB,Board.most
-- The places of the cursor besides the 25 cards.
local MEMO,QUIT=25,26
local SELECT,DECIDE,BACK,MARK,REFUSE,SLIDE=1500,1501,1509,1514,1523,1535
local COUNT,HUSH,BURST,PAY,PAID,TURN,RISE,DROP=2334,2343,2345,2346,2347,2348,2360,2362
local CLEAR,TENSE,LOST=1203,1204,1205

-- ------- sounds and small things

local function sound(self,id)
  Sound.effect(self,id)
  self.heard[id]=true
end
local function playing(self,id)
  local audio=self.audio
  return audio and audio.effectPlaying and audio:effectPlaying(id) or false
end
local function anyPlaying(self)
  for id in pairs(self.heard) do
    if playing(self,id) then return true end
    self.heard[id]=nil
  end
  return false
end
local function fanfare(self,id)
  if self.audio and self.audio.fanfare then self.audio:fanfare(id) end
end
local function cheering(self)
  return self.audio and self.audio.fanfarePlaying and self.audio:fanfarePlaying() or false
end

local function say(self,id,values)
  self.words:say(id,values)
  self.box="main"
end
-- The line below the cards appears all at once.
local function note(self,id,values)
  self.words:show(id,values)
  self.box="small"
end
local function read(self) while not self.words:finished() do yield() end end
local function pressed(self) return self.key~=nil or self.tap~=nil end

-- Everything but the text gets darker behind a message, by two sixteenths
-- each update. Marking a card with the buttons darkens the table only.
local function dim(self)
  if not self.dimmed then self.dimmed,self.shade=true,{at=0,goal=8,step=2} end
end
local function undim(self) self.dimmed,self.shade=false,{at=8,goal=0,step=2} end
local function dimTable(self)
  if not self.dimmed then self.dimmed,self.shade=true,{at=0,goal=6,step=6,table=true} end
end
local function undimTable(self) self.dimmed,self.shade=false,{at=6,goal=0,step=6,table=true} end

-- Pictures play two of their frames in each update.
local function play(self,name,id) self.sprites[name]={id=id,at=self.tick} end
local function moving(self,name)
  local s=self.sprites[name]
  return s and (self.tick-s.at)*2<Animation.duration(self.moves,s.id) or false
end
local function settled(self) return not (moving(self,"quit") or moving(self,"memo") or moving(self,"back")) end

-- The numbers beside the cards are a copy. They stay until the next print.
local function numbers(self)
  local b=self.board
  self.sides={points={row={},col={}},voltorbs={row={},col={}}}
  for name,axes in pairs(self.sides) do
    for axis,list in pairs(axes) do
      for i=0,4 do list[i]=b[name][axis][i] end
    end
  end
end

-- ------- buttons and touch

local function inside(at,x,y,w,h) return at[1]>=x and at[1]<x+w and at[2]>=y and at[2]<y+h end

-- The card or button under the stylus.
local function hit(at)
  if inside(at,192,8,64,64) then return MEMO elseif inside(at,192,160,64,32) then return QUIT end
  local col,row=floor((at[1]-8)/32),floor((at[2]-8)/32)
  if col>=0 and col<5 and row>=0 and row<5 and inside(at,8+32*col,8+32*row,24,24) then return row*5+col end
end

local pads={[0]={200,80},{224,80},{200,104},{224,104},{224,128}}
VoltorbFlip.pads=pads
-- The mark or Back button of the Memo window under the stylus.
local function padHit(at)
  for i=0,4 do if inside(at,pads[i][1],pads[i][2],24,24) then return i end end
end

local function neighbor(self,dir)
  local at=self.at
  if at==MEMO or at==QUIT then
    if dir=="up" then return MEMO elseif dir=="down" then return QUIT end
    -- Back to the row that the buttons chose last.
    return self.row*5+(dir=="left" and 4 or 0)
  end
  local row,col=floor(at/5),at%5
  if dir=="up" then return (row+4)%5*5+col elseif dir=="down" then return (row+1)%5*5+col end
  if dir=="left" and col>0 then return at-1 elseif dir=="right" and col<4 then return at+1 end
  return row<3 and MEMO or QUIT
end

-- What the player does with the cards: "card", "memo", "quit", "back" or the
-- number of a mark. self.touched tells a touch from a button.
local function input(self)
  local tap=self.tap
  local at=tap and hit(tap)
  self.touched=at~=nil
  if at==MEMO then return "memo" end
  if at then
    self.at=at
    sound(self,SELECT)
    return at==QUIT and "quit" or "card"
  end
  if self.move then
    local to=neighbor(self,self.move)
    if to~=self.at then
      self.at=to
      if to<25 then self.row=floor(to/5) end
      sound(self,SELECT)
    end
    return
  end
  if self.key=="z" then
    if self.at==QUIT then return "quit" elseif self.at==MEMO then self.at=0; return "memo" end
    return "card"
  elseif self.key=="select" then
    if self.at>=25 then self.at=0 end
    return "memo"
  elseif self.key=="x" then return "back" end
  local mark=tap and self.pencil and self.at<25 and padHit(tap)
  return mark and mark<4 and mark or nil
end

-- The same for the buttons of the Memo window, when they have the cursor.
local function padInput(self)
  self.touched=false
  if self.key=="select" then return "memo"
  elseif self.key=="x" or self.key=="z" and self.pad==4 then self.pad=4; return "back"
  elseif self.key=="z" then return self.pad end
  local old=self.pad
  if self.move=="down" then self.pad=min(4,old+2)
  elseif self.move=="left" then self.pad=max(0,old-1)
  elseif self.move=="right" then self.pad=min(4,old+1)
  elseif self.move=="up" then
    -- From Back to the mark it was reached from.
    local from=self.padBefore
    self.pad=old==4 and (from==2 or from==3) and from or max(0,old-2)
  end
  if self.pad~=old then
    self.padBefore=old
    sound(self,SELECT)
  end
  local tap=self.tap
  if not tap then return end
  self.touched=true
  local pad=padHit(tap)
  if pad then
    self.pad=pad
    return pad==4 and "back" or pad
  end
  local at=hit(tap)
  return at==MEMO and "memo" or at==QUIT and "quit" or nil
end

local function mark(self,id)
  local b=self.board
  if b.flipped[self.at] then return sound(self,REFUSE) end
  sound(self,MARK)
  b.memo[self.at][id]=not b.memo[self.at][id] or nil
end

-- ------- the menus

local function openMenu(self,messages)
  local items={}
  for i,id in ipairs(messages) do items[i]=self.words:text(id) end
  self.menu={items=items,choice=1,x=136,y=(17-3*#items)*8,width=104}
  sound(self,SELECT)
end

-- Returns the number of the choice, or nil after B. A choice blinks first.
local function choose(self)
  local m=self.menu
  while true do
    if m.flash then
      if m.flash==0 then self.menu=nil; return m.choice end
      if m.flash%2==0 then m.lit=m.flash/2%2==0 end
      m.flash=m.flash-1
    else
      local tapped
      for i=1,#m.items do
        if self.tap and inside(self.tap,m.x+8,m.y+8+24*(i-1),m.width,16) then tapped=i end
      end
      if tapped or self.key=="z" then
        m.choice,m.lit,m.flash=tapped or m.choice,true,8
        sound(self,SELECT)
      elseif self.key=="x" then
        sound(self,SELECT)
        self.menu=nil
        return
      elseif self.key=="up" or self.key=="down" then
        m.choice=(m.choice-1+(self.key=="up" and -1 or 1))%#m.items+1
        sound(self,SELECT)
      end
    end
    yield()
  end
end

-- Yes is true.
local function answer(self)
  local ask={choice=1,x=200,y=80}
  self.ask=ask
  while ask.timer~=8 do
    if ask.timer then
      if ask.timer%2==0 then ask.dark=ask.timer/2%2==1 end
      ask.timer=ask.timer+1
    else
      local chosen
      for i=1,2 do if self.tap and inside(self.tap,ask.x,ask.y+32*(i-1),48,32) then chosen=i end end
      if self.key=="z" then chosen=ask.choice elseif self.key=="x" then chosen=2
      elseif self.key=="up" or self.key=="down" then
        ask.choice=3-ask.choice
        sound(self,SELECT)
      end
      if chosen then
        ask.choice,ask.timer=chosen,0
        sound(self,Sound.prompt)
      end
    end
    yield()
  end
  self.ask=nil
  return ask.choice==1
end

-- ------- turning cards over

-- The four pictures of a turn take two updates out of three. Cards that lie
-- in turns follow one after the other.
local up,down={},{}
for card,tile in pairs({0x74,0x71,0x6E,0x6B}) do up[card],down[card]={[0]=119,26,tile,tile-0x60},{[0]=tile,26,119,23} end
local function turn(self,rounds,pictures)
  local tick,step,round=0,0,1
  while true do
    if tick%3~=0 then
      for _,id in ipairs(rounds[round]) do self.tiles[id]=pictures[self.board.cards[id]][step] end
      if step==0 and #rounds[round]>0 then sound(self,TURN) end
      step=step+1
      if step==4 then
        step,round=0,round+1
        if not rounds[round] then return end
      end
    end
    tick=tick+1
    yield()
  end
end

-- ------- the Coins

local function coins(self) return Profile.get(self.player,"coins") end

-- One Coin at a time until a button brings the rest. True when it is done.
local function award(self)
  local b,own=self.board,coins(self)
  if pressed(self) or own>=most then
    self.player.coins=min(most,own+b.payout)
    b.payout=0
  elseif b.payout>0 then
    if b.payout%4==0 then sound(self,PAY) end
    self.player.coins,b.payout=own+1,b.payout-1
    self.total,self.paid=own+1,b.payout
    return false
  end
  self.total,self.paid=coins(self),0
  sound(self,PAID)
  return true
end

-- The Coins of this round run up beside the cards.
local function countUp(self)
  local payout=self.board.payout
  while true do
    if pressed(self) then self.paid=payout
    elseif self.paid<payout then
      if self.paid%4==0 then sound(self,COUNT) end
      self.paid=self.paid+1
    else return sound(self,COUNT) end
    yield()
  end
end

-- ------- the tasks

local flow={}

flow.check={begin=function(self)
  if coins(self)<most then self.next="round"; return end
  say(self,14)
  self.next="over"
end,main=read}

flow.round={begin=function(self)
  self.board:deal()
  self.next="menu"
end,main=function(self)
  if not self.played then return end
  local level=self.board.level
  local gained=self.board:gained()
  self.level=level
  if gained~=0 then
    dim(self)
    say(self,gained>0 and 41 or 43,{level})
    sound(self,gained>0 and RISE or DROP)
  end
  read(self)
  if gained<=0 or self.told then return end
  self.told=true
  say(self,42)
  yield()
  read(self)
end,tidy=function(self) self.box=nil end}

flow.menu={setup=function(self)
  dim(self)
  say(self,self.played and 16 or 15,{self.board.level})
  yield()
  read(self)
end,begin=function(self) openMenu(self,{17,18,19}) end,main=function(self)
  local choice=choose(self)
  if choice==1 then undim(self) end
  self.next=choice==1 and "show" or choice==2 and "info" or "over"
end}

flow.info={setup=function(self)
  dim(self)
  say(self,20)
  yield()
  read(self)
end,begin=function(self) openMenu(self,{21,22,23,24}) end,main=function(self)
  self.next=({"how","hint","marks"})[choose(self) or 4] or "menu"
end}

-- The upper screen goes dark, changes its picture and comes back.
local function change(self,view)
  self.upperFade={out=true,at=self.tick}
  for _=1,4 do yield() end
  self.view=view
  -- The original always writes Lv. 1 when the Coins come back.
  if view=="coins" then self.level,self.total,self.paid=1,coins(self),self.board.payout end
  self.upperFade={at=self.tick}
  for _=1,4 do yield() end
  self.upperFade=nil
end
for view,message in pairs({how=25,hint=26,marks=27}) do
  flow[view]={setup=function(self) change(self,view) end,main=function(self)
    dim(self)
    say(self,message)
    yield()
    read(self)
  end,tidy=function(self)
    change(self,"coins")
    self.next="info"
  end}
end

flow.show={main=function(self)
  self.box=nil
  numbers(self)
  self.cursor,self.next=true,"wait"
end}

flow.wait={main=function(self)
  while true do
    local did=input(self)
    if did=="card" then
      if not self.board.flipped[self.at] then self.next="flip"; return end
      sound(self,REFUSE)
    elseif did=="memo" then
      sound(self,SELECT)
      play(self,"memo",6)
      self.next=self.touched and "memo" or "memoPad"
      return
    elseif did=="quit" or did=="back" then
      sound(self,DECIDE)
      play(self,"quit",3)
      self.next="quit"
      return
    end
    yield()
  end
end,tidy=function(self) while not settled(self) do yield() end end}

flow.flip={setup=function(self)
  if self.board:tense(self.at) then
    note(self,29)
    fanfare(self,TENSE)
  end
  yield()
  while playing(self,HUSH) or cheering(self) do yield() end
end,begin=function(self)
  self.board.memo[self.at]={}
  sound(self,TURN)
end,main=function(self)
  local b,at=self.board,self.at
  turn(self,{{at}},up)
  yield()
  local first=b.payout==0
  local card=b:flip(at)
  self.burst={x=at%5*32+20,y=floor(at/5)*32+20}
  if card==VOLTORB then
    play(self,"burst",1)
    sound(self,BURST)
  else
    play(self,"burst",0)
    if first then note(self,30,{card,b.payout})
    elseif card>1 then note(self,31,{card,b.payout})
    else return end
  end
  yield()
  while anyPlaying(self) do yield() end
  yield()
  if card==VOLTORB then
    fanfare(self,LOST)
    note(self,32)
    self.paid=0
    yield()
    while cheering(self) do yield() end
  else
    countUp(self)
    yield()
    while not pressed(self) do yield() end
  end
end,done=function(self)
  local b=self.board
  if b.cards[self.at]==VOLTORB then b.outcome,self.next="lost","reveal"
  else self.next=b:cleared() and "win" or "wait" end
  self.box=nil
end}

flow.win={main=function(self)
  say(self,33)
  dim(self)
  fanfare(self,CLEAR)
  while cheering(self) or not self.words:finished() do yield() end
  self.board.outcome,self.next="won","award"
end}

flow.award={main=function(self)
  say(self,40,{self.board.payout,self.player.name})
  dim(self)
  sound(self,PAY)
  while not award(self) do yield() end
  yield()
  while anyPlaying(self) or not self.words:finished() do yield() end
  self.box=nil
  undim(self)
  self.next="reveal"
end}

flow.reveal={main=function(self)
  local b,hidden,columns=self.board,{},{}
  for id=0,24 do
    b.memo[id]={}
    if not b.flipped[id] then hidden[#hidden+1]=id end
  end
  for i=1,5 do columns[i]={i-1,i+4,i+9,i+14,i+19} end
  sound(self,TURN)
  yield()
  turn(self,{hidden},up)
  yield()
  while not pressed(self) do yield() end
  yield()
  turn(self,columns,down)
  self.next="check"
end,done=function(self)
  self.board:finish()
  self.cursor,self.at=false,0
  self.total,self.paid=coins(self),0
  numbers(self)
  self.played=true
end}

-- The Memo window. With a touch the cards stay in reach. With the buttons the
-- window has a cursor of its own.
local function openMemo(self)
  if self.memoOpen then return end
  self.pad,self.padBefore,self.pencil,self.memoOpen=0,0,true,true
  self.panel=true
  play(self,"panel",20)
  sound(self,SLIDE)
  repeat yield() until not moving(self,"panel")
end
local function marks(self) self.marking=self.at<25 end
local function closeMemo(self)
  marks(self)
  while not settled(self) do yield() end
  if self.padFocus then
    self.pad,self.padBefore,self.padFocus=0,0,false
    undimTable(self)
  end
  yield()
  if self.memoOpen then return end
  self.pencil,self.marking,self.pad,self.padBefore=false,false,0,0
  play(self,"panel",21)
  sound(self,SLIDE)
  repeat yield() until not moving(self,"panel")
  self.panel=false
end
-- What both ways of marking have in common. True ends the task.
local function leaveMemo(self,did)
  if did=="memo" then
    sound(self,SELECT)
    play(self,"memo",6)
  elseif did=="quit" then
    sound(self,DECIDE)
    play(self,"quit",3)
  else return end
  self.memoOpen,self.next=false,did=="quit" and "quit" or "wait"
  return true
end

flow.memo={setup=openMemo,main=function(self)
  while true do
    local did=input(self)
    if did=="card" then
      sound(self,SELECT)
      if not self.touched then self.next="memoPad"; return end
    elseif leaveMemo(self,did=="back" and "memo" or did) then return
    elseif did then mark(self,did)
    else marks(self) end
    yield()
  end
end,tidy=closeMemo}

flow.memoPad={setup=function(self)
  dimTable(self)
  self.padFocus=true
  openMemo(self)
end,main=function(self)
  while true do
    local did=padInput(self)
    if did=="back" then
      sound(self,BACK)
      play(self,"back",17)
      self.next="memo"
      return
    elseif leaveMemo(self,did) then return
    elseif did then mark(self,did)
    else marks(self) end
    yield()
  end
end,tidy=closeMemo}

flow.quit={setup=function(self)
  local payout=self.board.payout
  dim(self)
  say(self,payout==0 and 37 or 34,{payout})
  yield()
  read(self)
end,main=function(self)
  if answer(self) then
    self.board.outcome="quit"
    if self.board.payout>0 then self.next="award"; return end
    self.next="reveal"
  else self.next=self.memoOpen and "memo" or "wait" end
  self.box=nil
  undim(self)
end}

local function run(self)
  for i=1,6 do self.fade=1-i/6; yield() end
  self.next="check"
  while self.next~="over" do
    local task=flow[self.next]
    self.doing,self.next=self.next,nil
    if task.setup then task.setup(self); yield() end
    if task.begin then task.begin(self) end
    task.main(self)
    if task.done then task.done(self) end
    yield()
    if task.tidy then task.tidy(self); yield() end
    yield()
  end
  for i=1,6 do self.fade=i/6; yield() end
end

-- ------- the panel

-- onDone is called when the game has been put away.
function VoltorbFlip.new(game,onDone,random)
  local cart=game.cart
  local self=setmetatable({game=game,cart=cart,player=game.player,audio=game.audio,onDone=onDone,
    time=0,tick=0,fade=1,heard={},sprites={},tiles={},board=Board.new(cart,random),
    at=0,row=0,pad=0,padBefore=0,view="coins",level=1,paid=0,
    moves=assert(Animation.nanr(Lz.decode(cart:member("a/2/6/4",13))))},VoltorbFlip)
  self.words=Words.new(self,VoltorbFlip.bank)
  self.total=coins(self)
  play(self,"memo",5)
  play(self,"quit",2)
  play(self,"back",16)
  numbers(self)
  Records.score(self.player,6)
  self.thread=coroutine.create(run)
  return self
end

-- A held direction repeats after eight updates, and then after every four.
local directions={up=true,down=true,left=true,right=true}
local function repeats(self)
  if directions[self.key] then self.held,self.again=self.key,8; return self.key end
  if not self.held then return end
  if not (Input.state and Input:isDown(self.held)) then self.held=nil; return end
  self.again=self.again-1
  if self.again==0 then self.again=4; return self.held end
end

function VoltorbFlip:update(dt)
  if not self.thread then return end
  self.time=self.time+dt*Movement.rate
  while self.time+1e-6>=1 do
    self.time,self.tick=self.time-1,self.tick+1
    self.move=repeats(self)
    local ok,problem=coroutine.resume(self.thread,self)
    if not ok then error(debug.traceback(self.thread,problem),0) end
    -- The printer runs at 60 Hz, after everything else.
    self.words:update()
    self.words:update()
    local shade=self.shade
    if shade then shade.at=shade.at<shade.goal and min(shade.goal,shade.at+shade.step) or max(shade.goal,shade.at-shade.step) end
    self.key,self.tap=nil,nil
    if coroutine.status(self.thread)=="dead" then
      self.thread=nil
      return self.onDone()
    end
  end
end

-- X opens the memo on the DS. Select stands in for it.
function VoltorbFlip:keypressed(key)
  if key=="return" or key=="space" then key="z" elseif key=="escape" or key=="backspace" then key="x" end
  self.key=key
end

function VoltorbFlip:mousepressed(x,y,button)
  if button~=1 then return end
  self.tap,self.stylus={x/2,y/2},true
end

function VoltorbFlip:draw()
  self.art=self.art or require("src.core.game4.voltorb.Art").new(self)
  self.art:draw(self)
end

return VoltorbFlip
