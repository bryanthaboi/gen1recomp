-- Pennant Capture: one of the team at a time is flicked over a sandy field,
-- gathers pennants and brings them to the goal at its lower end, where the
-- next one takes over (pokeathlon_pennant_capture*.c).
--
-- Places and speeds have 4096 to a pixel. The touch screen follows the
-- player's Pokémon, which always stands at 128,96.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Fixed=require("src.core.game4.pokeathlon.events.PennantCaptureFixed")
local Hud=require("src.core.game4.pokeathlon.Hud")
local Mons=require("src.core.game4.pokeathlon.Mons")
local Pictures=require("src.core.game4.pokeathlon.events.PennantCapturePictures")
local Stylus=require("src.core.game4.pokeathlon.Stylus")
local UiArt=require("src.core.game4.UiArt")
local Course -- loaded late, it loads the events
local floor,trunc,single,pixel=math.floor,Fixed.trunc,Fixed.single,Fixed.pixel
local Event={number=1,built=true}
local Scene={}
Scene.__index=Scene

local art="a/2/2/4"
local one=Fixed.one
local length,most,carried=1800,999,9
local places={count=5,spots=20}
local sounds={gain=1506,otherGain=1515,point=2191,spin=2192,hit=2211,flick=2253,full=2254}

-- What the results say about it.
function Event.words(ui,score) return ui:text(309,292,{score}) end

-- Pairs of places in 8 pixels. A list ends at the first with a zero.
local function pairsAt(bytes,first,count)
  local out={}
  for i=0,count-1 do
    local x,y=bytes:byte(first+i*2+1,first+i*2+2)
    out[i+1]=x>0 and y>0 and {x=x*8,y=y*8} or false
  end
  return out
end
local function known(list)
  local out={}
  for i,v in ipairs(list) do if not v then break end;out[i]=v end
  return out
end

function Event.new(ui,course)
  Course=Course or require("src.core.game4.pokeathlon.Course")
  local cart=ui.cart
  local self=setmetatable({ui=ui,course=course,phase="count",clock=0,left=length,teams={},pennants={},nextSpot=1,
    finger={},hits={},flicks={},cpu={timer=6,turn=0}},Scene)
  local rows=Binary.reader(cart:member("a/1/7/0",4))
  local function row(n,star) return rows.u32((n*5+star)*4) end
  for t=1,Data.teams do
    local team={index=t,member=1,direction=1,pennants=0,score=0,points=0,freeze=0,steps=0,delay=0,hold=0,
      place=Fixed.vec((208+32*(t-1))*one,416*one),speed=Fixed.vec(),mons={},stats={},contacts={},touching={},
      swap=0,shownSwap=0,step=0,timer=0,offset=0,flash=0,shownPennants=0,shownScore=0,marks={},pops={}}
    for i,mon in ipairs(course.teams[t].mons) do
      local s=mon.stats
      local sprite=Mons.new(ui,mon,t)
      sprite.offset,sprite.radius=Fixed.circle(cart,14,mon.file.wide)
      sprite:pose("walk",0)
      team.mons[i]=sprite
      team.stats[i]={knock=single(row(0,s[Data.power])/10),accel=single(row(1,s[Data.speed])/10),
        scale=single(row(2,s[Data.stamina])/10),stun=row(3,s[Data.skill]),top=row(4,s[Data.stamina])}
    end
    self.teams[t]=team
  end
  for i=1,places.count do self.pennants[i]={active=false,poleAt=0} end
  local layout=cart:member("a/2/2/5",ui.random(0,19))
  self.items,self.blocks=known(pairsAt(layout,0,10)),known(pairsAt(layout,20,20))
  self.spots=pairsAt(layout,60,20)
  for i,v in ipairs(self.spots) do self.spots[i]=v or {x=0,y=0} end
  -- The computer's list of blocks is read from ten pairs too early: it takes
  -- the ten things to walk past for blocks and knows only half of the blocks.
  self.cpu.blocks=known(pairsAt(layout,0,20))
  self:refill()
  self.pictures=Pictures.new(ui,course.teams[1].mons)
  self.stylus=Stylus.new(ui,{x=128,y=96,speed=6})
  self.hud=Hud.new(ui,{event=1,start={{128,Fixed.toCentre(self.teams[1].mons[1],96)}}})
  ui:reveal(6)
  return self
