-- The Dress Up screen, overlay 133. Archive a/0/4/6 and text bank 33.
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Body=require("src.core.game5.activities.MusicalBody")
local Nitro=require("src.core.game4.Nitro")
local Outfit=require("src.core.game5.activities.Outfit")
local Records=require("src.core.game5.activities.MusicalRecords")
local bit=require("bit")
local Dressing={}
local path,bank="a/0/4/6",33
local floor,abs,min,max=math.floor,math.abs,math.min,math.max
local circle,half,gap,places=0x10000,0x8000,0x1249,14
local far=0xc0
-- 0x021f50f4 gives markers 7 to 15 their part of the body.
local part={[7]=1,[8]=1,[9]=2,[10]=3,[11]=3,[12]=4,[13]=5,[14]=6,[15]=6}
-- 0x021f4ff4 and 0x021b9d54
local masks={1,2,12,16,32,64}
local words={16,17,23,20,21,22}
local everything=8

local function turn(a) return a*2*math.pi/circle end

-- 0x021b7458 puts a Prop anywhere outside the ring.
local function anywhere()
  while true do
    local x,y=8+math.random(0,239),32+math.random(0,127)
    local dx,dy=(x-128)*0.7391915,y-80
    if dx*dx+dy*dy>=84*84 then return x,y end
  end
end


local function say(g,s,id,a,b)
  s.message=g.text:get(bank,id):gsub("{%x+:(%d)}",function(n) return n=="0" and a or b end)
end

local function welcome(g,s) say(g,s,0,g.battle:label(s.mon)) end

local function record(s,id) return s.body.rows.u16(12*id+6),s.body.rows.u8(12*id+8) end

local function describe(g,s,id)
  s.described=id
  local _,kind=record(s,id)
  say(g,s,3,g.text:get(79,id+3),g.text:get(75,16+kind))
end

-- 0x021b9118: Props made for the part come first, then the ones that fit.
local function worth(s,item,class)
  local mask,kind=record(s,item.id)
  local made=class==1 and kind==0 or class==2 and kind==1 or class==3 and (kind==2 or kind==3)
    or class>=4 and class<=6 and kind==class
  local fits=masks[class] and bit.band(mask,masks[class])~=0
  local base=made and (item.new and 6000 or 5000) or fits and (item.new and 4000 or 3000)
    or item.new and 2000 or 1000
  return base+999-item.id
end

local function angle(s,i) return (s.ring+floor(i*circle/places))%circle end

local function refresh(s)
  local count=#s.items
  for i,slot in ipairs(s.slots) do
    local a=angle(s,i-1)
    slot.angle=a
    if not (s.spin and slot.item and s.spin.done<=(half-a)%circle) then
      slot.item=s.order[floor((s.base+(half+a)%circle+0x924)/gap)%count+1]
    end
  end
end

