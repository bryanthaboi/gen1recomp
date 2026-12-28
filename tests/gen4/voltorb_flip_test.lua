-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/voltorb_flip_test.lua
-- Voltorb Flip: the boards it deals, the levels, the Coins, and the screen
-- itself from the first question to the last with buttons, touch and memos.
local T=require("tests.harness").suite("HeartGold Voltorb Flip")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Board=require("src.core.game4.voltorb.Board")
local Flip=require("src.core.game4.VoltorbFlip")
local Input=require("src.core.Input")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local check,eq=T.check,T.same
local V=Board.VOLTORB

-- ------- the boards

local function last(b,outcome,turned,id,level)
  b.history[5]={outcome=outcome,turned=turned,id=id,level=level or 1}
end
-- A round that leads to each level.
local function toLevel(b,level)
  if level==1 then last(b,"lost",0,0) else last(b,"won",1,level==8 and 70 or 10*(level-2)) end
end
local tables=Board.tables(cart)
local least,highest={},{}
for level=1,8 do
  for id=10*level-10,10*level-1 do
    local row=tables.rows[id]
    local pays=2^row.twos*3^row.threes
    least[level],highest[level]=math.min(least[level] or pays,pays),math.max(highest[level] or 0,pays)
    if level>1 then check(pays>highest[level-1],"board "..id.." pays more than any of the level before") end
  end
end
eq({least[1],highest[1],least[8],highest[8]},{24,48,2187,3456},"what the lowest and the highest level pay")

local wrong,seen,slow={},{},0
local b=Board.new(cart)
local function fail(what) wrong[what]=(wrong[what] or 0)+1 end
for deal=1,10000 do
  local level=deal%8+1
  toLevel(b,level)
  b:deal()
  if b.level~=level or b.id<10*level-10 or b.id>=10*level then fail("level") end
  seen[b.id]=(seen[b.id] or 0)+1
  local row,found=tables.rows[b.id],{0,0,0,0}
  local rows,cols,vr,vc={},{},{},{}
  for i=0,4 do rows[i],cols[i],vr[i],vc[i]=0,0,0,0 end
  local pays=1
  for id=0,24 do
    local card,r,c=b.cards[id],math.floor(id/5),id%5
    found[card]=found[card]+1
    if card==V then vr[r],vc[c]=vr[r]+1,vc[c]+1
    else rows[r],cols[c],pays=rows[r]+card,cols[c]+card,pays*card end
    if b.flipped[id] or next(b.memo[id]) then fail("leftover") end
  end
  if found[V]~=row.voltorbs or found[2]~=row.twos or found[3]~=row.threes then fail("totals") end
  if pays~=b.maxPayout then fail("payout") end
  for i=0,4 do
    if rows[i]~=b.points.row[i] or cols[i]~=b.points.col[i] or vr[i]~=b.voltorbs.row[i] or vc[i]~=b.voltorbs.col[i] then
      fail("sides")
    end
  end
  -- What can be taken without any risk stays below the board's limits.
  local free,fr,fc=0,{},{}
  for id=0,24 do
    local card,r,c=b.cards[id],math.floor(id/5),id%5
    if (card==2 or card==3) and (vr[r]==0 or vc[c]==0) then free,fr[r],fc[c]=free+1,(fr[r] or 0)+1,(fc[c] or 0)+1 end
  end
  local over=free>=row.free
  for i=0,4 do over=over or (fr[i] or 0)>=row.line or (fc[i] or 0)>=row.line end
  if over then fail("free") end
end
for what,count in pairs(wrong) do check(false,count.." deals with a wrong "..what) end
check(not next(wrong),"10,000 deals match the totals of their boards")
for id=0,79 do if not seen[id] or seen[id]<60 or seen[id]>200 then slow=slow+1 end end
eq(slow,0,"every board of a level is about as likely")

-- When nothing fits, the thousandth board stands.
local tries=0
local stuck=Board.new(cart,function(_,high)
  if high==99 then return 0 end
  tries=tries+1
  local at=(tries-1)%10
  return at<6 and at or at+4
end)
stuck:deal()
eq({tries,stuck.cards[0],stuck.cards[10]},{10000,V,2},"a board that gives too much away is dealt a thousand times")

-- ------- the levels

local function after(...) local x=Board.new(cart);last(x,...);return x:next() end
eq(Board.new(cart):next(),1,"the game starts at level 1")
eq(after("won",1,0),2,"clearing a board leads one level up")
eq(after("won",1,75),8,"level 8 is the last")
eq(after("lost",5,45),5,"five cards keep level 5, even with a Voltorb")
eq(after("lost",4,45),4,"four cards at level 5 lead to 4")
eq(after("quit",0,75),1,"no card at all leads to 1")
eq(after("quit",7,75),7,"seven cards at level 8 lead to 7")
eq(after("quit",9,25),3,"more cards than the level don't raise it")
local five=Board.new(cart)
for i=1,5 do five.history[i]={outcome=i==2 and "won" or "quit",turned=8,id=40,level=5} end
eq(five:next(),8,"five steady rounds lead from level 5 to 8")
five.history[3].outcome="lost"
eq(five:next(),5,"but not with a lost one")
five.history[3].outcome,five.history[1].turned="quit",7
eq(five:next(),5,"nor with one of seven cards")

