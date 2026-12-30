-- Disc Catch: all three of each team stand on a field in the water and jump
-- for the discs that sail in from the upper screen. The further down one is
-- caught, the more it is worth (pokeathlon_disc_catch*.c).
--
-- Places have 4096 to a pixel and mean the middle of what can be seen of a
-- Pokémon; ground is the spot it stands on, in whole pixels.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Fixed=require("src.core.game4.pokeathlon.events.PennantCaptureFixed")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local UiArt=require("src.core.game4.UiArt")
local Course -- loaded late, it loads the events
local floor,trunc=math.floor,Fixed.trunc
local Event={number=4,built=true}
local Scene={}
Scene.__index=Scene

local art="a/2/3/5"
local one=Fixed.one
local length,most=1800,200
-- Where the four teams start and where their three rows are.
local columns,rows={40,96,160,216},{40,88,152}
-- The upper screen and the gap between the two that a disc crosses.
local lower=288
local field={left=8,right=248,top=8,bottom=180}
-- The rows of 8 pixels each computer Pokémon keeps to, and how often it jumps
-- at a disc in its reach.
local homes={{3,5},{7,6},{15,6}}
local chances={3,6,36}
local sounds={point=2189,push=2206,back=2230,launch=2243,catch=2244,jump=2245,stay=1523}
local catchPitch={[1]=0,[2]=128,[3]=0,[5]=192}
local boardPitch={[2]=128,[3]=256}

-- What the results say about it.
function Event.words(ui,score) return ui:text(309,295,{score}) end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,phase="count",clock=0,water=0,left=length,teams={},all={},touching={},
    finger={},discs={{index=1},{index=2}},delay=0,board={0,0,0,0},flash={},turn=1,shake=0},Scene)
  local table4=Binary.reader(cart:member("a/1/7/0",7))
  local function row(n,star) return table4.u32((n*5+star)*4) end
  local start={}
  for t=1,Data.teams do
    local team={index=t,held=1,score=0,frames=0,lastFrames=0,x=0,y=0,mons={}}
    for i,mon in ipairs(course.teams[t].mons) do
      local s=mon.stats
      local sprite=Mons.new(ui,mon,t)
      sprite.offset,sprite.radius=Fixed.circle(cart,17,mon.file.wide)
      sprite:pose("walk",1)
      local x,y=columns[t],rows[i]
      local v={team=team,member=i,number=#self.all+1,sprite=sprite,state="field",facing=2,signal=0,
        jump=s[Data.jump],half=row(0,s[Data.jump]),high=trunc(row(1,s[Data.jump])*one/10),
        power=trunc(row(2,s[Data.power])*one/10),speed=trunc(row(3,s[Data.stamina])*one/10),
        velocity=Fixed.vec(),direction=Fixed.vec(),groundX=x,groundY=y}
      v.home=Fixed.vec(x*one,Fixed.toCentre(sprite,y)*one)
      v.place,v.target=v.home,v.home
      v.look={x=x,y=v.home.y/one,ground=y,frame=0}
      team.mons[i]=v
      self.all[v.number]=v
      self.touching[v.number]={}
      if t==1 then start[i]={x,y} end
    end
    self.teams[t]=team
  end
  for _,v in ipairs(self.all) do
    if v.team.index>1 then
      local wait=(v.team.index-1)*2+(v.member-1)*8
      v.mind={think=wait,move=wait}
      self:pickHome(v)
    end
  end
  self.stylus=Stylus.new(ui,{x=columns[1],y=rows[2],speed=5})
  self.hud=Hud.new(ui,{event=4,start=start})
  ui:dim(1,0);ui:dim(0,6)
  return self
end

function Scene:count(v,name,n) Course.count(self.course,v.team.index,v.member,name,n) end

-- ------- the Pokémon

local function inPlay(v) return v.state=="field" or v.state=="jump" end
local function ground(v,at)
  at=at or v.place
  return floor(at.x/one),Fixed.toGround(v.sprite,floor(at.y/one))
end
local function offField(v,at)
  local x,y=ground(v,at)
  return x<field.left or x>=field.right or y<field.top or y>=field.bottom