local function rotate(g,s,by)
  s.ring,s.base=(s.ring-by)%circle,(s.base+by)%(#s.items*gap)
  if abs(by)>2500 and s.quiet==0 then
    s.quiet=30
    g.audio:effect(0x624)
  end
  refresh(s)
end

-- 0x021b9028 sorts the list from the front and the ring turns once.
local function sort(g,s,class)
  local list={}
  for i,item in ipairs(s.items) do list[i]=item end
  table.sort(list,function(a,b) return worth(s,a,class)>worth(s,b,class) end)
  local count=#list
  local first=floor((s.base+0x19249)/gap)%count
  s.order={}
  for i,item in ipairs(list) do s.order[(first+i-1)%count+1]=item end
  s.class,s.speed,s.keyTurn=class,0,0
  s.spin={done=0,goal=circle+s.ring%gap}
end

local function sortBy(g,s,class)
  if class==s.class then class=everything end
  sort(g,s,class)
  if class==everything then say(g,s,5) else say(g,s,4,g.text:get(75,words[class])) end
  s.described=nil
  g.audio:effect(0x628)
end

local function settle(s)
  if abs(s.speed)>=0x30 or s.tilt==0 and s.sway==0 then return end
  s.tilt=s.tilt+s.sway
  if s.tilt>0 then s.sway=s.sway-(s.sway>0 and 0x80 or 0x2a)
  elseif s.tilt<0 then s.sway=s.sway+(s.sway<0 and 0x80 or 0x2a) end
  if abs(s.tilt)<0x200 and abs(s.sway)<0x200 then s.tilt,s.sway=0,0 end
end

local function spin(g,s)
  local left=s.spin.goal-s.spin.done
  local by=min(left,max(0x100,floor(left/10)))
  if left>0x1000 then s.tilt=max(-0x3000,s.tilt-0x200) else settle(s) end
  s.spin.done=s.spin.done+by
  rotate(g,s,by)
  if by==left then s.spin=nil end
end

local function seat(slot,s)
  local a=slot.angle
  local folded=a<half and a or circle-a
  local scale=folded<0x4000 and 1
    or folded<0x6e00 and 0.5+0.5*(0x6e00-folded)/0x2e00
    or folded<0x78e0 and 0.5*(0x78e0-folded)/0xae0 or 0
  return 128+math.sin(turn(a))*(72+s.slide),80+math.cos(turn(a))*(48+s.slide*2/3),scale,folded
end

local function spot(s,marker)
  local mark=s.marks[marker]
  return 128+mark.x,96+mark.y,mark.angle
end

-- The middle of a Prop that hangs on a marker.
local function hung(s,marker)
  local x,y=spot(s,marker)
  local dx,dy=s.body:offset(s.outfit.placed[marker])
  return x-dx,y-dy
end

local function over(x,y,px,py) return abs(floor(x)-px)<16 and abs(floor(y)-py)<16 end

local function band(x,y)
  local function inside(radius,squash)
    local dx,dy=(x-128)*squash,y-80
    return dx*dx+dy*dy<radius*radius
  end
  return inside(28,0.5384615),inside(68,0.7391915)
end

local function near(s,x,y,reach,id)
  local best,found=reach*reach
  for marker=7,15 do
    local fits=s.outfit.slots[marker] and s.marks[marker]
    if fits and id then
      fits=false
      for _,own in ipairs(Outfit.fits(s.outfit,id)) do fits=fits or own==marker end
    end
    if fits then
      local mx,my=spot(s,marker)
      local away=(x-mx)^2+(y-my)^2
      if away<best then best,found=away,marker end
    end
  end
  return found
end

local function itemOf(s,id)
  for _,item in ipairs(s.items) do if item.id==id then return item end end
end

local function put(s,id,x,y) table.insert(s.loose,1,{id=id,x=x,y=y}) end

local function fly(s,id,x,y,scale,tx,ty,done)
  s.flights[#s.flights+1]={id=id,x=x,y=y,scale=scale,tx=tx,ty=ty,age=0,done=done}
end

local function toRing(g,s,id,x,y)
  local item=itemOf(s,id)
  local tx,ty,scale=128,-32,0
  for _,slot in ipairs(s.slots) do
    if slot.item==item then tx,ty,scale=seat(slot,s) end
  end
  fly(s,id,x,y,1,tx,ty)
  s.flights[#s.flights].goal=scale
  item.out=false
  g.audio:effect(0x626)
end

local function scatter(s,id,x,y)
  local tx,ty=anywhere()
  fly(s,id,x,y,1,tx,ty,function() put(s,id,tx,ty) end)
end

-- 0x021b8444: a Prop already on that part of the body jumps off.
local function place(s,id,marker)
  for other,worn in pairs(s.outfit.placed) do
    if part[other]==part[marker] and (other==marker or part[marker]==3) and worn~=id then
      local x,y=hung(s,other)
      Outfit.remove(s.outfit,worn)
      scatter(s,worn,x,y)
      break
    end
  end
  Outfit.place(s.outfit,id,marker)
end

local function grab(g,s,id,from,x,y,scale)
  s.held={id=id,from=from,x=x,y=y,homeX=x,homeY=y,scale=scale or 1}
  s.carry=true
  describe(g,s,id)
end

local function drop(g,s)
  local held=s.held
  s.held,s.carry=nil,nil
  if not held then return end
  if held.marker then return place(s,held.id,held.marker) end
  local inner,outer=band(s.x,s.y)
  if outer and not inner then return toRing(g,s,held.id,s.x,s.y) end
  if not inner then return put(s,held.id,s.x,s.y) end
  if held.from=="ring" then toRing(g,s,held.id,s.x,s.y)
  elseif held.from=="loose" then
    fly(s,held.id,s.x,s.y,1,held.homeX,held.homeY,function() put(s,held.id,held.homeX,held.homeY) end)
  else
    fly(s,held.id,s.x,s.y,1,held.homeX,held.homeY,function() place(s,held.id,held.home) end)
  end
end

local function carry(g,s)
  local held=s.held
  held.x,held.y=s.x,s.y
  held.scale=min(1,held.scale+0x19a/0x1000)
  local marker=near(s,s.x,s.y,12,held.id)
  if marker and marker~=held.marker then g.audio:effect(0x627) end
  held.marker=marker
end

local function takeWorn(g,s)
  for marker=15,7,-1 do
    local id=s.outfit.placed[marker]
    if id then
      local x,y=hung(s,marker)
      if over(x,y,s.x,s.y) then
        Outfit.remove(s.outfit,id)
        grab(g,s,id,"worn",x,y)
        s.held.home=marker
        g.audio:effect(0x623)
        carry(g,s)
        return true
      end
    end
  end
end

local function takeLoose(g,s)
  for i,own in ipairs(s.loose) do
    if over(own.x,own.y,s.x,s.y) then
      table.remove(s.loose,i)
      grab(g,s,own.id,"loose",own.x,own.y)
      g.audio:effect(0x623)
      return true
    end
  end
end

local function bearing(x,y) return math.atan2((x-128)*48/72,y-80)*circle/(2*math.pi) end

-- 0x021b7cfc turns the ring with the pointer.
local function pull(g,s,pressed)
  local by=0
  if not pressed then by=floor((bearing(s.lastX,s.lastY)-bearing(s.x,s.y)+half)%circle-half) end
  s.swept=(s.swept or 0)+abs(by)
  if pressed or s.swept>=0x71c then
    s.swept,s.selected=0,nil
    for _,slot in ipairs(s.slots) do
      local x,y,scale=seat(slot,s)
      if scale>0 and not slot.item.out and over(x,y,s.x,s.y) then s.selected=slot.item break end
    end
    if pressed and s.selected then g.audio:effect(0x557) end
    if s.selected and s.described~=s.selected.id then describe(g,s,s.selected.id) end
  end
  s.grip=true
  if pressed then return end
  if abs(by)<=0xe3 or abs(by)>=0x4000 then s.speed=0 return end
  rotate(g,s,by)
  if by*s.speed>0 and abs(by)<abs(s.speed) then s.speed=floor((s.speed+by)/2) else s.speed=by end
  if s.speed*s.tilt>0 then s.tilt=0
  elseif s.speed>0 and s.tilt>-0x3000 and s.speed*15>s.tilt*-10 then s.tilt=s.tilt-0x100
  elseif s.speed<0 and s.tilt<0x3000 and s.speed*-15>s.tilt*10 then s.tilt=s.tilt+0x100 end
end

local function pullOut(g,s)
  local item=s.selected
  for _,slot in ipairs(s.slots) do
    if slot.item==item then
      local _,_,scale=seat(slot,s)
      item.out=true
      grab(g,s,item.id,"ring",s.x,s.y,scale)
      g.audio:effect(0x625)
    end
  end
  s.selected,s.grip=nil,nil
end

local function burst(s,x,y) s.burst={x=x,y=y,age=0} end

local function finish(g,s)
  if s.held then return end
  s.mode,s.speed,s.keyTurn="away",0,0
  s.selected,s.grip=nil,nil
  burst(s,s.down and s.x or 128,s.down and s.y or 176)
  g.audio:effect(0x622)
end

local function handle(g,s,held,pressed)
  local dragging
  if held then
    s.x,s.y=s.touchX,min(176,max(16,s.touchY))
    if s.held and s.held.keys then return end
    if s.carry then carry(g,s)
    elseif pressed and takeWorn(g,s) then
    elseif pressed and near(s,s.x,s.y,16) then
      sortBy(g,s,part[near(s,s.x,s.y,16)])
      return
    else
      if pressed or s.grip then
        local inner,outer=band(s.x,s.y)
        if outer and not inner then
          dragging=true
          pull(g,s,pressed)
        elseif s.grip and s.selected and abs(s.tilt)<0x16c then pullOut(g,s) end
      end
      if not dragging and pressed then takeLoose(g,s) end
      if pressed and not s.held and not s.selected and s.y>160 and s.x>96 and s.x<160 then finish(g,s) end
    end
  elseif s.wasHeld then
    if s.carry then drop(g,s) end
    s.grip,s.selected=nil,nil
    if s.described and not s.held then s.described=nil welcome(g,s) end
  end
  if s.speed~=0 and not dragging then
    rotate(g,s,s.speed)
    if s.speed>0x80 or s.speed< -0x88 then s.speed=(s.speed<0 and math.ceil or floor)(s.speed*0.75)
    else s.speed=0 end
  end
  s.lastX,s.lastY=s.x,s.y
end

-- 0x021b98a0 shows the pen turn the ring and pull out a Prop.
local function lesson(g,s)
  local d=s.demo
  local n,step=d.index,d.step
  local ticks=(step==1 or step==3) and 15*n or (step==5 or step==7) and 60 or 30
  if step==1 or step==3 then
    local total=gap*n*(step==1 and 1 or -1)
    local by=floor(total/ticks)
    local a=turn(total-by*d.tick)
    d.x,d.y=128+math.sin(a)*72,80+math.cos(a)*48
    rotate(g,s,by)
  elseif step==5 or step==7 then
    local k=d.tick/60
    d.x,d.y=162+30*k,120+40*k
    s.touchX,s.touchY=floor(d.x),floor(d.y)
    handle(g,s,true,d.tick==0)
  elseif step==6 and d.tick==0 or step==8 and d.tick==0 then
    handle(g,s,false,false)
  end
  s.wasHeld=step==5 or step==7
  d.tick=d.tick+1
  if d.tick>ticks then d.tick,d.step=0,step+1 end
  if d.step==9 then
    s.demo,s.wasHeld,s.mode=nil,nil,"ring"
    welcome(g,s)
  end
end

local function save(g,s)
  local rows={}
  for marker=7,15 do
    local id=s.outfit.placed[marker]
    if id and #rows<8 then rows[#rows+1]={id=id,slot=marker-7,angle=s.outfit.angles[marker] or 0} end
  end
  Records.dressed(Records.state(g.player),rows)
end

local function answer(g,s,yes)
  burst(s,s.down and s.x or yes and 32 or 224,s.down and s.y or 168)
  s.worn=nil
  if yes then
    g.audio:effect(0x54e)
    save(g,s)
    s.mode,s.wait="leave",60
  else
    g.audio:effect(0x7aa)
    s.outfit.angles={}
    s.mode="back"
    welcome(g,s)
  end
end

-- 0x021b95ac: a worn Prop turns a little on its marker.
local function tip(g,s,by)
  local old=s.outfit.angles[s.worn] or 0
  local new=min(0xaaa,max(-0xaaa,old+by))
  s.outfit.angles[s.worn]=new
  s.dial=(s.dial or 0)+old-new
  if abs(s.dial)>0x71c then
    s.dial=0
    g.audio:effect(0x629)
  end
end

local function check(g,s,held,pressed)
  if not held then s.gripped,s.last=nil,nil return end
  local x,y=s.touchX,s.touchY
  s.x,s.y=x,y
  if pressed then
    if y>=136 and x<48 then return answer(g,s,true) end
    if y>=136 and x>=216 then return answer(g,s,false) end
    local best=256
    s.gripped,s.last=nil,nil
    for marker in pairs(s.outfit.placed) do
      local px,py=hung(s,marker)
      local away=(px-x)^2+(py-y)^2
      if away<=best then best,s.gripped=away,marker end
    end
  end
  if not s.gripped then return end
  s.worn=s.gripped
  local px,py=hung(s,s.worn)
  local now=math.atan2(y-py,x-px)*circle/(2*math.pi)
  if s.last then tip(g,s,floor((s.last-now+half)%circle-half)) end
  s.last=now
end

local function animate(s)
  if s.burst then
    s.burst.age=s.burst.age+1
    if s.burst.age>=18 then s.burst=nil end
  end
  for i=#s.flights,1,-1 do
    local f=s.flights[i]
    f.age=f.age+1
    if f.age>=10 then
      table.remove(s.flights,i)
      if f.done then f.done() end
    end
  end
  for _,star in ipairs(s.stars) do
    if star.wait==0 then
      star.x,star.y=math.random(0,55),math.random(0,191)
      if math.random(0,1)==1 then star.x=256-star.x end
      star.kind=math.random(0,1)+(star.y>0x5a and 0 or 2)
      star.age,star.wait=0,400+math.random(0,199)
    else star.wait,star.age=star.wait-1,(star.age or 0)+1 end
  end
end

local function keyTurn(g,s)
  if s.keyTurn==0 or s.spin then return end
  local by=max(-0x249,min(0x249,s.keyTurn))
  s.keyTurn=s.keyTurn-by
  rotate(g,s,by)
end

local function tick(g,s)
  s.ticks,s.quiet=s.ticks+1,max(0,s.quiet-1)
  if s.shut<128 then s.shut=s.shut+8 end
  animate(s)
  local pressed=s.hit
  local held=s.down or s.hit
  s.hit=nil
  if s.mode=="enter" then
    s.fade=max(0,s.fade-1/16)
    if s.spin then spin(g,s) elseif s.fade==0 then s.mode=s.demo and "lesson" or "ring" end
  elseif s.mode=="lesson" then
    lesson(g,s)
    if s.mode=="ring" then return end
    settle(s)
  elseif s.mode=="ring" then
    if s.spin then spin(g,s)
    else
      handle(g,s,held,pressed)
      settle(s)
      keyTurn(g,s)
    end
    s.wasHeld=held
  elseif s.mode=="away" then
    s.slide=min(far,s.slide+6)
    if s.slide==far then
      s.mode="check"
      say(g,s,1)
    end
  elseif s.mode=="check" then check(g,s,held,pressed)
  elseif s.mode=="back" then
    s.slide=max(0,s.slide-6)
    if s.slide==0 then s.mode,s.wasHeld="ring",nil end
  elseif s.mode=="leave" then
    if s.wait>0 then s.wait=s.wait-1
    else
      s.fade=min(1,s.fade+1/16)
      if s.fade==1 then s.mode="done" g:resume() end
    end
  end
end

function Dressing.update(g,dt)
  local s=g.service
  s.clock=min(0.25,s.clock+dt)
  while s.clock>=1/60 and g.service==s and s.mode~="done" do
    s.clock=s.clock-1/60
    tick(g,s)
  end
end

local function front(s)
  local best,found=circle
  for _,slot in ipairs(s.slots) do
    local folded=min(slot.angle,circle-slot.angle)
    if folded<best then best,found=folded,slot end
  end
  return found
end

local function choose(g,s,held,by)
  local fits=Outfit.fits(s.outfit,held.id)
  local at=0
  for i,marker in ipairs(fits) do if marker==held.marker then at=i end end
  local marker=fits[(at-1+by)%#fits+1]
  if marker~=held.marker then g.audio:effect(0x627) end
  held.marker=marker
end

local function handKeys(g,s,key)
  local held=s.held
  if key=="left" or key=="up" then choose(g,s,held,-1)
  elseif key=="right" or key=="down" then choose(g,s,held,1)
  else
    s.held,s.described=nil,nil
    if key=="a" then place(s,held.id,held.marker)
    else
      local x,y=spot(s,held.marker)
      toRing(g,s,held.id,x,y)
    end
    welcome(g,s)
  end
end

local function lose(s,id)
  for i,own in ipairs(s.loose) do
    if own.id==id then table.remove(s.loose,i) return own.x,own.y end
  end
  for marker,worn in pairs(s.outfit.placed) do
    if worn==id then
      local x,y=hung(s,marker)
      Outfit.remove(s.outfit,id)
      return x,y
    end
  end
end

local function ringKeys(g,s,key)
  if s.held then return s.held.keys and handKeys(g,s,key) end
  if s.spin or s.down then return end
  if key=="b" or key=="start" then return finish(g,s) end
  if key=="left" or key=="right" then
    s.keyTurn=s.keyTurn+(key=="right" and gap or -gap)
  elseif key=="up" or key=="down" then
    local by=key=="up" and 1 or -1
    local class=s.class==everything and 0 or s.class
    repeat
      class=(class+by)%7
      local found=class==0
      for marker in pairs(s.outfit.slots) do found=found or part[marker]==class end
    until found
    sortBy(g,s,class==0 and s.class or class)
  elseif key=="a" and s.keyTurn==0 then
    local item=front(s).item
    if item.out then
      local x,y=lose(s,item.id)
      if x then toRing(g,s,item.id,x,y) end
      return
    end
    describe(g,s,item.id)
    local fits=Outfit.fits(s.outfit,item.id)
    if #fits==0 then return end
    item.out=true
    s.held={id=item.id,from="ring",keys=true,scale=1,x=128,y=80}
    for _,marker in ipairs(fits) do
      if not s.held.marker and not s.outfit.placed[marker] then s.held.marker=marker end
    end
    s.held.marker=s.held.marker or fits[1]
    g.audio:effect(0x625)
  end
end

local function checkKeys(g,s,key)
  if key=="a" or key=="start" then return answer(g,s,true) end
  if key=="b" then return answer(g,s,false) end
  local list={}
  for marker=7,15 do if s.outfit.placed[marker] then list[#list+1]=marker end end
  if #list==0 then return end
  if key=="left" or key=="right" then
    local at=0
    for i,marker in ipairs(list) do if marker==s.worn then at=i end end
    if at==0 then at=key=="right" and 0 or 1 end
    s.worn=list[(at-1+(key=="right" and 1 or -1))%#list+1]
    local x,y=hung(s,s.worn)
    burst(s,x,y+24)
    g.audio:effect(0x557)
  elseif key=="up" or key=="down" then
    s.worn=s.worn or list[1]
    tip(g,s,key=="up" and 0x155 or -0x155)
  end
end

function Dressing.press(g,key)
  local s=g.service
  if s.mode=="ring" then ringKeys(g,s,key)
  elseif s.mode=="check" then checkKeys(g,s,key) end
end

function Dressing.tap(g,x,y)
  local s=g.service
  if s.mode~="ring" and s.mode~="check" then return end
  s.touchX,s.touchY,s.down,s.hit=floor(x),floor(y),true,true
end

function Dressing.drag(g,x,y)
  local s=g.service
  if s.down then s.touchX,s.touchY=floor(x),floor(y) end
end

function Dressing.lift(g) g.service.down=nil end

local function art(g,s)
  if s.art then return s.art end
  local cart=g.cart
  local a={cells={}}
  s.art=a
  a.cloth=Art.screen(cart,path,7,12,4,{height=256})
  a.ring=Art.screen(cart,path,7,11,4,{height=512,blocks=true})
  a.drape=Art.screen(cart,path,10,16,3)
  a.right=Art.screen(cart,path,10,14,3,{width=512,blocks=true})
  a.left=Art.screen(cart,path,10,15,3,{width=512,blocks=true})
  a.banks={[17]=Animation.nanr(Art.member(cart,path,21)),[19]=Animation.nanr(Art.member(cart,path,23))}
  local tiles={[17]={5,0,2},[19]={6,1,1},[20]={8,2,2}}
  function a.cell(cells,index,x,y)
    local key=cells..":"..index
    local t=tiles[cells]
    a.cells[key]=a.cells[key] or Art.cell(cart,path,t[1],cells,index,t[2],nil,t[3])
    a.cells[key](floor(x),floor(y))
  end
  function a.play(cells,sequence,age,x,y)
    a.cell(cells,Animation.frame(a.banks[cells],sequence,age).index,x,y)
  end
  local set=Nitro.textures(cart:member(path,25))
  local tex=set.textureByIndex[0]
  local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,set.paletteByIndex[0]))
  a.new=love.graphics.newImage(data)
  a.new:setFilter("nearest","nearest")
  data:release()
  return a
end

local function shade(s)
  if s.fade<=0 then return end
  love.graphics.setColor(0,0,0,s.fade)
  love.graphics.rectangle("fill",0,0,256,192)
  love.graphics.setColor(1,1,1)
end

function Dressing.upper(g)
  local s,lg=g.service,love.graphics
  local a=art(g,s)
  lg.setColor(1,1,1)
  lg.draw(a.right,128-s.shut,0)
  lg.draw(a.left,s.shut-128,0)
  lg.draw(a.drape,0,0)
  for _,star in ipairs(s.stars) do
    if star.kind then a.play(19,star.kind,star.age,star.x,star.y) end
  end
  if s.message and s.shut==128 then
    require("src.core.game5.View").frame(g,0,144,256,48)
    local y=152
    for line in (s.message.."\n"):gmatch("(.-)\n") do
      g.font:draw(line,10,y,{color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}})
      y=y+16
    end
    lg.setColor(1,1,1)
  end
  shade(s)
end

local function drawRing(s,a,tilt)
  local lg=love.graphics
  local list={}
  for i,slot in ipairs(s.slots) do
    local x,y,scale,folded=seat(slot,s)
    if scale>0 then list[#list+1]={x=x,y=y,scale=scale,depth=folded,item=slot.item,i=i} end
  end
  table.sort(list,function(m,n) return m.depth>n.depth or m.depth==n.depth and m.i<n.i end)
  for _,own in ipairs(list) do
    if own.item.out then lg.setColor(0,0,0) end
    s.body:case(own.item.id,own.x,own.y,own.scale,tilt)
    lg.setColor(1,1,1)
    if own.item.new and s.ticks%90<45 then
      lg.draw(a.new,floor(own.x),floor(own.y+8),0,own.scale,own.scale,16,16)
    end
  end
end

function Dressing.draw(g)
  local s,lg=g.service,love.graphics
  local a=art(g,s)
  lg.setColor(1,1,1)
  local roll=floor(s.ticks/2)%256
  for x=-roll,255,256 do for y=roll-256,191,256 do lg.draw(a.cloth,x,y) end end
  lg.draw(a.ring,0,s.slide)
  if s.slide>0 then lg.draw(a.ring,0,s.slide-512) end
  if s.slide<far then drawRing(s,a,-turn(s.tilt)) end
  local held=s.held
  local worn={}
  for marker,id in pairs(s.outfit.placed) do worn[marker-7]={id=id,tip=-turn(s.outfit.angles[marker] or 0)} end
  if held and held.marker then worn[held.marker-7]={id=held.id} end
  lg.push()
  lg.translate(128+s.marks[4].x,96+s.marks[4].y)
  s.body:draw(s.mon,0,false,0,false,worn)
  lg.pop()
  for i=#s.loose,1,-1 do
    local own=s.loose[i]
    local dx,dy=own.x-128,own.y-80
    local away=max(1,math.sqrt(dx*dx+dy*dy))
    s.body:case(own.id,own.x+dx/away*s.slide,own.y+dy/away*s.slide*2/3,1)
  end
  for _,f in ipairs(s.flights) do
    local k=f.age/10
    s.body:case(f.id,f.x+(f.tx-f.x)*k,f.y+(f.ty-f.y)*k,f.scale+((f.goal or 1)-f.scale)*k)
  end
  if held and not held.marker then
    lg.setColor(0,0,0)
    s.body:case(held.id,held.x+2,held.y+2,held.scale)
    lg.setColor(1,1,1)
    s.body:case(held.id,held.x,held.y,held.scale)
  end
  if s.slide>far-64 then
    local y=0xa0+far-s.slide
    a.cell(20,0,32,y)
    a.cell(20,1,224,y)
  end
  if s.burst then a.play(17,2,s.burst.age,s.burst.x,s.burst.y) end
  if s.demo and s.demo.step<9 and s.mode=="lesson" and s.demo.x and s.demo.step%2==1 then a.cell(20,2,s.demo.x,s.demo.y) end
  shade(s)
end

function Dressing.release(s) s.body:release() end

function Dressing.open(g,outfit,mon)
  local screen=require("src.core.game5.menu.Services")
  local state=Records.state(g.player)
  local s={outfit=outfit,mon=mon,body=Body.new(g.cart),items={},slots={},loose={},flights={},stars={},
    ring=0,speed=0,tilt=0,sway=0,quiet=0,keyTurn=0,slide=0,shut=0,ticks=0,clock=0,fade=1,mode="enter",x=0,y=0}
  outfit.angles=outfit.angles or {}
  s.marks=s.body:markers(mon,0,false)
  for i,prop in ipairs(outfit.props) do s.items[i]={id=prop.id,new=Records.isNew(state,prop.id)} end
  s.order=s.items
  for i=1,min(places,#s.items) do s.slots[i]={} end
  s.base=#s.items*gap-half
  for i=1,8 do s.stars[i]={wait=math.random(1,200)} end
  for _,own in ipairs(state.outfit or {}) do
    local item=itemOf(s,own.id)
    if item and not outfit.used[own.id] then
      item.out=true
      put(s,own.id,anywhere())
    end
  end
  for id in pairs(outfit.used) do itemOf(s,id).out=true end
  sort(g,s,everything)
  refresh(s)
  if state.outfit then welcome(g,s) else
    say(g,s,6)
    s.demo={step=1,tick=0,index=4}
  end
  g.audio:effect(0x54e)
  screen.open(g,Dressing,s)
  return outfit
end

return Dressing