end

function Scene:count(team,name,n) Course.count(self.course,team.index,team.member,name,n) end

-- ------- pennants

function Scene:refill()
  for _=1,places.count do
    local empty
    for _,v in ipairs(self.pennants) do if not v.active then empty=v;break end end
    if not empty then return end
    empty.active,empty.spot=true,self.nextSpot
    self.nextSpot=self.nextSpot%places.spots+1
  end
end

function Scene:pickUp(team)
  local radius=(team.mons[team.member].radius+8)*one
  team.full=false
  for i,pennant in ipairs(self.pennants) do
    local spot=self.spots[pennant.spot]
    if pennant.active and Fixed.mag({x=team.place.x-spot.x*one,y=team.place.y-spot.y*one})<radius then
      if team.pennants>=carried then
        if not team.touching[i] then team.touching[i],team.full=true,true end
        return
      end
      team.touching[i],pennant.active=true,false
      team.pennants=team.pennants+1
      return
    end
    team.touching[i]=false
  end
end

-- ------- running

local function middle(team)
  local mon=team.mons[team.member]
  return pixel(team.place.x),Fixed.toCentre(mon,pixel(team.place.y))
end
-- The middle of the circle that bumps, in whole pixels.
local function circle(team)
  local x,y=middle(team)
  local mon=team.mons[team.member]
  return x,Fixed.toCircle(mon,y),mon.radius
end

-- The faster one knocks over somebody who runs the same way, and takes two
-- pennants off it.
function Scene:knockDown(a,b)
  local p,q=Fixed.mag(a.speed),Fixed.mag(b.speed)
  if p==q then return false end
  local fast,slow=a,b
  if p<q then fast,slow=b,a end
  if fast.direction~=slow.direction or Fixed.direction(fast.speed)~=fast.direction or fast.down then return false end
  local taken=math.min(2,slow.pennants)
  slow.pennants=slow.pennants-taken
  fast.pennants=math.min(carried,fast.pennants+taken)
  slow.down=slow.stats[slow.member].stun+pixel(Fixed.mag(fast.speed))
  self:count(slow,"failures")
  slow.speed=Fixed.scale(trunc(single(4096*fast.stats[fast.member].knock)),fast.speed)
  fast.speed=Fixed.vec()
  fast.freeze,slow.freeze=18,6
  return true
end

function Scene:bump()
  local hit
  for i,a in ipairs(self.teams) do
    if not a.depositing then
      local ax,ay,ar=circle(a)
      for j,b in ipairs(self.teams) do
        if i~=j and not b.depositing then
          local bx,by,br=circle(b)
          if Fixed.mag({x=(ax-bx)*one,y=(ay-by)*one})<(ar+br)*one then
            if not a.contacts[j] then
              if not self:knockDown(a,b) then a.freeze,b.freeze=6,6 end
              a.speed,b.speed=Fixed.limit(a.speed,11*one),Fixed.limit(b.speed,11*one)
              a.contacts[j],b.contacts[i]=true,true
              hit=hit or Fixed.scale(ar*one,Fixed.unit({x=(bx-ax)*one,y=(by-ay)*one}),{x=ax*one,y=ay*one})
              self:count(a,"tackles");self:count(b,"tackles")
              break
            end
          else a.contacts[j],b.contacts[i]=false,false end
        end
      end
    end
  end
  return hit
end

function Scene:walls(team,from)
  local x,y=pixel(from.x),pixel(from.y)
  local radius=team.mons[team.member].radius
  local hit
  for _,block in ipairs(self.blocks) do
    local dx,dy=block.x-x+128,block.y-y+96
    if dx>=-32 and dx<=288 and dy>=-32 and dy<=224 then
      local kind,side,place=Fixed.block(from,team.place,radius,block,16)
      if kind then
        hit=kind..side
        -- Once it leans on a side it is not set back there again.
        if kind=="inside" or hit~=team.wall then team.place=place end
        team.speed=Fixed.bounce(team.speed,kind,side,-0.3)
        break
      end
    end
  end
  team.wall=hit