end

local function aim(v,x,y) v.target,v.dragged=Fixed.vec(x*one,y*one),true end

-- Without a star for it a Pokémon can't jump, it only ducks.
function Scene:jump(v)
  if v.jump>0 then
    self:count(v,"jumps")
    v.timer,v.state=2*v.half,"jump"
  end
  v.signal=10
end

local function toZero(v,step)
  if math.abs(v)<step then return 0 end
  return v>0 and v-step or v+step
end

local function move(v)
  local delta=Fixed.sub(v.target,v.place)
  local far=Fixed.mag(delta)
  if v.knocked then
    local drag=Fixed.scale(3277,Fixed.unit(v.velocity))
    local x,y=math.abs(drag.x),math.abs(drag.y)
    if v.dragged then
      local against=Fixed.scale(floor(v.power/100),v.direction)
      x,y=x+math.abs(against.x),y+math.abs(against.y)
    end
    v.velocity={x=toZero(v.velocity.x,x),y=toZero(v.velocity.y,y)}
    v.place={x=v.place.x+v.velocity.x,y=v.place.y+v.velocity.y}
    v.target=v.place
    if v.velocity.x~=0 or v.velocity.y~=0 then return end
    v.knocked=false
  end
  if far>0 then
    local way=Fixed.unit(delta)
    v.facing=Fixed.direction(way)
    local step=far<=v.speed and delta or Fixed.scale(v.speed,way)
    v.place={x=v.place.x+step.x,y=v.place.y+step.y}
    v.direction=way
  end
end

function Scene:step(v)
  if v.state=="back" then v.state="field"
  elseif v.state=="fallen" then
    v.timer=v.timer-1
    if v.timer==0 then
      v.place,v.target,v.velocity,v.facing,v.knocked,v.state=v.home,v.home,Fixed.vec(),2,false,"back"
    end
  elseif v.state=="field" then
    move(v)
    if offField(v) then
      self:count(v,"failures");self:count(v,"falls")
      if v.draggedOff then self:count(v,"selfImpedes") end
      v.draggedOff,v.timer,v.state=false,90,"fallen"
    end
  else
    v.timer=v.timer-1
    if v.timer==0 then v.state="field" end
    move(v)
  end
end

-- Two that meet are thrown apart once, each by the power of the other. The
-- small ones fly a fifth further.
local function clamp(v) return math.max(-8*one,math.min(8*one,v)) end
function Scene:bump()
  local all,touching=self.all,self.touching
  for i=1,#all do
    local a=all[i]
    for j=i+1,#all do
      local b=all[j]
      local met=false
      if inPlay(a) and inPlay(b) then
        local p,q=a.sprite,b.sprite
        local d={x=a.place.x-b.place.x,y=a.place.y+Fixed.toCircle(p,0)*one-b.place.y-Fixed.toCircle(q,0)*one}
        met=Fixed.mag(d)<=(p.radius+q.radius)*one and not touching[i][j]
      end
      touching[i][j]=met
      if met then
        local push=Fixed.unit(Fixed.sub(a.place,b.place))
        local function thrown(v,by)
          local power=by.power
          if not v.sprite.art.large then power=trunc(power*6/5) end
          return Fixed.scale(power,push,v.direction)
        end
        local u,w=thrown(a,b),thrown(b,a)
        a.velocity={x=clamp(u.x),y=clamp(u.y)}
        b.velocity={x=clamp(-w.x),y=clamp(-w.y)}
        b.facing=Fixed.direction(push)
        a.knocked,b.knocked=true,true
      end
    end
  end
end

-- ------- the finger

local function touched(team)
  local best,least
  for i,v in ipairs(team.mons) do
    local d=Fixed.mag({x=team.x*one-v.place.x,y=team.y*one-v.place.y})
    if d<80*one and (not least or d<least) then best,least=i,d end
  end
  return best
end

