-- What is seen and heard of Ring Drop: the ring below, with balls, dust and
-- the marks over the Pokémon; the score, the places and who is next above
-- (pokeathlon_ring_drop_display.c, pokeathlon_ring_drop_ui.c).
local Data=require("src.core.game4.pokeathlon.Data")
local Portrait=require("src.core.game4.battle.Portrait")
local floor,min,max,abs=math.floor,math.min,math.max,math.abs
local Screen={}
Screen.__index=Screen

local art="a/2/4/0"
local sounds={bump=2260,ram=2256,press=2258,dash=2257,otherDash=2261,land=2259,jump=1546,flop=1523,tired=2192,fall=2206,
  back=2230,out=2228,into=2229,change=2203,refuse=2204,hurry=1751}
-- Whose turn on the button each status is.
local buttons={[0]=2,6,4,3,5}

function Screen.new(scene)
  local self=setmetatable({scene=scene,ui=scene.ui,looks={},time=0,scores={0,0,0,0},places={6,6,6,6},seconds=60,
    score=0,status=0,button=3,nextName=2,pics={{member=3,y=48},{member=2,y=136}}},Screen)
  for team=1,Data.teams do
    self.looks[team]={shown={true,false,false},grey={},icon=1,scale=1,sx=1,sy=1,squash=0,delay=0,member=1,feet=false,
      x=floor(scene.mons[team].x/4096),y=floor(scene.mons[team].y/4096),height=0}
  end
  return self
end

function Screen:effect(id,pitch,level) self.ui:effect(id,pitch,level) end
function Screen:changed(team) return self.looks[team].ready end

function Screen:shakeBy(size,ticks) self.shake={up=true,frame=0,ticks=ticks,at=size*4096,step=floor(size*4096/ticks+.5)} end
function Screen:tick()
  if not self.frozen then self.time=self.time+1 end
  local s=self.shake
  if not s then return end
  local y=floor(s.at/4096)
  local x=floor(y/2)
  if not s.up then x,y=-x,-y end
  self.shakeX,self.shakeY=s.frame%3==0 and -x or s.frame%3==1 and 0 or x,y
  s.at,s.up,s.frame=s.at-s.step,not s.up,s.frame+1
  if s.frame>=s.ticks then self.shake,self.shakeX,self.shakeY=nil,nil,nil end
end

-- ------- changing places

-- The next one's picture comes down to the front and the one after it in at
-- the back. True once that is done.
function Screen:roll(member)
  local first,second=self.pics[1],self.pics[2]
  if not self.rolling then
    if second.y<216 then second.y=min(216,second.y+floor(abs(272-second.y)/4))
    else
      second.y,second.member=-40,member
      self.nextName=(member+1)%3+1
      self.rolling="up"
    end
  elseif self.rolling=="up" then
    if first.y<=136 then
      local step=max(1,floor(abs(136-first.y)*3/4))
      first.y,second.y=first.y+step,second.y+step
    else
      self.pics={{member=second.member,y=48},{member=first.member,y=136}}
      self.rolling="done"
    end
  else self.rolling=nil;return true end
  return false
end
-- The computer's teams just take as long.
function Screen:pause(team,member)
  if team==1 then return self:roll(member) end
  local look=self.looks[team]
  look.delay=look.delay+1
  if look.delay>12 then look.delay=0;return true end
  return false
end

function Screen:change(team,mon,look)
  local new=mon.change~=look.change
  if new then look.change,look.step=mon.change,0 end
  if look.change=="out" then
    if new then look.icon=nil end
    if look.step==0 then
      look.dust={x=look.x,y=look.y,at=self.time}
      look.ball={x=look.x,y=look.y}
      look.shown[mon.member],look.frames,look.step=false,0,1
      self:effect(sounds.out)
    elseif look.step==1 then
      look.ball.y,look.frames=look.ball.y-40,look.frames+1
      if look.frames>=10 then look.ball,look.step=nil,2 end
    elseif look.step==2 and self:pause(team,mon.member) then look.ready,look.step="out",3 end
  elseif look.change=="in" then
    if look.step==0 then
      look.ball={x=look.x,y=look.y-400}
      look.frames,look.step=0,1
      self:effect(sounds.into)
    elseif look.step==1 then
      look.ball.y,look.frames=look.ball.y+40,look.frames+1
      if look.frames>=10 then look.step=2 end
    elseif look.step==2 then look.ready,look.step="in",3 end
  elseif new then
    look.shown[mon.member],look.ball,look.ready=true,nil,nil
    look.dust={x=look.x,y=look.y,at=self.time}
    look.icon=mon.member
    self:effect(sounds.back)
  end
