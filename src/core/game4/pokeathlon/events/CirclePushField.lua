-- Where the circles of Circle Push lie and which come next, and where the
-- computer's Pokémon go (pokeathlon_circle_push_field.c).
local Data=require("src.core.game4.pokeathlon.Data")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local floor=math.floor
local Field={}

-- Fifteen layouts of up to four circles {kind, x, y, radius, points}. Kinds
-- and layouts are lists of pointers beside overlay 96's code.
function Field.layouts(cart)
  if cart.circlePush then return cart.circlePush end
  local base=0x21E5900
  local function pointer(at) return Data.reader(cart,"circles"..at,at,4).u32(0)-base end
  local kinds,out={},{}
  for i=0,3 do
    local at=pointer(0x382B8+i*4)
    local r=Data.reader(cart,"circles"..at,at,4)
    kinds[i+1]={r.u16(0),r.u16(2)}
  end
  for i=0,14 do
    local at=pointer(0x382C8+i*4)
    local r,list=Data.reader(cart,"circles"..at,at,32),{}
    for n=0,3 do
      local kind=r.u32(n*8)
      if kind==0 then break end
      list[#list+1]={kind=kind,x=r.u16(n*8+4),y=r.u16(n*8+6),radius=kinds[kind][1],points=kinds[kind][2]}
    end
    out[i]=list
  end
  cart.circlePush=out
  return out
end

-- The circle a point on the ground lies in, or nothing.
function Field.circle(layouts,layout,x,y)
  for i,c in ipairs(layouts[layout]) do
    if c.radius*4096>Fx.mag((x-c.x)*4096,(y-c.y)*4096) then return c,i end
  end
end

-- One large circle at first, then two, then three, then small ones. Never the
-- same layout twice in a row.
local sets={{1,5},{6,4},{10,5}}
function Field.next(random,layout,round)
  local function set(l) return l<1 and 0 or l<6 and 1 or l<10 and 2 or 3 end
  local kind=round<3 and 1 or round<4 and 2 or 3
  local first,count=unpack(sets[kind])
  if kind==set(layout) then return (layout-first+1+random(0,count-2))%count+first end
  return first+random(0,count-1)
end

-- ------- the computer teams

local columns,rows=7,5
local wait=20
local Mind={}
Mind.__index=Mind
Field.Mind=Mind

-- pushers are all twelve, from 0, as in the event.
function Mind.new(random,layouts,pushers)
  return setmetatable({random=random,layouts=layouts,pushers=pushers,timer=wait,member=0,team=0,skipped={[0]=0,0,0}},Mind)
end

local function cellAt(x,y)
  local col,row=Fx.trunc((x-16)/32),Fx.trunc((y-16)/32)
  if col<0 or row<0 then return -1 end
  local cell=row*columns+col
  return cell<columns*rows and cell or -1
end

local function inCircle(circles,x,y)
  for _,c in ipairs(circles) do
    if Fx.mag(x-c.x*4096,y-c.y*4096)<c.radius*4096 then return true end
  end
end

-- Every other Pokémon in a cell makes it worse, a stronger rival twice.
function Mind:rivals(own,cell)
  if own.cell==-1 then return 0 end
  local n=0
  for i=0,11 do
    local other=self.pushers[i]
    if other~=own and other.cell==cell then
      n=n-(own.push<other.push and own.team~=other.team and 2 or 1)
    end
  end
  return n
end

function Mind:score(own,cells,circles)
  for _,c in ipairs(cells) do
    if not c.inside then c.score=-100
    else
      local score=inCircle(circles,c.px*4096,c.py*4096) and 5 or 0
      local target
      for _,circle in ipairs(circles) do if circle.cell==c.cell then target=circle;break end end
      if target then score=score+4 end
      local rivals=self:rivals(own,c.cell)
      if own.stamina~=0 and own.state=="in" then score=score+rivals
      else
        -- A tired one looks for a place to be left alone.
        if own.cell==c.cell then score=score+2 end
        score=rivals==0 and score+2 or 0
        if inCircle(circles,own.x,own.y) then score=score+4 end
      end
      c.score=score
      if target then c.px,c.py=target.x,target.y end
    end
  end
end

function Mind:place(cells)
  for _,c in ipairs(cells) do
    if c.inside then
      c.px=c.x*32+16+self.random(0,31)
      c.py=c.y*32+16+self.random(0,31)
      c.cell=c.x+c.y*columns
    else c.px,c.py,c.cell=-1,-1,-1 end
  end
end

-- The best cells, in the order they were looked at.
local function best(cells)
  local top,list=-1000,{}
  for _,c in ipairs(cells) do
    if c.score>top then top,list=c.score,{} end
    if c.score==top then list[#list+1]=c end
  end
  return list,top
end

function Mind:choose(own,layout)
  if own.state=="out" then return end
  if self.skipped[self.member]<3 and self.random(0,99)<30 then
    self.skipped[self.member]=self.skipped[self.member]+1
    return
  end
  for i=0,11 do
    local other=self.pushers[i]
    if other.state=="out" then other.cell=-1
    else
      local x,y=other:circle()
      other.cell=cellAt(Fx.pixel(x),Fx.pixel(y))
    end
  end
  local x,y=own:ground(Fx.pixel(own.x),Fx.pixel(own.y))
  own.cell=cellAt(x,y)
  local circles=self.layouts[layout]
  for _,c in ipairs(circles) do c.cell=cellAt(c.x,c.y) end
  local col,row=Fx.trunc((x-16)/32),Fx.trunc((y-16)/32)
  local all,near,far={},{},{}
  for i=0,24 do
    local c={x=i%5-2+col,y=floor(i/5)-2+row}
    c.inside=c.x>=0 and c.y>=0 and c.x<columns and c.y<rows
    all[i+1]=c
    local list=math.abs(c.x-col)<=1 and math.abs(c.y-row)<=1 and near or far
    list[#list+1]=c
  end
  self:place(near)
  near[5].px,near[5].py=x,y
  self:score(own,near,circles)
  local list,top=best(near)
  if top<3 then
    self:place(far)
    self:score(own,all,circles)
    list=best(all)
  end
  local c=list[self.random(0,#list-1)+1]
  local cx,cy=own:centre(c.px,c.py)
  own.tx,own.ty=cx*4096,cy*4096
end

-- Every twenty frames one Pokémon of each team thinks again, a team a frame.
-- Returns it: it moves off with a jolt, even if it stays with its plan.
function Mind:tick(layout)
  self.timer=self.timer+1
  if self.timer>=wait then
    self.moving,self.timer=true,0
    for i=0,2 do self.skipped[i]=0 end
  end
  if not self.moving then return end
  local own=self.pushers[2-self.member+(1+self.team)*3]
  self:choose(own,layout)
  self.team=self.team+1
  if self.team>=3 then
    self.team,self.moving=0,false
    self.member=(self.member+1)%3
  end
  return own
end

return Field