-- touch is the stylus of the tick before, as the cartridge sends it round.
function Scene:feel(team,touch)
  if touch.down then
    team.began=not team.began and not team.down
    team.down,team.x,team.y,team.frames=true,touch.x,touch.y,team.frames+1
  else team.lastFrames,team.frames,team.began,team.down=team.frames,0,false,false end
end

function Scene:control(team)
  local v=team.mons[team.held]
  v.dragged=false
  if team.began then
    local i=touched(team)
    if i then team.holding,team.held=true,i end
  elseif team.down then
    if team.holding then
      if v.state=="fallen" then team.holding=false
      elseif math.abs(team.x-floor(v.place.x/one))>8 or math.abs(team.y-floor(v.place.y/one))>8 then
        aim(v,team.x,team.y)
        v.draggedOff=offField(v,v.target)
      end
    end
  else
    -- A short tap makes it jump.
    if team.holding and v.state=="field" and touched(team)==team.held and team.lastFrames<=5 then self:jump(v) end
    team.holding=false
  end
end

-- ------- the discs

-- Fifteen ways down, all with the same wave in them.
local function discX(progress,path)
  return trunc(38*progress*(path-7)/1000)+128+floor(Fixed.sine(2*progress)*64/65536)
end

function Scene:launch(seconds)
  local random=self.ui.random
  local first,fast=seconds>=55,seconds<20
  self.delay=(first or seconds>=20 and seconds<40) and 30 or 0
  local speed=fast and (random(0,1)+1)*4 or 4
  for i=1,first and 1 or 2 do
    local disc=self.discs[i]
    if not disc.state then
      disc.state,disc.progress,disc.x,disc.path,disc.speed,disc.timer="fly",0,0,random(0,14),speed,0
      return
    end
  end
end

-- The outer corners of a band count for the next one.
local function corner(x,y,last)
  return y==last-1 and (x<8 or x>23) or y==last-2 and (x<5 or x>26) or y==last-3 and (x<2 or x>29)
end
local bands={{9,1,2},{15,2,3},{20,3,5}}
function Event.worth(x,y)
  x,y=trunc(x/8),trunc(y/8)
  for _,band in ipairs(bands) do
    if y<band[1] then return corner(x,y,band[1]) and band[3] or band[2] end
  end
  return 5
end

function Scene:catch(disc)
  if disc.progress<lower then return false end
  for _,v in ipairs(self.all) do
    if v.state=="jump" then
      local x,y=ground(v)
      if Fixed.mag({x=(x-disc.x)*one,y=(y-disc.progress+lower)*one})<=(v.sprite.radius+14)*one then
        local points=Event.worth(x,y)
        v.team.score=math.min(most,v.team.score+points)
        disc.state,disc.points,disc.owner="caught",points,v.team.index
        self:count(v,"points")
        return true
      end
    end
  end
  return false
end

function Scene:flyDisc(disc)
  if disc.state=="fly" then
    if self:catch(disc) then return end
    if disc.progress>=480 then disc.progress,disc.state=0,"landed"
    else
      disc.progress=disc.progress+disc.speed
      disc.x=discX(disc.progress,disc.path)
    end
  elseif disc.state=="landed" then
    disc.progress=disc.progress+disc.speed
    if disc.progress>=48 then disc.state=nil end
  elseif disc.state=="caught" then
    disc.timer=disc.timer+1
    if disc.timer>=20 then disc.state=nil end
  end
end

-- ------- the computer's nine

function Scene:pickHome(v)
  local random,mind=self.ui.random,v.mind
  local home=homes[v.member]
  mind.y=(home[1]+random(0,home[2]-1))*8
  mind.home=columns[v.team.index]+(random(0,4)-2)*8
  mind.disc=nil
end

local function nearDisc(v,disc,reach)
  if (disc.progress or 0)<lower then return false end
  local x,y=floor(v.place.x/one)-disc.x,floor(v.place.y/one)-disc.progress+lower
  return (v.sprite.radius+reach)^2>=x*x+y*y
end

function Scene:think(v)
  local mind=v.mind
  if not mind.disc then
    mind.x=mind.home
    for _,disc in ipairs(self.discs) do if disc.state and nearDisc(v,disc,56) then mind.disc=disc end end
  elseif mind.disc.state then mind.x=discX(mind.y+lower,mind.disc.path)
  else mind.disc=nil end
  aim(v,mind.x,mind.y)