end

-- ------- after every tick of the ring

function Screen:blow(mon,look)
  local by=self.looks[mon.hitBy]
  -- A blow is shown for three ticks and each begins it anew. The sound starts once.
  local first=look.hitAt==nil or self.time-look.hitAt>1
  if mon.hitBy==1 then self:shakeBy(mon.hit=="dash" and 4 or 10,mon.hit=="dash" and 10 or 15) end
  if first then self:effect(mon.hit=="dash" and sounds.ram or sounds.press) end
  look.hitAt=self.time
  look.hit={x=floor(abs(look.x-by.x)/2)+min(look.x,by.x),y=floor(abs(look.y-by.y)/2)+min(look.y,by.y),at=self.time}
end

local function onScreen(look) return look.x>0 and look.x<255 and look.y>0 and look.y<255 end

function Screen:charge(team,mon,look)
  local state,was=mon.state,look.state
  if state=="dashStart" and was~=state then
    if team==1 then self:effect(sounds.dash,256) else self:effect(sounds.otherDash,nil,64) end
  elseif state=="landing" and was~=state and mon:now().jump>0 then self:effect(sounds.land) end
  if state=="dash" and was~=state then look.charge={seq=10+mon.dir,at=self.time,x=look.x,y=look.y}
  elseif state~="dash" and was=="dash" or state=="dashEnd" and was=="dashStart" then
    look.charge={seq=14+mon.dir,at=self.time,x=look.x,y=look.y,once=true}
  end
  local c=look.charge
  if c and not (c.once and self.time-c.at>7) then c.x,c.y=look.x,look.y end
end

function Screen:mark(mon,look)
  if not onScreen(look) then
    look.shown[mon.member],look.charge,look.mark=false,nil,nil
    return
  end
  local left=floor(mon:now().left/4096)
  local mark
  if mon.state~="fallOut" and not mon.change then mark=left==0 and 1 or left<30 and 9 or nil end
  if mark==1 and not self.ui:playing(sounds.tired) then self:effect(sounds.tired) end
  if mark~=look.mark then look.mark,look.markAt=mark,self.time end
end

function Screen:shape(team,mon,look)
  local falls=mon.state=="fallOut"
  if falls and not look.falls then
    look.dropping,look.dropFrames,look.scale,look.rolls=true,6,4096,true
    look.icon=nil
    self:effect(sounds.fall)
  elseif not falls and look.falls then
    look.dust={x=look.x,y=look.y,at=self.time}
    look.icon,look.shown[mon.member],look.dropping=mon.member,true,false
    self:effect(sounds.back)
  end
  look.falls=falls
  look.lower=0
  if look.dropping then
    if look.rolls and self:pause(team,mon.member) then look.rolls=false end
    look.dropFrames=look.dropFrames-1
    if look.dropFrames<=0 then look.shown[mon.member]=false
    else
      look.scale=look.scale-410
      look.sx,look.sy=look.scale/4096,look.scale/4096
      -- Below the ring it also sinks.
      local _,ground=mon:ground()
      if ground>=160 then look.lower=(6-look.dropFrames)*4 end
    end
    return
  end
  -- Farther back everything is a little smaller. It gathers itself for a
  -- dash and ducks for a jump.
  local scale=1.2-(160-look.y)*12/4096
  look.sx,look.sy=scale,scale
  if mon.state=="dashStart" then
    look.sx=scale*(.8-look.squash*.1)
    look.squash=min(4,look.squash+1)
  elseif mon.state=="jumpStart" then
    if look.squash==0 then
      if mon:now().jump>0 then self:effect(sounds.jump) elseif team==1 then self:effect(sounds.flop) end
    end
    look.sy=scale*(.8-look.squash*.1)
    look.squash=min(5,look.squash+1)
  else look.squash=0 end
  look.feet=mon.state=="dashStart" or mon.state=="jumpStart"
