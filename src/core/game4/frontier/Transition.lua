-- How a room turns into a battle (FrtCmd_BattleTransition and
-- frontier_transition.c): 0 Tower, 1 Hall, 2 Arcade, 3 Factory and 4 Castle.
-- All flash twice while the lower screen darkens. Then the first fades, the
-- next two are filled with boxes and in the others the rows drift apart.
local Transition={}
Transition.__index=Transition
local floor=math.floor

function Transition.new(app,kind)
  return setmetatable({app=app,kind=kind,state=0,boxes={}},Transition)
end

-- FrontierTransitionLerp: whole steps, rounded towards the start.
local function lerp(from,to,frames) return {from=from,by=to-from,frames=frames,step=0} end
local function run(l)
  local part=l.by*l.step/l.frames
  l.value=l.from+(part<0 and math.ceil(part) or floor(part))
  if l.step+1<=l.frames then l.step=l.step+1 return false end
  l.step=l.frames
  return true
end

local function flash(self)
  local f=self.flash
  if not f then
    self.flash={state=1,times=0,other=lerp(0,-16,8)}
    f=self.flash
  elseif f.state==1 then f.main,f.state=lerp(0,16,3),2
  elseif f.state==2 then if run(f.main) then f.state=3 end
  elseif f.state==3 then f.main,f.state=lerp(16,0,3),4
  elseif f.state==4 then
    if run(f.main) then
      f.times=f.times+1
      f.state=f.times==2 and 5 or 1
    end
  else return true end
  run(f.other)
  if f.main and f.main.value then self.app.light.main=f.main.value end
  self.app.light.sub=f.other.value
end

-- FrontierWipe_Update: every box takes two frames to move by its own size.
local function wipe(self,across)
  local w=self.wipe
  if not w then w={started=0,finished=0,a=0,b=0,side=0} self.wipe=w return end
  if w.started<96 then
    local count=across and 8 or 6
    local near=w.side==0 and w.b or count-1-w.b
    local far=count-1-near
    local lines=across and {w.a,5-w.a,w.a+6,11-w.a} or {w.a,7-w.a,w.a+8,15-w.a}
    for i=1,4 do
      local along=(i%2==1 and near or far)*32
      w.started=w.started+1
      self.boxes[w.started]=across and {x=along,y=lines[i]*16+8,w=32,h=16,age=0,dx=32,dy=0}
        or {x=lines[i]*16+8,y=along,w=16,h=32,age=0,dx=0,dy=32}
    end
    w.b=w.b+1
    if w.b==count then w.side,w.a,w.b=1-w.side,w.a+1,0 end
  end
  for i=1,w.started do
    local box=self.boxes[i]
    box.age=box.age+1
  end
  while self.boxes[w.finished+1] and self.boxes[w.finished+1].age>=2 do w.finished=w.finished+1 end
  return w.finished>=96
end

local function rows(self,mode)
  local list={mode=mode}
  for i=0,95 do
    if mode==1 then
      local far=49-i
      local down=far/4
      list[i+1]={0,0,sx=math.fmod(far,8),sy=down<0 and math.ceil(down) or floor(down)}
    else
      local part=(48-i)/8
      local speed=(part<0 and math.ceil(part) or floor(part))+1
      list[i+1]={0,0,sx=i%2==1 and -speed or speed,sy=i<48 and i or 96-i}
    end
  end
  return list
end

-- One frame. Answers true when the battle may begin, with both screens black.
function Transition:step()
  local app,kind=self.app,self.kind
  if self.state==0 then if flash(self) then self.state=1 end return end
  if kind==0 then
    if self.state==1 then app:fade(12,true,"black") self.state=2
    elseif app:faded() then self.state=3 end
  elseif kind==1 or kind==2 then
    if self.state==1 then if wipe(self,kind==1) then self.state=2 end else self.state=3 end
  elseif self.state==1 then
    self.rows,self.state,self.time=rows(self,kind==3 and 1 or 2),2,0
    app.room.rows=self.rows
  else
    self.time=self.time+1
    for _,row in ipairs(self.rows) do row[1],row[2]=row[1]+row.sx,row[2]+row.sy end
    self.dark=math.min(16,floor(self.time*16/40))
    if self.time>=41 then app.room.rows,self.state=nil,3 end
  end
  if self.state==3 then
    app.light.main,app.light.sub=-16,-16
    return true
  end
end

function Transition:draw(g)
  if self.dark then
    g.setColor(0,0,0,self.dark/16)
    g.rectangle("fill",0,0,256,192)
  end
  g.setColor(0,0,0)
  for _,box in ipairs(self.boxes) do
    -- Both places of a box stay filled.
    for step=0,math.min(1,box.age-1) do
      g.rectangle("fill",box.x+box.dx*step-box.w/2,box.y+box.dy*step-box.h/2,box.w,box.h)
    end
  end
  g.setColor(1,1,1)
end

return Transition