end

function Scene:computers()
  local total=0
  for _,team in ipairs(self.teams) do total=total+team.score end
  for _,v in ipairs(self.all) do
    local mind=v.mind
    if mind and inPlay(v) then
      mind.move=mind.move-1
      if mind.move==0 then self:pickHome(v);mind.move=90 end
      mind.think=mind.think-1
      if mind.think==0 then self:think(v);mind.think=20 end
      if mind.disc and nearDisc(v,mind.disc,16) then
        local roll=self.ui.random(0,99)
        -- Meant to hold a team back that is far ahead, but the cartridge looks
        -- at the score of the team before it.
        local ahead=floor(total/4)+20<self.teams[v.team.index-1].score
        if roll<(ahead and 0 or chances[v.member]) then self:jump(v) end
      end
    end
  end
end

function Scene:play()
  self.left=self.left-1
  self.seconds=floor((self.left+30)/30)
  for i,team in ipairs(self.teams) do self:feel(team,i==1 and self.finger or {}) end
  self:computers()
  if self.delay==0 then self:launch(self.seconds) else self.delay=self.delay-1 end
  for _,disc in ipairs(self.discs) do self:flyDisc(disc) end
  for _,team in ipairs(self.teams) do
    self:control(team)
    for _,v in ipairs(team.mons) do self:step(v) end
  end
  self:bump()
end

-- ------- what is shown of it

function Scene:showDisc(disc)
  local ui,look=self.ui,disc.look
  if not disc.state then disc.look=nil;return end
  if disc.state=="caught" then
    if look.points then return end
    look.points,look.at,look.own=disc.points,self.water,disc.owner==1
    look.x,look.y=discX(disc.progress,disc.path),disc.progress-lower
    if look.own then
      self.shake=4
      ui:effect(sounds.point,catchPitch[disc.points])
    end
    ui:effect(sounds.catch)
    return
  end
  if not look then
    look={angle=0}
    disc.look=look
    ui:effect(sounds.launch)
  end
  local y=disc.progress+(disc.state=="landed" and 480 or 0)
  look.top=y<lower
  look.x,look.y=discX(y,disc.path),look.top and y or y-lower
  if not look.top and look.x>16 then disc.shadow=1 end
  look.scale=1.2+trunc(Fixed.sine(look.angle)/18)/one
  look.angle=look.angle+10
end

-- How far up a jump is at a frame of it, and how large the Pokémon looks.
local function lift(v,frame)
  local curve=(frame-v.half)^2-v.half^2
  if curve==0 then return 0,1 end
  local offset=math.max(-24*one,trunc(v.high)*curve)
  return -floor(offset/one),1-trunc((offset-4*one)/100)/one
end

local squash={.7,.7,1,1.3}
function Scene:showMon(v)
  local ui,look=self.ui,v.look
  local fallen=v.state=="fallen"
  local x,y=ground(v)
  x,y=math.max(0,math.min(255,x)),math.max(0,math.min(255,y))
  local centre=Fixed.toCentre(v.sprite,y)
  look.ground=y
  if fallen and not look.fallen then
    look.falling=6
    ui:effect(sounds.push)
  elseif look.fallen and not fallen then
    look.splash={x=x,y=centre,at=self.clock}
    look.falling,look.hidden,look.scale,look.height=nil,false,1,0
    ui:effect(sounds.back)
  end
  look.fallen=fallen
  local jumped=v.signal>0
  if jumped then v.signal=v.signal-1 end
  if look.falling then
    look.falling=look.falling-1
    if look.falling==0 then look.hidden=true
    elseif look.falling>0 then
      look.scale=1-(6-look.falling)*410/one
      -- Over the lower edge it also goes down.
      if Fixed.toGround(v.sprite,y)>=field.bottom then look.x,look.y=x,y+(6-look.falling)*4 end
    end
  else
    look.x,look.y=x,centre
    v.sprite:pose("walk",v.facing-1)
    if jumped then
      if v.team.index==1 and not look.jumping and not look.ducked then
        ui:effect(v.jump==0 and sounds.stay or sounds.jump)
      end
      if v.jump==0 then look.ducked,look.squash=true,0 else look.jumping=true end
    else look.ducked=false end
    if look.squash and not jumped then
      look.squash=look.squash+1
      if look.squash>#squash then look.squash=nil end
    end
    if look.jumping then
      look.height,look.scale=lift(v,look.frame)
      look.frame=look.frame+1
      if look.frame>2*v.half then look.jumping,look.frame,look.height,look.scale=false,0,0,1 end
    end
  end
  v.sprite:step()