-- ------- the cards

local x=Board.new(cart)
local function lay(board,rows)
  for id=0,24 do board.cards[id]=tonumber(rows:sub(id+1,id+1)) end
  local pays=1
  for i=0,4 do
    for name,at in pairs({row=function(j) return i*5+j end,col=function(j) return j*5+i end}) do
      local points,voltorbs=0,0
      for j=0,4 do
        local card=board.cards[at(j)]
        if card==V then voltorbs=voltorbs+1 else points=points+card end
      end
      board.points[name][i],board.voltorbs[name][i]=points,voltorbs
    end
  end
  for id=0,24 do if board.cards[id]~=V then pays=pays*board.cards[id] end end
  board.maxPayout=pays
end
local simple="2".."3".."1".."1".."4".."11111".."44441".."11111".."11111"
lay(x,simple)
eq({x:flip(0),x.payout,x:flip(2),x.payout,x:flip(1),x.payout,x.turned,x:cleared()},{2,2,1,2,3,6,3,true},
  "the first card counts, the others multiply")
eq({x:flip(4),x.payout,x.turned},{V,6,3},"a Voltorb is no card that counts")
lay(x,simple)
x.flipped={}
check(x:tense(10) and x:tense(4)==false,"four Voltorbs in a row are tense, a single one isn't")
check(not x:tense(5),"a row without any never is")
x.payout=40000
x:flip(1)
eq(x.payout,50000,"a round gives 50,000 at the most")

-- ------- the screen