end

function Screen:update()
  local scene=self.scene
  local bumped=false
  for team,mon in ipairs(scene.mons) do
    bumped=bumped or mon.bumped
    mon.bumped=nil
    local look=self.looks[team]
    look.x,look.y=max(0,min(255,floor(mon.x/4096))),max(0,min(255,floor(mon.y/4096)))
  end
  if bumped and not self.bumped then self:effect(sounds.bump) end
  self.bumped=bumped
  for team,mon in ipairs(scene.mons) do
    local look=self.looks[team]
    look.member,look.height=mon.member,floor(mon.height/4096)
    if look.struck and mon.hit then self:blow(mon,look) end
    look.struck=mon.hit
    if mon.state=="return" then look.grey[mon.member]=true
    elseif look.state=="return" then look.grey[mon.member]=nil end
    self:charge(team,mon,look)
    local m=mon:now().mon
    if mon.state=="dash" then m:pose("stand",mon.dir-1) else m:pose("walk",mon.dir-1) end
    self:mark(mon,look)
    self:change(team,mon,look)
    self:shape(team,mon,look)
    look.state=mon.state
    for _,v in ipairs(mon.members) do v.mon:step() end
  end
  local own=scene.mons[1]
  self.ready={}
  for i=1,2 do
    local left=floor(own.members[(own.member+(i==1 and 1 or 0))%3+1].left/4096)
    self.ready[i]=left>0 and left<30
  end
  if scene.timer==450 then self:effect(sounds.hurry) end
  local status=own.status
  if status~=self.status and status==2 then self:effect(sounds.change)
  elseif status~=self.status and status==4 then self:effect(sounds.refuse) end
  self.status,self.button=status,buttons[status]
  self.seconds=floor(scene.timer/30)
  for team,mon in ipairs(scene.mons) do
    local before=0
    for _,other in ipairs(scene.mons) do if other.score>mon.score then before=before+1 end end
    self.places[team]=6+before
  end
  self.score=own.score
end

-- ------- the picture

function Screen:lower() return self.ui:sprites(art,13,16,15,14) end
function Screen:upper() return self.ui:sprites(art,17,20,19,18) end

-- Grey while it has only just come back and can't be touched.
local shader
local function grey()
  shader=shader or love.graphics.newShader([[vec4 effect(vec4 color,Image tex,vec2 at,vec2 screen) {
    vec4 c=Texel(tex,at)*color;
    float light=floor(dot(c.rgb,vec3(76.0,151.0,29.0)/256.0)*31.0+0.01)/31.0;
    return vec4(light,light,light,c.a); }]])
  return shader
end

function Screen:drawMon(team,look)
  local scene=self.scene
  local m=scene.mons[team].members[look.member].mon
  local ground=look.y-floor(m:middle(0))+look.lower
  -- It grows from the middle of its body, or from its feet while it ducks.
  local from=look.feet and m.half*2 or m.top+floor((m.half*2-m.top)/2)
  local g=love.graphics
  if look.grey[look.member] then g.setShader(grey()) end
  m:draw(look.x,ground+(from-m.half)*(1-look.sy),{height=look.height,sx=look.sx,sy=look.sy,centre=true,shadow=false})
  g.setShader()
end

