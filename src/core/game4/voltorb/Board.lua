-- The rules of Voltorb Flip (voltorb_flip_game.c): which board is dealt, what
-- a card is worth and which level comes next. Cards run from 0 to 24, row by
-- row. A card is 1, 2 or 3, or 4 for a Voltorb.
local Binary=require("src.import.gen5.Binary")
local Board={VOLTORB=4,most=50000}
Board.__index=Board
local floor,min=math.floor,math.min
local VOLTORB,size,last=4,5,24

local tables=setmetatable({},{__mode="k"})
-- 80 boards, ten for each level from 1 up: what is on them, and how much of
-- it may be free to take. odds[level] is the chance to stop at each board.
function Board.tables(cart)
  if tables[cart] then return tables[cart] end
  local rows,odds={},{}
  local r=Binary.reader(cart:table("voltorb.boards"))
  for i=0,79 do
    rows[i]={voltorbs=r.u8(i*4),twos=r.u8(i*4+1),threes=r.u8(i*4+2),
      line=r.u8(i*4+3)%16,free=floor(r.u8(i*4+3)/16)}
  end
  local o=Binary.reader(cart:table("voltorb.boardOdds"))
  for level=1,8 do
    odds[level]={}
    -- The cartridge starts with the highest level.
    for i=0,79 do odds[level][i]=o.u8((8-level)*80+i) end
  end
  tables[cart]={rows=rows,odds=odds}
  return tables[cart]
end

local function clear(self)
  self.cards,self.flipped,self.memo={},{},{}
  self.points,self.voltorbs={row={},col={}},{row={},col={}}
  for i=0,last do self.cards[i],self.memo[i]=0,{} end
  for i=0,size-1 do
    self.points.row[i],self.points.col[i],self.voltorbs.row[i],self.voltorbs.col[i]=0,0,0,0
  end
  self.level,self.id,self.payout,self.maxPayout,self.turned,self.outcome=8,0,0,0,0,"quit"
end

-- random(a,b) is math.random unless a test says otherwise.
function Board.new(cart,random)
  local self=setmetatable({tables=Board.tables(cart),random=random or math.random,history={}},Board)
  -- The history is empty at first, and lasts until the game is put away.
  for i=1,size do self.history[i]={outcome="quit",turned=0,id=0,level=8} end
  clear(self)
  return self
end

-- The level after the rounds played so far, from 1 to 8.
function Board:next()
  local round=self.history[size]
  local won=round.outcome=="won"
  local function from(level) return round.id>=10*(level-1) end
  if won and from(8) then return 8 end
  if from(5) then
    local steady=true
    for _,r in ipairs(self.history) do
      if r.turned<8 or r.outcome=="lost" then steady=false end
    end
    if steady then return 8 end
  end
  for level=7,2,-1 do
    if from(level) and round.turned>=level or won and from(level-1) then return level end
  end
  return 1
end

-- Cards go to random places that still hold a 1. After a hundred misses the
-- rest of them are left out.
local function place(self,kind,count)
  local misses=0
  while count>0 do
    local id=self.random(0,last)
    if self.cards[id]==1 then self.cards[id],count=kind,count-1
    else
      misses=misses+1
      if misses>=100 then return end
    end
  end
end

local function count(self,of)
  local out={row={},col={}}
  for i=0,size-1 do out.row[i],out.col[i]=0,0 end
  for id=0,last do
    local row,col,n=floor(id/size),id%size,of(self.cards[id])
    out.row[row],out.col[col]=out.row[row]+n,out.col[col]+n
  end
  return out
end

-- Too many of the 2s and 3s lie in a row or column without any Voltorb.
local function generous(self,config)
  local rows,cols,free={},{},0
  for id=0,last do
    local row,col=floor(id/size),id%size
    if (self.cards[id]==2 or self.cards[id]==3)
        and (self.voltorbs.row[row]==0 or self.voltorbs.col[col]==0) then
      rows[row],cols[col],free=(rows[row] or 0)+1,(cols[col] or 0)+1,free+1
      if rows[row]>=config.line or cols[col]>=config.line then return true end
    end
  end
  return free>=config.free
end

function Board:deal()
  local roll=self.random(0,99)
  self.level=self:next()
  local odds=self.tables.odds[self.level]
  self.id=0
  while roll>=odds[self.id] do self.id=self.id+1 end
  local config=self.tables.rows[self.id]
  for _=1,1000 do
    for id=0,last do self.cards[id]=1 end
    place(self,VOLTORB,config.voltorbs)
    place(self,2,config.twos)
    place(self,3,config.threes)
    self.voltorbs=count(self,function(card) return card==VOLTORB and 1 or 0 end)
    if not generous(self,config) then break end
  end
  self.points=count(self,function(card) return card==VOLTORB and 0 or card end)
  self.maxPayout=1
  for id=0,last do
    if self.cards[id]~=VOLTORB then self.maxPayout=self.maxPayout*self.cards[id] end
  end
  self.maxPayout=min(self.maxPayout,Board.most)
end

-- At least three quarters of the cards still down in this row or column are
-- Voltorbs, and the other one has some too.
function Board:tense(id)
  local row,col=floor(id/size),id%size
  local inRow,inCol=self.voltorbs.row[row],self.voltorbs.col[col]
  if inRow==0 or inCol==0 then return false end
  local leftRow,leftCol=size,size
  for i=0,size-1 do
    if self.flipped[row*size+i] then leftRow=leftRow-1 end
    if self.flipped[i*size+col] then leftCol=leftCol-1 end
  end
  return floor(100*inCol/leftCol)>=75 or floor(100*inRow/leftRow)>=75
end

-- The first card gives that many Coins, and every other one multiplies them.
function Board:flip(id)
  local card=self.cards[id]
  self.flipped[id],self.memo[id]=true,{}
  if card~=VOLTORB then
    self.turned=self.turned+1
    self.payout=self.payout==0 and card or min(self.payout*card,Board.most)
  end
  return card
end

function Board:cleared() return self.payout==self.maxPayout end

-- Puts the round away. The next level hangs on the last five of them.
function Board:finish()
  table.remove(self.history,1)
  self.history[size]={outcome=self.outcome,turned=self.turned,id=self.id,level=self.level}
  clear(self)
end

function Board:gained() return self.level-self.history[size].level end

return Board
