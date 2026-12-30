-- ov094/btlv_gauge.c. The frame, HP bar, numbers and EXP meter
-- are separate actors. The game replaces their character tiles from
-- member 164 as the display changes.
local DSArt = require("src.mods.DSArt")
local UiArt = require("src.core.game4.UiArt")
local DSHooks=require("src.mods.DSHooks")
local DSStatus=require("src.mods.DSStatus")
local Gauge = {}
Gauge.__index = Gauge
local path = "a/0/1/1"
local white, shadow = {1,1,1}, {4/31,4/31,4/31}
local function part(cart,id)
  return UiArt.cell(cart,path,id,id+1,0,162,0,2)
end

-- The HP bar is 48 pixels wide, the EXP bar 80. Both move one pixel a
-- frame, and an EXP bar that starts over three pixels every four. A full
-- one rests longer.
function Gauge.drained(mon,old,frames)
  local step=math.max(0,frames)*mon.maxHp/48
  if old>mon.hp then return math.max(mon.hp,math.ceil(old-step)) end
  return math.min(mon.hp,math.floor(old+step))
end

function Gauge.drain(e)
  local most=0
  for _,mon in ipairs(e.targets or {e.target}) do
    local old=e.olds and e.olds[mon] or e.old or mon.hp
    most=math.max(most,math.ceil(math.abs(old-mon.hp)*48/mon.maxHp))
  end
  return most+3
end

function Gauge.earn(b,e)
  local goal=b:progress(e.target)
  return math.ceil((goal-e.old)*80*(e.again and 4/3 or 1))+(goal>=1 and 85 or 43)
end

function Gauge.new(cart,controls,font)
  return setmetatable({controls=controls,font=font,tiles=UiArt.tiles(cart,path,164,162,8,7),
    player=part(cart,168),enemy=part(cart,165),plain=part(cart,174),bar=part(cart,177),
    numbers=part(cart,186),exp=part(cart,183)},Gauge)
end

function Gauge:tile(id,x,y)
  self.controls:drawPart(self.tiles,id%8*8,math.floor(id/8)*8,8,8,x,y)
end

function Gauge:fill(tile,count,fraction,x,y)
  local pixels=math.max(fraction>0 and 1 or 0,math.floor(fraction*8*count))
  for i=0,count-1 do
    self:tile(tile+math.max(0,math.min(8,pixels-i*8)),x+i*8,y)
  end
end

-- Doubles and triples stack a side's displays, four pixels further out each.
-- Measured from the original; triples have no numbers and no EXP bar.
local stacks={[1]={own=98,foe=28,step={30,26}},[2]={own=95,foe=19,step={21,21}}}
stacks[3]=stacks[2]
-- In a rotation battle the one in front has the middle row.
local circle={[1]=1,[2]=0,[3]=2}
function Gauge.row(b,mon)
  local lane=b.boxes and b.boxes[mon] or b.lanes and b.lanes[mon] or 1
  return b.format==3 and circle[lane] or lane-1
end

function Gauge.place(b,mon,back)
  local stack=stacks[b.format]
  if not stack then return back and 200 or 60,back and 120 or 40 end
  local row=Gauge.row(b,mon)
  if back then return 200+4*row,stack.own+stack.step[1]*row end
  return 64-4*row,stack.foe+stack.step[2]*row
end

function Gauge.fielded(b,mon)
  if (b.format or 0)==0 then return mon==b.hero end
  return b.format==1 and b.used[mon] and b.lanes[mon]~=nil
end

function Gauge:draw(b,mon,back,compact,hp,time,age)
  -- Singles settle two eight-pixel steps in from the initial positions,
  -- the others one.
  local x,y=Gauge.place(b,mon,back)
  local full=back and (b.format or 0)<2
  if age then
    if age<0 then return end
    x=x+(back and 8 or -8)*math.max(0,(stacks[b.format] and 1 or 2)-math.floor(age*60))
  end
  if back then
    if compact then y=y-15 end
    if mon==b.hero and (b.mode=="commands" or b.mode=="moves" or b.mode=="target") then
      local bob=2*math.sin(math.floor(time*60)*math.pi/32)
      y=y+(bob<0 and math.ceil(bob) or math.floor(bob))
    end
  end
  love.graphics.setColor(white)
  local frame=full and self.player or back and self.plain or self.enemy
  frame(x,y)
  local name=b:label(mon)
  local label=x-(back and 56 or 48)
  local ink={color=white,shadow=shadow}
  self.font:draw(name,label+(self.font:width(name)>48 and 2 or 8),y-11,ink)
  if DSArt.level(mon,back and "battle.player" or "battle.enemy") then
    -- Full-width digits, a pixel lower in our displays without numbers.
    local digits=tostring(mon.level):gsub("%d",function(digit) return "\239\188"..string.char(144+digit) end)
    self.font:draw(digits,label+80,y-11+(back and not full and 1 or 0),ink)
  end
  if b.data:personal(mon.id).genderRatio~=255 then
    local gender=28+2*(mon.gender or 0)
    self:tile(gender,label+64,y-16)
    self:tile(gender+1,label+64,y-8)
  end
  if not back and b.kind=="wild" and b:owned(mon.id) and DSHooks.markerVisible(b) then self:tile(27,x-56,y-8) end
  local barX=x+(back and 8 or 0)
  local fraction=hp/mon.maxHp
  self.bar(barX,y+7)
  local own=DSStatus.of(mon)
  if own then self.font:draw(DSStatus.label(own),barX-56,y+1,ink) end
  self:fill(fraction<=0.2 and 18 or fraction<=0.5 and 9 or 0,6,fraction,barX-16,y-1)
  if full then
    self.numbers(x+16,y+13)
    local numbers=("%3d %-3d"):format(hp,mon.maxHp)
    for i=1,7 do
      local digit=tonumber(numbers:sub(i,i))
      if digit then self:tile(41+digit,x-16+i*8,y+5) end
    end
    self.exp(x+8,y+21)
    local progress=mon.level<100 and b:progress(mon) or 0
    local e=b.effect
    if e and e.kind=="exp" and e.target==mon and Gauge.fielded(b,mon) then
      progress=math.min(progress,e.old+math.max(0,b.elapsed)*60*(e.again and 0.75 or 1)/80)
    elseif e and e.mon==mon then progress=0 end
    self:fill(32,10,progress,x-32,y+13)
  end
end

return Gauge