end

function Scene:deposit(team)
  local x,y=team.place.x,team.place.y
  if y>408*one and x>=208*one and x<=304*one and team.pennants>0 and not team.down then
    team.points,team.pennants,team.depositing=team.pennants,0,true
    team.speed,team.direction,team.steps=Fixed.vec(),2,10
    self:count(team,"points",team.points)
  end
  if team.steps==0 or not team.depositing then return end
  if team.delay>0 then team.delay=team.delay-1;return end
  if team.points>0 then team.score,team.points=math.min(most,team.score+1),team.points-1 end
  team.steps=team.steps-1
  if team.steps==0 then
    team.swapping,team.swap=true,1
    self:count(team,"switches")
  else team.delay=4 end
end

local function clamp(v,low,high) return math.max(low*one,math.min(high*one,v)) end

function Scene:run(team)
  self:deposit(team)
  if team.depositing then return end
  local from=team.place
  local x,y=from.x+team.speed.x,from.y+team.speed.y
  -- The way into the goal is narrower than the field.
  y=clamp(y,104,x>=208*one and x<=304*one and 416 or 392)
  if y>392*one then x=clamp(x,208,304) else x=clamp(x,144,368) end
  team.place={x=x,y=y}
  self:walls(team,from)
  local hit=self:bump()
  if hit and not self.hit then self.hit={x=pixel(hit.x),y=pixel(hit.y)} end
  team.speed=Fixed.slow(team.speed,2457+(self.heldTooLong and 0x3000 or 0))
  if team.down and not team.swapping then
    team.down=team.down-1
    if team.down==0 then team.down=nil end
  end
  self:pickUp(team)
end

-- ------- flicks

local function forget(team) team.hold,team.from,team.to=0,nil,nil end

function Scene:flick(team)
  local stats=team.stats[team.member]
  local scale=trunc(single(stats.accel*stats.scale)/8*4096)
  local push=Fixed.scale(scale,Fixed.sub(team.to,team.from))
  local speed=Fixed.limit({x=team.speed.x+push.x,y=team.speed.y+push.y},stats.top*one)
  team.speed,team.direction=speed,Fixed.direction(speed)
  self.flicked={x=pixel(team.place.x),y=pixel(team.place.y)}
end

-- touch is the stylus of the tick before, as the cartridge sends it round.
function Scene:control(team,touch)
  local began=touch.down and not team.held
  team.held=touch.down or false
  if team.swapping then
    -- The field waits for the picture of each half of the change.
    if team.swap==1 and team.shown==1 then team.member,team.swap,team.direction=team.member%3+1,2,1
    elseif team.swap==2 and team.shown==2 then
      team.swap,team.swapping,team.depositing,team.direction=0,false,false,1
    end
  end
  if team.swapping or team.down or team.freeze>0 or team.depositing then
    team.dragging=false;forget(team);return
  end
  local released=false
  if began then
    local mon=team.mons[team.member]
    if Fixed.mag({x=(touch.x-128)*one,y=(touch.y-Fixed.toCentre(mon,96))*one})<80*one then
      team.dragging,team.from,team.to=true,{x=touch.x*one,y=touch.y*one},{x=touch.x*one,y=touch.y*one}
    end
  elseif team.held then
    if team.hold<255 then team.hold=team.hold+1 else self.heldTooLong=true end
    if not team.dragging then return end
    team.to={x=touch.x*one,y=touch.y*one}
  else
    if team.dragging then
      if team.hold<=30 then team.aimed=true end
      team.dragging,self.heldTooLong=false,false
    end
    released=true
  end
  if team.aimed then self:flick(team);team.aimed=false end
  if released then forget(team) end
end

-- ------- the computer's three

local function onField(x,y)
  if y<104 then return false end
  if y<=392 then return x>=144 and x<=368 end
  return x>=208 and x<=304
end