end

-- The cartridge sends one team's score a tick.
function Scene:showScore()
  self.turn=self.turn%4+1
  local t=self.turn
  local score=self.teams[t].score
  local gain=score-self.board[t]
  if gain==0 then return end
  self.board[t],self.flash[t]=score,self.clock
  if t==1 and gain>1 then self.ui:effect(sounds.point,boardPitch[gain] or 320) end
end

function Scene:show()
  self.clock=self.clock+1
  for _,disc in ipairs(self.discs) do self:showDisc(disc) end
  for _,v in ipairs(self.all) do self:showMon(v) end
  self:showScore()
end

function Scene:tick()
  local phase=self.phase
  if phase~="out" then self.water=self.water+1 end
  if next(self.ui.fades) then return end
  if self.shake>0 then self.shake=self.shake-1 end
  local pen=self.stylus:tick()
  if phase=="count" then
    self.clock=self.clock+1
    for _,v in ipairs(self.all) do v.sprite:step() end
    if self.hud:begin() then self.phase="race" end
  elseif phase=="race" then
    self:play()
    if pen.began then self.course.instructions=math.min(9999,self.course.instructions+1) end
    self.finger={down=pen.down,x=floor(pen.x),y=floor(pen.y)}
    self:show()
    self.hud:left(30*self.seconds)
    if self.left==0 then self.phase,self.shown="finish",self.teams[1].score end
  elseif phase=="finish" then
    self.board[1]=self.teams[1].score
    if self.hud:finish(function() return self.shown end) then self.phase="out";self.ui:dim(-1,6) end
  elseif phase=="out" then
    self.result,self.done={},true
    for i,team in ipairs(self.teams) do self.result[i]=team.score end
  end
end

-- ------- the picture

function Scene:sea(char,pal)
  return self.ui:image(art,char,5+math.max(0,floor(self.water/4)-1)%6,pal,{opaque=true})
end

-- Below and above the map of the water there is only its first tile, which
-- a shake lets in.
function Scene:rim(shift)
  local g,shared=love.graphics,self.ui.shared
  if not shared.discRim then
    local image=UiArt.tiles(self.ui.cart,art,4,0,1,1,{opaque=true})
    image:setWrap("repeat","repeat")
    shared.discRim={image=image,quad=g.newQuad(0,0,256,8,8,8)}
  end
  g.draw(shared.discRim.image,shared.discRim.quad,0,shift>0 and 192-shift or -8-shift)
end

function Scene:drawDisc(disc,sprites,top)
  local look=disc.look
  if not look or look.points or look.top~=top then return end
  sprites:draw(not top and disc.shadow or 2,self.clock,look.x,look.y)
end
function Scene:drawFlying(disc,sprites,top)
  local look=disc.look
  if not look or look.points or look.top~=top then return end
  sprites:draw(0,self.clock,look.x,look.y-40,{scale=look.scale})
end