local game,audio
local function open(coins,board,opts)
  opts=opts or {}
  audio={log={},left={},cheer=0}
  function audio:effect(id) self.log[#self.log+1]=id; self.left[id]=3 end
  function audio:effectPlaying(id) return (self.left[id] or 0)>0 end
  function audio:fanfare(id) self.log[#self.log+1]=id; self.cheer=20 end
  function audio:fanfarePlaying() return self.cheer>0 end
  Input:init(true)
  local p=Profile.new(0,"Ethan")
  p.coins,p.settings=coins or 0,{opts.speed or 2,0,0,0,0,0}
  game={cart=cart,player=p,audio=audio}
  local panel=Flip.new(game,function() game.closed=true end)
  if board then
    function panel.board:deal()
      self.level=self:next()
      self.id=(self.level-1)*10
      lay(self,board)
    end
  end
  game.panel,game.ticks=panel,0
  return panel
end
local function tick(n)
  for _=1,n or 1 do
    if game.closed then return end
    for id,left in pairs(audio.left) do audio.left[id]=left-1 end
    audio.cheer=audio.cheer-1
    game.panel:update(1/30)
    game.ticks=game.ticks+1
  end
end
local function key(k) game.panel:keypressed(k);tick() end
local function tap(u,v) game.panel:mousepressed(u*2,v*2,1);tick() end
local function card(id) tap(20+id%5*32,20+math.floor(id/5)*32) end
-- Goes on until something is so. Presses A at the end of a page.
local function to(what,test,patient)
  for _=1,4000 do
    if test(game.panel) then return true end
    if game.panel.words.pause and not patient then key("z") else tick() end
  end
  check(false,"never came to "..what)
end
local function doing(name) return function(p) return p.doing==name end end
local function menu(p) return p.menu end
local function heard(id)
  for i,other in ipairs(audio.log) do if other==id then return i end end
  return false
end
local function lines() local w=game.panel.words;return w.lines[1].."|"..w.lines[2] end
local function begin(...)
  local p=open(...)
  to("the menu",menu)
  key("z")
  to("the cards",doing("wait"))
  return p
end

local p=open(120)
eq({p.level,p.total,p.paid,Records.get(p.player,2)},{1,120,0,1},"it opens with the player's Coins, and counts once")
to("the menu",menu)
eq({p.doing,p.words:text(15,{1}),#p.menu.items},{"menu","Play VOLTORB Flip Lv. 1?",3},"the first question")
key("down");key("down");eq(p.menu.choice,3,"the cursor goes down")
key("down");eq(p.menu.choice,1,"and around")
key("up");key("up");eq(p.menu.choice,2,"or up")
key("z")
eq(p.menu.lit,true,"a choice lights up")
local before=game.ticks
to("the guide",function() return p.doing=="info" and p.menu end)
check(game.ticks-before>8,"and blinks first")
eq(#p.menu.items,4,"three pages and the way back")
key("z")
to("the first page",function() return p.view=="how" end)
to("the menu again",function() return p.doing=="info" and p.menu end)
eq({p.view,p.level,p.total},{"coins",1,120},"the Coins come back")
tap(200,40+8+24+4)
to("the second page",function() return p.view=="hint" end)
to("the menu again",function() return p.doing=="info" and p.menu end)
key("down");key("down");key("z")
to("the third page",function() return p.view=="marks" end)
to("the menu again",function() return p.doing=="info" and p.menu end)
tap(200,40+8+72+4)
to("the first menu",function() return p.doing=="menu" and p.menu end)
key("x")
to("the end",function() return game.closed end)
eq(p.player.coins,120,"looking costs nothing")

-- A round with the buttons.
p=begin(10,simple)
eq({p.sides.points.row[0],p.sides.voltorbs.row[2],p.sides.points.col[0],p.sides.voltorbs.col[0]},{7,4,5,1},
  "the numbers beside the cards")
eq({p.at,p.cursor,p.shade.goal},{0,true,0},"the cursor stands on the first card")
key("left");eq(p.at,25,"left of the first rows is the Memo button")
key("up");eq(p.at,25,"above it is nothing")
key("down");eq(p.at,26,"below it is Quit")
key("right");eq(p.at,0,"right leads around to the row it came from")
key("up");eq(p.at,20,"the columns go around as well")
key("left");eq(p.at,26,"and the last two rows lead to Quit")
key("left");eq(p.at,24,"left from there is the last column")
key("down");key("right");key("right")
eq(p.at,0,"and back")
Input:keypressed("right");Input:step()
key("right")
tick(7);eq(p.at,1,"holding a direction waits first")
tick();eq(p.at,2,"then goes on")
tick(4);eq(p.at,3,"every four updates")
Input:keyreleased("right");Input:step()
key("left");key("left");key("left")
key("z")
eq({p.doing,p.at},{"wait",0},"A turns a card")
to("the turned card",function() return p.board.payout==2 end)
eq({p.tiles[0],p.box,lines()},{0x11,"small","2! Received 2 Coin(s)!|"},"the first card gives its number")
check(heard(2348),"with the sound of a card")
to("the Coins",function() return p.paid==2 end)
tick(20);eq(p.doing,"flip","the message waits for a button")
key("x")
to("the cards",doing("wait"))
eq({p.box,p.doing},{nil,"wait"},"any button goes on")
key("z")
eq(audio.log[#audio.log],1523,"a card that is up stays up")
key("right");key("right");key("z")
to("the turned card",function() return p.board.turned==2 end)
to("the cards",doing("wait"))
eq({p.board.payout,p.box},{2,nil},"another 1 needs no message")
key("left");key("z")
to("the message",function() return p.box=="small" end)
eq(lines(),"x3! Received 6 Coins!|","a 3 multiplies them")
to("the end of the count",function() return p.paid==6 end)
to("a button",function() key("z");return p.doing=="win" end)
check(heard(1203),"clearing the board plays its tune")
to("the Coins",doing("award"))
to("the payout",function() return p.board.payout<6 end)
eq({p.player.coins,p.total,p.paid},{11,11,5},"they come one by one")
to("the rest of the board",doing("reveal"))
eq({p.player.coins,p.total,p.paid},{16,16,0},"all of them")
to("the cards",function() return p.tiles[4]==0x0B end)
tick(40);eq(p.doing,"reveal","the board stays up until a button")
key("z")
to("the next round",doing("round"))
eq({p.tiles[0],p.tiles[24],p.cursor,p.sides.points.row[0]},{23,23,false,0},"the cards go down again")
tick()
eq({p.board.level,p.level,p.words.chars and heard(2360)~=false},{2,2,true},"the next level is announced")
to("the promise",function() return lines():find("Congratulations") end)
to("the menu",menu)
eq(p.doing,"menu","and the game asks again")

-- A Voltorb.
key("z")
to("the cards",doing("wait"))
card(4)
to("the board",doing("reveal"))
check(heard(2345) and heard(1205),"a Voltorb bursts")
eq({p.board.outcome,p.player.coins,p.paid},{"lost",16,0},"and nothing is won")
to("a touch",function() if p.tiles[24] then tap(5,5) end;return p.doing=="menu" and p.menu end)
eq({p.board.level,p.level,heard(2362)~=false},{1,1,true},"the level drops")

-- The tune before a card that is likely a Voltorb.
p=begin(0,simple)
card(10)
eq({p.at,p.box,heard(1204)},{10,nil,false},"a touch chooses the card")
tick()
to("the tune",function() return heard(1204) end)
eq(lines(),"Is this what you’re expecting?!|","a risky card is announced")
check(not p.tiles[10],"before it turns")

-- Quitting.
p=begin(0,simple)
key("x")
to("the question",function() return p.ask end)
eq(lines(),"You haven’t found any Coins!|Are you sure you want to quit?","quitting without Coins")
key("x")
to("the cards",function() return p.doing=="wait" and not p.ask end)
eq(p.box,nil,"No goes back")
card(1)
to("the count",function() return p.paid==3 end)
to("the cards",function() tap(5,185);return p.doing=="wait" end)
tap(220,175)
to("the question",function() return p.ask end)
eq(lines(),"receive 3 Coin(s).|Will you quit?","quitting with Coins")
key("down");eq(p.ask.choice,2,"the cursor moves to No");key("up")
tap(210,90)
to("the payout",doing("award"))
to("the board",doing("reveal"))
eq({p.player.coins,p.board.outcome},{3,"quit"},"the Coins are kept")

-- The memo with touches.
p=begin(0,simple)
card(6);to("the count",function() return p.paid==1 end)
to("the cards",function() key("z");return p.doing=="wait" end)
tap(224,40)
to("the window",function() return p.pencil and p.marking end)
eq({p.doing,p.panel,p.at},{"memo",true,6},"a touch opens the memo and leaves the cursor")
tap(205,85)
eq({audio.log[#audio.log],p.board.memo[6][0]},{1523,nil},"a card that is up takes no marks")
card(0);tick()
tap(205,85);tap(228,108)
eq(p.board.memo[0],{[0]=true,[3]=true},"marks go on with a touch")
tap(205,85);eq(p.board.memo[0],{[3]=true},"and off with another")
card(1);eq({p.at,p.doing,p.board.flipped[1]},{1,"memo",nil},"cards are chosen but not turned")
tap(224,40)
to("the cards",function() return p.doing=="wait" end)
eq({p.panel,p.pencil},{false,false},"the button closes it")
card(0)
eq(next(p.board.memo[0]),3,"the mark stays until the card turns")
to("the count",function() return p.paid==2 end)
eq(next(p.board.memo[0]),nil,"and goes with it")

-- The memo with the buttons.
p=begin(0,simple)
key("right");key("select")
to("the window",function() return p.padFocus and p.marking end)
eq({p.doing,p.pad,p.shade.table},{"memoPad",0,true},"Select opens it with a cursor of its own")
key("right");eq(p.pad,1,"right");key("down");eq(p.pad,3,"down");key("down");eq(p.pad,4,"to Back")
key("up");eq(p.pad,3,"up goes where it came from")
key("z");key("left");key("z")
eq(p.board.memo[1],{[3]=true,[2]=true},"A marks the card")
key("x")
to("the cards",function() return p.doing=="memo" and not p.padFocus end)
eq({p.pencil,p.pad,p.at},{true,0,1},"B goes back to the cards")
tick(4);key("down");eq({p.at,p.doing},{6,"memo"},"another card")
key("z");to("the marks",function() return p.padFocus and p.marking end)
key("down");key("right");key("right");key("z")
to("the cards",function() return p.doing=="memo" and not p.padFocus end)
tick(4);key("x")
to("the end of the memo",function() return p.doing=="wait" and not p.pencil end)
eq({p.panel,p.memoOpen},{false,false},"B closes the memo")

-- The Coin Case is full at 50,000.
p=begin(49998,simple)
card(0);to("the count",function() return p.paid==2 end)
to("the cards",function() key("z");return p.doing=="wait" end)
card(1);to("the payout",function() if p.box=="small" then key("z") end;return p.doing=="award" end)
to("the board",doing("reveal"))
eq({p.player.coins,p.total,p.paid},{50000,50000,0},"it takes no more than 50,000")
to("the last message",function() if p.tiles[4]==0x0B then key("z") end;return p.next=="over" end)
to("the text",function() return lines():find("cannot gather") end)
to("the end",function() return game.closed end)
eq(p.player.coins,50000,"and the game is over")
p=open(50000)
to("the end",function() return game.closed end)
eq(p.board.maxPayout,0,"nobody plays with a full Coin Case")

-- A button brings all the Coins at once.
p=begin(100,"33333".."33311".."11111".."11111".."44441")
for id=0,7 do
  card(id)
  to("the count",function() return p.box=="small" and p.board.payout==3^(id+1) end)
  to("the cards",function() key("z");return p.doing~="flip" end)
end
to("the payout",doing("award"))
key("z")
eq({p.player.coins,p.total,p.paid},{6661,6661,0},"a button brings the rest")

-- Text at the slowest speed waits longer than at the fastest.
local times={}
for speed=0,2 do
  open(0,simple,{speed=speed})
  to("the menu",menu)
  times[speed]=game.ticks
end
check(times[0]>times[1]*1.5 and times[1]>times[2]*1.5,"the text keeps the speed of the options")
T.finish()
