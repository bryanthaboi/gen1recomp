-- The moving stage of the four IRBO shows. Overlay 132 runs the show's
-- commands and overlay 112 keeps the performers, spotlights and camera.
-- Positions are DS pixels on a 512x192 stage with y growing downwards.
local Timeline=require("src.core.game5.activities.MusicalTimeline")
local bit=require("bit")
local Stage={}
Stage.__index=Stage
Stage.archive="a/0/4/7"
local unit=4096

local function each(mask,visit)
  for i=0,3 do if bit.band(mask,2^i)~=0 then visit(i) end end
end

-- ov132 +cc0 compares the points earned by a performer's outfit.
local function variant(points)
  return points>=70 and 0 or points>=40 and 1 or 2
end

-- member reads a/0/4/7. actors[i].base holds the outfit points and
-- traits[i] the personal data flags that hold a species still.
function Stage.new(timeline,member,actors,player,traits,dice)
  local self=setmetatable({tick=0,player=player,actors={},lights={},tweens={},
    queue={},next=1,dice=dice or math.random,bursts={},curtain=0,scroll=128},Stage)
  for i=0,3 do
    -- ov132 +944, table +5760.
    self.actors[i]={x=256,y=160,z=170-30*i,rise=0,angle=0,front=true,flip=false,visible=true,clock=0,moves={},blink=math.floor(self.dice(0,149)/2),
      grounded=traits and traits[i] and traits[i].grounded,oneWay=traits and traits[i] and traits[i].oneWay}
  end
  local function add(moves,start,slot)
    for _,move in ipairs(moves) do
      self.queue[#self.queue+1]={tick=start+move.tick,slot=slot,order=#self.queue,move=move}
    end
  end
  for _,move in ipairs(timeline.moves) do
    local slot=move.stream+1
    if move.name=="solo" then
      -- ov132 +cc0 starts member 0x37 plus the cue.
      add(assert(Timeline.scene(member(55+move[2]),variant(actors[move[1]].base),2^move[1])),move.tick,slot+5)
    elseif move.name=="finale" then
      -- ov132 +d28 starts member 0x4b plus the operand.
      add(assert(Timeline.scene(member(75+move[2]),0,move.mask)),move.tick,slot+5)
    else
      add({move},0,slot)
    end
  end
  table.sort(self.queue,function(a,b)
    if a.tick~=b.tick then return a.tick<b.tick end
    if a.slot~=b.slot then return a.slot<b.slot end
    return a.order<b.order
  end)
  return self
end

local function tween(self,duration,update)
  if duration<=0 then return update(1) end
  self.tweens[#self.tweens+1]={left=duration,duration=duration,update=update}
end

local function glide(self,actor,duration,x,y,z)
  local fromX,fromY,fromZ=actor.x,actor.y,actor.z
  tween(self,duration,function(t)
    actor.x,actor.y,actor.z=fromX+(x-fromX)*t,fromY+(y-fromY)*t,fromZ+(z-fromZ)*t
  end)
end

-- ov132 +35ec. The cast lines up 64 pixels apart around the player and
-- keeps its left-to-right order. The furthest walk takes the whole time.
local function gather(self,duration)
  local own=self.actors[self.player].x
  local steps,most={},0
  for i=0,3 do
    local offset,count=self.actors[i].x-own,0
    if i~=self.player then
      for j=0,3 do
        local other=self.actors[j].x-own
        if i~=j and offset>0 and other>=0 and offset>other then count=count+1
        elseif i~=j and offset<0 and other<=0 and offset<other then count=count-1 end
      end
    end
    steps[i],most=count,math.max(most,math.abs(count))
  end
  if most==0 then return end
  for i=0,3 do
    local actor=self.actors[i]
    glide(self,actor,math.floor(math.abs(steps[i])*duration/most),own+64*steps[i],actor.y,actor.z)
  end
end

local commands={}
function commands.curtain(self,m) self.drawing=m.op==4 and 2 or -2 end
function commands.visible(self,m) each(m.mask,function(i) self.actors[i].visible=m[2]~=0 end) end
function commands.flip(self,m)
  each(m.mask,function(i) self.actors[i].flip=m[2]~=0 and not self.actors[i].oneWay end)
end
function commands.face(self,m) each(m.mask,function(i) self.actors[i].front=m[2]~=0 end) end
function commands.place(self,m)
  each(m.mask,function(i) glide(self,self.actors[i],m[2],m[3]/unit,m[4]/unit,m[5]/unit) end)
end
function commands.move(self,m)
  each(m.mask,function(i)
    local a=self.actors[i]
    glide(self,a,m[2],a.x+m[3]/unit,a.y+m[4]/unit,a.z+m[5]/unit)
  end)
end
-- ov132 +344c and ov112 +49c4.
function commands.jump(self,m)
  each(m.mask,function(i)
    local a=self.actors[i]
    if a.grounded then return end
    local hops,height=m[3],m[4]/unit
    tween(self,m[2]*hops,function(t)
      a.rise=t<1 and height*math.sin(math.pi*(t*hops%1)) or 0
    end)
  end)
end
-- ov132 +3594 and ov112 +49a8. Positive angles turn clockwise.
function commands.rotate(self,m)
  each(m.mask,function(i)
    local a=self.actors[i]
    if a.grounded then return end
    tween(self,m[2],function(t) a.angle=(m[3]+m[4]*t)%360 end)
  end)
end
-- ov132 +3124 and +30dc stop and restart a performer's animation.
function commands.freeze(self,m) each(m.mask,function(i) self.actors[i].frozen=true end) end
function commands.resume(self,m) each(m.mask,function(i) self.actors[i].frozen=nil end) end
-- ov132 +3270 bursts three emitters over a performer.
function commands.sparkle(self,m)
  each(m.mask,function(i)
    local a=self.actors[i]
    for emitter=0,2 do self.bursts[#self.bursts+1]={member=54,emitter=emitter,x=a.x,y=a.y-32} end
  end)
end
function commands.light(self,m) self.lights[m[1]]={x=0,y=0} end
function commands.dark(self,m) self.lights[m[1]]=nil end
function commands.aim(self,m)
  local light=self.lights[m[1]]
  if not light then return end
  each(m.mask,function(i)
    local a=self.actors[i]
    local function follow() light.x,light.y=a.x+m[4]/unit,a.y+m[5]/unit end
    tween(self,m[3],follow)
  end)
end
function commands.focus(self,m) self.spot=m[1] end
function commands.unfocus(self) self.spot=nil end
function commands.gather(self,m) gather(self,m[1]) end

-- ov132 +1078. An Appeal takes the spotlight for as long as it is judged.
-- A single light otherwise leads the camera in place of the player.
local function focus(self,appeal)
  local actor=appeal or self.spot
  if actor then return actor end
  local only
  for i=0,3 do
    if self.lights[i] then
      if only then return nil end
      only=self.lights[i]
    end
  end
  return nil,only
end

-- ov112 +4394. A used Prop moves according to its kind: it spins, sheds
-- particles, floats away, is thrown or pulses.
local use={}
use[0]=function(p,t) p.angle=2*math.pi*t/16 end
use[1]=function() end
use[2]=function(p,t)
  local wave=math.sin(2*math.pi*t/128)
  p.x,p.y,p.angle=p.x+wave*math.floor(t/3)*205/unit,p.y-0.75,wave*math.pi/16
end
use[3]=function(p,t)
  p.x,p.y=p.x-0xb33/unit,p.y+p.fall
  p.fall,p.sx=p.fall+0xa4/unit,1+t*0xc/0x400
  p.sy=p.sx
end
use[4]=function(p,t)
  local turn=2*math.pi*t/32
  p.sx,p.sy=1+math.sin(turn)/2,1+math.cos(turn)/2
end

function Stage:use(index,slot,prop)
  self.actors[index].moves[slot]={id=prop.id,kind=prop.kind,age=0,left=prop.kind==0 and 192 or 180,
    x=0,y=0,angle=0,sx=1,sy=1,fall=-3}
end

-- ov112 +3c10. A frozen performer keeps its eyes open.
local function blink(self,a)
  if a.frozen then a.shut=false return end
  a.blink=a.blink+self.dice(0,1)
  a.shut=a.blink>120
  if a.blink>125 then a.blink=math.floor(self.dice(0,119)/3) end
end

function Stage:step(appeal)
  for i=0,3 do
    local a=self.actors[i]
    if not a.frozen then a.clock=a.clock+1/60 end
    blink(self,a)
    for slot,p in pairs(a.moves) do
      p.age,p.left=p.age+1,p.left-1
      use[p.kind](p,p.age)
      if p.left==0 then a.moves[slot]=nil end
    end
  end
  self.focused,self.led=focus(self,appeal)
  -- ov132 +a28 moves four pixels per update towards a centered target.
  local target=self.led or self.actors[self.focused or self.player]
  local goal=math.max(0,math.min(256,math.floor(target.x-128)))
  if self.scroll<goal then self.scroll=math.min(goal,self.scroll+4)
  else self.scroll=math.max(goal,self.scroll-4) end
  if self.drawing then
    self.curtain=math.max(0,math.min(224,self.curtain+self.drawing))
    if self.curtain==0 or self.curtain==224 then self.drawing=nil end
  end
  local tweens=self.tweens
  self.tweens={}
  for _,t in ipairs(tweens) do
    t.left=t.left-1
    t.update(1-t.left/t.duration)
    if t.left>0 then self.tweens[#self.tweens+1]=t end
  end
  local item=self.queue[self.next]
  while item and item.tick<=self.tick do
    commands[item.move.name](self,item.move)
    self.next=self.next+1
    item=self.queue[self.next]
  end
  self.tick=self.tick+1
end

-- Back to front, as the sprites' depth sorts them on the DS.
function Stage:cast()
  local list={}
  for i=0,3 do if self.actors[i].visible then list[#list+1]=i end end
  table.sort(list,function(a,b)
    local x,y=self.actors[a].z,self.actors[b].z
    return x<y or x==y and a<b
  end)
  return list
end

-- Spotlight centers on the screen. A focused performer has the only one.
function Stage:spots()
  if self.focused then
    local a=self.actors[self.focused]
    return {{a.x-self.scroll,a.y-32}}
  end
  local out={}
  for i=0,3 do
    local light=self.lights[i]
    if light then out[#out+1]={light.x-self.scroll,light.y} end
  end
  return out
end

return Stage