function Screen:bottom()
  local g,ui,scene=love.graphics,self.ui,self.scene
  local sprites=self:lower()
  local function layer(tiles,map,opaque)
    local image=ui:image(art,tiles,map,0,{opaque=opaque,height=256})
    -- Shaken, the layers come in again from the other side.
    if self.shakeX then
      for y=-256,256,256 do for x=-256,256,256 do g.draw(image,x,y) end end
    else g.draw(image) end
  end
  g.push()
  if self.shakeX then g.translate(-self.shakeX,-self.shakeY) end
  layer(5,6,true)
  local order={}
  for team,look in ipairs(self.looks) do
    look.lower=look.lower or 0
    if look.shown[look.member] then
      local m=scene.mons[team].members[look.member].mon
      local ground=look.y-floor(m:middle(0))
      order[#order+1]={team=team,look=look,ground=ground}
      m:draw(look.x,ground+look.lower,{hidden=true})
    end
  end
  for _,v in ipairs(order) do
    ui:hud().ring:draw(v.team-1,self.time,v.look.x,v.ground+v.look.lower)
  end
  table.sort(order,function(a,b) if a.ground~=b.ground then return a.ground<b.ground end;return a.team>b.team end)
  for _,v in ipairs(order) do self:drawMon(v.team,v.look) end
  layer(3,4)
  for _,look in ipairs(self.looks) do if look.ball then sprites:draw(21,0,look.ball.x,look.ball.y) end end
  for _,look in ipairs(self.looks) do
    if look.mark then sprites:draw(look.mark,self.time-look.markAt,look.x,look.y-look.height-24) end
  end
  for _,look in ipairs(self.looks) do
    local c=look.charge
    if c then sprites:draw(c.seq,self.time-c.at,c.x,c.y) end
  end
  for _,look in ipairs(self.looks) do
    if look.hit then sprites:draw(7,self.time-look.hit.at,look.hit.x,look.hit.y) end
  end
  for _,look in ipairs(self.looks) do
    if look.dust then sprites:draw(8,self.time-look.dust.at,look.dust.x,look.dust.y) end
  end
  sprites:draw(self.button,self.time,128,16)
  layer(1,2)
  sprites:draw(20,0,114,180,{palette=1})
  local timer=ui:hud().timer
  timer:draw(floor(self.seconds/10)+1,0,134,180)
  timer:draw(self.seconds%10+1,0,150,180)
  if scene.shown then ui:message(309,163,{scene.shown},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  scene.hud:bottom()
  g.pop()
  scene.stylus:draw()
end

function Screen:top()
  local g,ui,scene=love.graphics,self.ui,self.scene
  local mons=scene.course.teams[1].mons
  local sprites=self:upper()
  g.draw(ui:image(art,11,12,8,{opaque=true}))
  for i=2,1,-1 do
    local pic=self.pics[i]
    local mon=mons[pic.member]
    g.draw(Portrait.get(ui.cart,Portrait.of(mon),false,1,mon.gender==1,mon.shiny),0,pic.y-40)
  end
  -- The three digits of the score lie in the same layer as the board.
  local board,sheet=ui:image(art,9,10,8),ui:image(art,9,7,8)
  if not self.quads then
    local function part(x,y,w,h) return {g.newQuad(x,y,w,h,256,192),x,y} end
    self.quads={part(0,0,256,88),part(0,88,128,64),part(224,88,32,64),part(0,152,256,40)}
    self.digits={}
    for d=0,9 do self.digits[d]=g.newQuad(d%5*32,floor(d/5)*64,32,64,sheet:getDimensions()) end
  end
  for _,q in ipairs(self.quads) do g.draw(board,q[1],q[2],q[3]) end
  local score=self.score
  for i,digit in ipairs{floor(score/100),floor(score/10)%10,score%10} do g.draw(sheet,self.digits[digit],96+i*32,88) end
  sprites:draw(12,0,134,160,{palette=1})
  for team,look in ipairs(self.looks) do
    local x=88+32*team
    if look.icon then ui:icon(scene.course.teams[team].mons[look.icon],x-16,20) else sprites:draw(10,0,x,36) end
    if self.seconds>=10 and self.seconds<=55 then sprites:draw(self.places[team],0,x,24) end
  end
  for i=1,2 do
    if self.ready and self.ready[i] then sprites:draw(5,self.time,40,self.pics[i].y-24) end
  end
  ui:write(scene.course.teams[1].name,144,152,{ink=15,shade=14})
  ui:write(ui:text(309,154,{mons[self.nextName].nickname}),0,176,{ink=15,shade=14})
  ui:write(ui:text(309,304),114,74,{ink=15,shade=14})
  scene.hud:top()
end

return Screen