-- Rates the 48 squares around it and aims at one of the best.
function Scene:think(team)
  if team.depositing or team.down or team.freeze>0 then return end
  local random=self.ui.random
  local at={}
  for i,v in ipairs(self.teams) do local x,y=circle(v);at[i]={x=x,y=y} end
  local own=at[team.index]
  local cells={}
  for i=0,47 do
    local x=own.x-96+i%6*32+random(0,31)
    cells[i]={x=x,y=own.y-128+floor(i/6)*32+random(0,31),score=0}
  end
  local x,y=pixel(team.place.x),pixel(team.place.y)
  for i=0,47 do
    local cell=cells[i]
    local score=0
    local function near(v) return cell.x-16<=v.x and v.x<cell.x+16 and cell.y-16<=v.y and v.y<cell.y+16 end
    if i>=19 and i<=22 then score=score+4 end
    for _,v in ipairs(self.pennants) do if v.active and near(self.spots[v.spot]) then score=score+7 end end
    for j,v in ipairs(at) do if j~=team.index and near(v) then score=score-3 end end
    for _,v in ipairs(self.cpu.blocks) do if near(v) then score=score-2 end end
    if not onField(cell.x,cell.y) then score=score-100 end
    if i>=30 and i<=35 then
      if y>256 then score=score+3 end
      if team.pennants>0 then
        score=score+team.pennants
        if i<=32 and x>256 or i>=33 and x<256 then score=score+2 end
      end
    elseif i<=5 and y<256 then score=score+3 end
    cell.score=score
  end
  local best,list=-1000,nil
  for i=0,47 do
    if cells[i].score>best then best,list=cells[i].score,{} end
    if cells[i].score==best then list[#list+1]=cells[i] end
  end
  local aim=list[random(0,#list-1)+1]
  team.from={x=own.x*one,y=Fixed.toCentre(team.mons[team.member],own.y)*one}
  team.to={x=aim.x*one,y=aim.y*one}
  team.aimed=true
end

-- All three every six ticks, one in each.
function Scene:computers()
  local cpu=self.cpu
  cpu.timer=cpu.timer+1
  if cpu.timer>=6 then cpu.timer,cpu.thinking=0,true end
  if not cpu.thinking then return end
  self:think(self.teams[cpu.turn+2])
  cpu.turn=(cpu.turn+1)%3
  if cpu.turn==0 then cpu.thinking=false end
end

function Scene:play()
  self.left=self.left-1
  self:computers()
  self.flicked,self.hit=nil,nil
  for i,team in ipairs(self.teams) do
    self:control(team,i==1 and self.finger or {})
  end
  local frozen={}
  for i,team in ipairs(self.teams) do
    if team.freeze>0 then team.freeze,frozen[i]=team.freeze-1,true end
  end
  for i,team in ipairs(self.teams) do if not frozen[i] then self:run(team) end end
  self:refill()
end

-- ------- what is shown of it

function Scene:view() return pixel(self.teams[1].place.x)-128,pixel(self.teams[1].place.y)-96 end

function Scene:sound(id,x,y) if x>=0 and x<256 and y>=0 and y<192 then self.ui:effect(id) end end

local function push(list,at,most)
  list.next=(list.next or 0)%most+1
  list[list.next]=at
end

-- One leaves through the goal, the next one comes up out of it.
function Scene:change(team)
  if team.shownSwap~=team.swap then team.shownSwap,team.step=team.swap,0 end
  if team.swap==0 then return end
  local leaving=team.swap==1
  if team.step==0 then
    team.timer,team.step=0,1
    if not leaving then team.gone=false end
  elseif team.step==1 then
    team.offset,team.timer=team.offset+(leaving and 8 or -8),team.timer+1
    if team.timer>=32 then
      team.step=2
      if leaving then team.gone=true else team.offset=0 end
    end
  elseif team.step==2 then
    if not leaving then team.shown,team.step=2,3
    elseif team.index==1 and self.pictures:slide(team.member) or team.index>1 and self.pictures:wait(team.index) then
      team.shown,team.step=1,3
    end
  end
end

function Scene:show()
  local ui=self.ui
  self.clock=self.clock+1
  local left,up=self:view()
  if self.hit then
    push(self.hits,{x=self.hit.x,y=self.hit.y,at=self.clock},4)
    self:sound(sounds.hit,self.hit.x-left,self.hit.y-up)
  end
  if self.teams[1].full then ui:effect(sounds.full) end
  if self.flicked then
    push(self.flicks,{x=self.flicked.x,y=self.flicked.y,at=self.clock},4)
    self:sound(sounds.flick,self.flicked.x-left,self.flicked.y-up)
  end
  for i,team in ipairs(self.teams) do
    self:change(team)
    local mon=team.mons[team.member]
    local x,y=pixel(team.place.x)-left,pixel(team.place.y)-up+team.offset
    local own=i==1
    if team.down and not team.depositing then
      if not team.dizzy then team.dizzy=self.clock end
      mon:pose("spin");team.flash=0
      if not ui:playing(sounds.spin) then self:sound(sounds.spin,x,y) end
    else
      team.dizzy=nil
      if team.flash>0 and not team.depositing then mon:pose("land",team.direction-1);team.flash=team.flash-1
      else mon:pose("walk",team.direction-1) end
    end
    if team.shownPennants<team.pennants then
      team.flash,team.mark,team.markAt=10,8,self.clock
      self:sound(own and sounds.gain or sounds.otherGain,x,y)
    elseif not team.depositing and team.shownPennants>team.pennants then team.mark,team.markAt=9,self.clock end
    team.shownPennants=team.pennants
    if team.shownScore<team.score then
      push(team.pops,self.clock,2)
      self:sound(sounds.point,x,y)
    end
    team.shownScore=team.score
    mon:step()
  end
  for _,pennant in ipairs(self.pennants) do
    if pennant.spot~=pennant.shown then pennant.shown,pennant.poleAt=pennant.spot,self.clock end
  end
end

function Scene:total(team) return math.min(most,team.score+team.points) end

function Scene:tick()
  local phase=self.phase
  if next(self.ui.fades) then
    if phase=="count" then self:show() end
    return
  end
  local pen=self.stylus:tick()
  if phase=="count" then
    self:show()
    if self.hud:begin() then self.phase="race" end
  elseif phase=="race" then
    self:play()
    if self.left==0 then self.phase="finish";return end
    if pen.began then self.course.instructions=math.min(9999,self.course.instructions+1) end
    self.finger={down=pen.down,x=floor(pen.x),y=floor(pen.y)}
    -- With the pad every flick starts at the Pokémon again.
    if pen.ended and pen.pad then pen.x,pen.y=128,96 end
    self:show()
    self.hud:left(self.left)
  elseif phase=="finish" then
    if self.hud:finish(function() self.shown=self:total(self.teams[1]);return self.shown end) then
      self.phase="out";self.ui:dim(-1,6)
    end
  elseif phase=="out" then
    self.result,self.done={},true
    for i,team in ipairs(self.teams) do self.result[i]=self:total(team) end
  end
end

-- ------- the picture

function Scene:sprites() return self.ui:sprites(art,14,17,16,15) end

-- The field, with the sea around it in six pictures.
function Scene:field()
  local frame=floor(self.clock/5)%6
  local shared=self.ui.shared
  shared.pennantSea=shared.pennantSea or {}
  if not shared.pennantSea[frame] then
    local base=UiArt.member(self.ui.cart,art,1)
    local sea=UiArt.member(self.ui.cart,art,3)
    local function data(file) return Binary.sections(file,"RGCN").RAHC.dataOffset+24 end
    local to,from=data(base)+0x1800,data(sea)+frame*0x800
    local tiles=base:sub(1,to)..sea:sub(from+1,from+0x800)..base:sub(to+0x801)
    shared.pennantSea[frame]=UiArt.screen(self.ui.cart,art,tiles,2,0,{height=512,width=512,blocks=true,opaque=true})
  end
  return shared.pennantSea[frame]
end

function Scene:bottom()
  local g,ui=love.graphics,self.ui
  local left,up=self:view()
  g.draw(self:field(),-left,-up)
  local sprites,shared=self:sprites(),ui:hud()
  local list={}
  local function add(depth,draw) list[#list+1]={depth=depth,order=#list,draw=draw} end
  local function seen(v) return v.x>=left-32 and v.x<=left+288 and v.y>=up-32 and v.y<=up+224 end
  local function place(depth,v,seq,at) add(depth,function() sprites:draw(seq,at and self.clock-at or self.clock,v.x-left,v.y-up) end) end
  local function depth(y) return (256-(y-up))*8+5 end
  for _,v in ipairs(self.blocks) do if seen(v) then place(2054,v,1) end end
  for _,v in ipairs(self.items) do if seen(v) then place(2060,v,6);place(3,v,5) end end
  for _,pennant in ipairs(self.pennants) do
    local spot=self.spots[pennant.spot]
    if seen(spot) then place(depth(spot.y)+9,spot,0);place(depth(spot.y)+8,spot,4,pennant.poleAt) end
  end
  for i=1,4 do
    if self.flicks[i] then place(depth(self.flicks[i].y)+2,self.flicks[i],4,self.flicks[i].at) end
    if self.hits[i] then place(4,self.hits[i],7,self.hits[i].at) end
  end
  for _,team in ipairs(self.teams) do
    local at={x=pixel(team.place.x),y=pixel(team.place.y)+team.offset}
    local x,y,near=at.x-left,at.y-up,depth(at.y)
    local mon=team.mons[team.member]
    if not team.gone then
      if not mon.buried then add(near+6004,function() shared.shadow:draw(mon.art.large and 1 or 0,0,x,y) end) end
      add(near+3004,function() shared.ring:draw(team.index-1,self.clock,x,y) end)
      add(near+4,function() mon:draw(x,y,{shadow=false}) end)
    end
    if team.dizzy then
      add(near+3,function() sprites:draw(2,self.clock-team.dizzy,x,y-(mon.mon.file.tall and 24 or 16)) end)
    end
    for i=1,2 do if team.pops[i] then place(2,at,3,team.pops[i]) end end
    if team.mark then place(1.5,at,team.mark,team.markAt) end
  end
  table.sort(list,function(a,b) if a.depth~=b.depth then return a.depth>b.depth end;return a.order>b.order end)
  for _,v in ipairs(list) do v.draw() end
  if self.shown then ui:message(309,157,{self.shown},0,160,256,{font=ui.bold,ink=15,shade=14}) end
  self.hud:bottom()
  if self.phase=="race" then self.stylus:draw() end
end

-- The big numbers are pieces of another map.
local function digits(ui)
  if not ui.shared.pennantDigits then
    local image=ui:image(art,5,9,4,{width=160,height=128,key="digits"})
    local set={image=image}
    for i=0,9 do set[i]=love.graphics.newQuad(i%5*32,floor(i/5)*64,32,64,160,128) end
    ui.shared.pennantDigits=set
  end
  return ui.shared.pennantDigits
end

function Scene:top()
  local g,ui=love.graphics,self.ui
  local sprites=ui:sprites(art,10,13,12,11)
  g.draw(ui:image(art,6,8,4,{opaque=true}))
  g.draw(ui:image(art,5,7,4))
  local set,score=digits(ui),self.teams[1].shownScore
  for i=0,2 do g.draw(set.image,set[floor(score/10^(2-i))%10],(14+4*i)*8,24) end
  self.pictures:draw()
  sprites:draw(4,0,112,8)
  for i=4,1,-1 do
    local team=self.teams[i]
    local x=72+40*i
    sprites:draw(4+i,0,x,148)
    ui:icon(self.course.teams[i].mons[team.member],x-16,132)
    if team.dizzy then sprites:draw(1,self.clock-team.dizzy,x,148) end
    if not team.depositing then
      sprites:draw(0,0,x,116);sprites:draw(3,0,x,116);sprites:draw(9+team.shownPennants,0,x,116)
    end
    for n=1,2 do if team.pops[n] then sprites:draw(2,self.clock-team.pops[n],x,148) end end
  end
  local seconds=floor(self.left/30)
  ui:hud().topTimer:draw(floor(seconds/10)+1,0,128,8)
  ui:hud().topTimer:draw(seconds%10+1,0,144,8)
  self.pictures:caption()
  self.hud:top()
end

return Event