local shakes={[0]=0,0,3,-4,4}
function Scene:bottom()
  local g,ui=love.graphics,self.ui
  local shift=shakes[self.shake]
  g.draw(self:sea(4,0),0,-shift)
  if shift~=0 then self:rim(shift) end
  g.draw(ui:image(art,2,1,0),0,-8-shift)
  g.push();g.translate(0,shift)
  local common=ui:hud()
  local discs,effects=ui:sprites(art,15,18,17,16),ui:sprites(art,19,22,21,20)
  local order={}
  for i,v in ipairs(self.all) do order[i]=v end
  table.sort(order,function(a,b)
    if a.look.ground~=b.look.ground then return a.look.ground<b.look.ground end
    return a.number>b.number
  end)
  -- Where it stands, below the jump.
  local function feet(v) return v.look.x,Fixed.toGround(v.sprite,v.look.y) end
  for _,v in ipairs(order) do
    if not v.look.hidden and not v.sprite.buried then
      local x,y=feet(v)
      common.shadow:draw(v.sprite.art.large and 1 or 0,0,x,y)
    end
  end
  for i=2,1,-1 do self:drawDisc(self.discs[i],discs,false) end
  for _,v in ipairs(order) do
    if v.team.index==1 and not v.look.hidden then
      local x,y=feet(v)
      common.ring:draw(0,self.clock,x,y)
    end
  end
  for _,v in ipairs(order) do
    local look,mon=v.look,v.sprite
    if not look.hidden then
      local x,y=feet(v)
      local scale=look.scale or 1
      local tall=look.squash and squash[look.squash] or scale
      -- It grows from its feet, and shrinks to its middle when it falls.
      local size=mon.half*2
      local from=look.falling and mon.top+floor((size-mon.top)/2) or size-1
      mon:draw(x,y,{shadow=false,centre=true,sx=scale,sy=tall,height=(look.height or 0)-(from-mon.half)*(1-tall)})
    end
  end
  for _,v in ipairs(self.all) do
    local splash=v.look.splash
    if splash then effects:draw(5,self.clock-splash.at,splash.x,splash.y) end
  end
  for i=2,1,-1 do self:drawFlying(self.discs[i],discs,false) end
  for i=2,1,-1 do
    local look=self.discs[i].look
    if look and look.points then
      effects:draw(4,self.water-look.at,look.x,look.y-40)
      if look.own then effects:draw(look.points==5 and 3 or look.points-1,self.water-look.at,look.x,look.y-40) end
    end
  end
  if self.shown then ui:message(309,160,{self.shown},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
  g.pop()
  if self.phase=="race" then self.stylus:draw() end
end

local badges={{8,72},{168,16},{168,32},{168,48}}
function Scene:top()
  local g,ui=love.graphics,self.ui
  g.draw(self:sea(4,3))
  local sprites=ui:sprites(art,23,26,25,24)
  for row=0,11 do
    for side=-1,1,2 do sprites:draw(20,self.clock,128+side*(row+4)*8,8+16*row) end
  end
  g.draw(ui:image(art,11,12,3))
  g.draw(ui:image(art,11,13,3))
  if not ui.shared.discDigits then
    local image=ui:image(art,11,14,3,{width=160,height=128,key="digits"})
    local set={image=image}
    for i=0,9 do set[i]=g.newQuad(i%5*32,floor(i/5)*64,32,64,160,128) end
    ui.shared.discDigits=set
  end
  local digits=ui.shared.discDigits
  for i=0,2 do g.draw(digits.image,digits[floor(self.board[1]/10^(2-i))%10],32*i,0) end
  for i,at in ipairs(badges) do
    if self.flash[i] then sprites:draw(3+i,self.clock-self.flash[i],at[1],at[2])
    else sprites:draw(i-1,self.clock,at[1],at[2]) end
    ui:write(self.course.teams[i].name,at[1]+16,at[2]-8,{ink=15,shade=14})
  end
  local seconds=math.max(0,(self.seconds or 61)-1)
  local pal={palette=seconds<=3 and 3 or seconds<=20 and 2 or 1}
  sprites:draw(8,self.clock,210,76)
  sprites:draw(9+floor(seconds/10),self.clock,230,76,pal)
  sprites:draw(9+seconds%10,self.clock,246,76,pal)
  local discs=ui:sprites(art,15,18,17,16)
  for i=2,1,-1 do self:drawDisc(self.discs[i],discs,true) end
  for i=2,1,-1 do self:drawFlying(self.discs[i],discs,true) end
  self.hud:top()
end

return Event
