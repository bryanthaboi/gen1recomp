-- The flat rooms of the Frontier's places (frontier_map.c and field2d/*.c):
-- one or two backgrounds, people who walk in steps of a tile, a few loose
-- pictures such as doors, and a view that stays on the player. Everything
-- moves in whole frames. What is drawn is loaded when it is first drawn.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Particles = require("src.core.game4.battle.Particles")
local Portrait = require("src.core.game4.battle.Portrait")
local Spl = require("src.core.game4.battle.anim.Spl")
local Room = {}
Room.__index = Room
local rooms, people, props, lights = "a/1/8/3", "a/1/7/9", "a/1/8/4", "a/1/8/8"
local floor, abs = math.floor, math.abs
local PLAYER, OBJECTS = 32, 32
local none = 65535

-- ------- tables

local cached=setmetatable({},{__mode="k"})
local function store(cart)
  cached[cart]=cached[cart] or {images={},anims={}}
  return cached[cart]
end

function Room.params(cart,id)
  local known=store(cart)
  known.maps=known.maps or Binary.reader(cart:table("frontier.maps"))
  local r,at=known.maps,id*40
  local function word(i) return r.u16(at+i*2) end
  local scroll=word(17)
  return {id=id,script=word(6),bank=word(7),music=word(8),size=word(9),
    bg3={screen=word(11),char=word(12),palette=word(13)},
    bg2=word(14)~=none and {screen=word(14),char=word(15),palette=word(16)} or nil,
    follows=floor(scroll/256)==1}
end

-- CharSprite_GetCharIndex
local function character(cart,sprite)
  local known=store(cart)
  if not known.characters then
    local r=Binary.reader(cart:tableAt(42,0x2B40,610))
    known.characters={}
    for i=0,151 do
      local id=r.u16(i*4)
      if not known.characters[id] then known.characters[id]=r.u16(i*4+2) end
    end
  end
  return known.characters[sprite] or 0
end

local function sequences(cart,path,member)
  local known=store(cart).anims
  local key=path.."/"..member
  known[key]=known[key] or Animation.nanr(Art.member(cart,path,member))
  return known[key].animations
end

-- ------- a picture's run through its frames

local function start(anim,seq)
  if anim.seq==seq then return end
  anim.seq,anim.frame,anim.ticks,anim.done=seq,1,0,nil
end
local function setFrame(anim,frame) anim.frame,anim.ticks,anim.done=frame,0,nil end
local function advance(anim,list,ticks)
  local run=list[anim.seq+1]
  if not run or anim.done then return end
  anim.ticks=anim.ticks+ticks
  while anim.ticks>=run.frames[anim.frame].duration do
    anim.ticks=anim.ticks-run.frames[anim.frame].duration
    if anim.frame<#run.frames then anim.frame=anim.frame+1
    elseif run.playback_type==2 or run.playback_type==4 then anim.frame=(run.loop_start or 0)+1
    else anim.done,anim.ticks=true,0 return end
  end
end
local function shown(anim,list)
  local run=list[anim.seq+1]
  local frame=run and run.frames[math.min(anim.frame,#run.frames)]
  return frame and frame.cell_id or 0
end

-- ------- people

-- Pixels of a step and its frames, by what the person does.
local moves={[2]={8,16},[3]={4,16},[6]={16,16},[7]={4,16},[1]={2,0},[5]={16,0},
  [8]={2,0},[9]={4,0},[10]={8,0},[11]={16,0}}
local way={[0]={0,-1},{0,1},{-1,0},{1,0}}
local kinds={[0]=0,3,2,4,0,5,6,8,7,8,2,6}
local limits={[0]=1,255,8,2,4,16,16,2,4}
local pace={[0]=0,2,2,0,2,1,1,8,6}
local keeps={[2]=true,[4]=true,[5]=true,[6]=true,[7]=true,[8]=true}

function Room:pose(o)
  if o.frame==0 or not o.length then return o.fromX,o.fromY end
  local part=o.frame/o.length
  local dx,dy=(o.x-o.fromX)*part,(o.y-o.fromY)*part
  return o.fromX+(dx<0 and math.ceil(dx) or floor(dx)),o.fromY+(dy<0 and math.ceil(dy) or floor(dy))
end

local function move(o,action,dir)
  local how=moves[action]
  o.action,o.dir,o.frame=action,dir,0
  o.fromX,o.fromY=o.x,o.y
  o.length=how and how[1]
  if how then o.x,o.y=o.x+way[dir][1]*how[2],o.y+way[dir][2]*how[2] end
end

local function advanceObject(o)
  if o.action==0 then return end
  o.frame=o.frame+1
  if o.frame>=o.length then o.action,o.frame,o.fromX,o.fromY=0,0,o.x,o.y end
end

local function startPose(o,kind,dir)
  local anim,before,frame=o.anim,o.kind,o.anim.frame
  o.kind,o.count=kind,0
  if kind==0 then start(anim,dir)
  elseif kind==1 then start(anim,4)
  elseif kind==3 then start(anim,(o.drawn or dir)+5)
  else start(anim,dir+(kind==4 and 9 or 5)) end
  o.drawn=dir
  if before~=kind then
    if keeps[kind] and o.keptKind==kind then setFrame(anim,o.keptFrame) end
    if keeps[before] then o.keptKind,o.keptFrame=before,frame end
  end
end

local function pose(self,o)
  if o.shownAction~=o.action or o.shownDir~=o.dir or o.frame==0 then
    o.shownAction,o.shownDir=o.action,o.dir
    startPose(o,o.set==2 and 0 or kinds[o.action],o.dir)
  end
  local limit=limits[o.kind]
  if limit~=255 and limit<o.count+1 then return end
  if o.kind==3 then
    if o.count==0 then setFrame(o.anim,2) else o.anim.seq=nil start(o.anim,o.drawn+5) end
  elseif o.kind>0 then advance(o.anim,sequences(self.cart,people,o.anims),pace[o.kind]) end
  o.count=o.count+1
end

-- The files with cells and animations belong to a set of poses. Only the
-- players' own pictures have the larger one, with running.
function Room:gfx(sprite,set) if not self.sets[sprite] then self.sets[sprite]=set end end
function Room:dropGfx(sprite) self.sets[sprite]=nil end

local function dress(self,o)
  o.set=self.sets[o.sprite] or 1
  o.char=character(self.cart,o.sprite)
  -- Most have nine pictures, and walk to the right as a mirror image. Those
  -- with twelve (0x1800 bytes) have files of their own.
  local whole=#self.cart:member(people,o.char*2+14)==0x1830
  if o.set==0 then o.cells=3
  elseif o.set==1 then o.cells=whole and 7 or 5
  else o.cells=whole and 11 or 9 end
  o.anims=o.cells+1
end

-- slot is the place in the list. The last one is the player's, whom the view
-- follows.
function Room:add(object,slot)
  if not slot then
    slot=1
    while self.objects[slot] do slot=slot+1 end
    assert(slot<=OBJECTS,"too many people in a Frontier room")
  end
  local o=object
  o.fromX,o.fromY,o.frame,o.action=o.x,o.y,0,o.action or 0
  o.anim,o.kind,o.count={seq=0,frame=1,ticks=0},0,0
  if o.visible==nil then o.visible=true end
  dress(self,o)
  self.objects[slot]=o
  return o
end
function Room:find(id)
  for i=1,OBJECTS do
    local o=self.objects[i]
    if o and o.id==id then return o,i end
  end
end
function Room:remove(id)
  local _,slot=self:find(id)
  if slot then self.objects[slot]=nil end
end
function Room:show(id,on)
  local o=assert(self:find(id),"nobody to show in a Frontier room")
  o.visible=on and true or false
end

-- ------- steps from a script: pairs of a step and how often

local pauses={[0x20]=1,[0x21]=2,[0x22]=4,[0x23]=8,[0x24]=15,[0x25]=16,[0x26]=32}
local function step(code)
  local dir,group=code%4,floor(code/4)
  return ({[0]=0,2,6,7,10,11,8,9})[group],dir
end

-- steps is {code,count,code,count,...}. self.walking counts those who are not
-- there yet.
function Room:walk(id,steps)
  local o=assert(self:find(id),"nobody to walk in a Frontier room")
  assert(not o.task,"somebody in a Frontier room walks already")
  o.task={steps=steps,at=1,waited=0,times=0}
  self.walking=self.walking+1
end

local function follow(self,o)
  local t=o.task
  local code,count=t.steps[t.at],t.steps[t.at+1]
  if t.over then
    if o.action==0 then
      o.task=nil
      self.walking=self.walking-1
    end
    return
  end
  if not code then t.over=true return end
  if o.action~=0 then return end
  if pauses[code] then
    t.waited=t.waited+1
    if t.waited>=pauses[code] then t.waited,t.at=0,t.at+2 end
  elseif code==0x27 or code==0x28 then
    o.visible,t.at=code==0x27,t.at+2
  else
    o.next={step(code)}
    t.times=t.times+1
    if t.times>=count then t.times,t.at=0,t.at+2 end
  end
end

-- FrontierMapMovement_LookAround: to one side, to the other and back again.
function Room:look(id,dir,side,wait)
  local o=assert(self:find(id),"nobody to look around in a Frontier room")
  o.looks=dir and {dir=dir,side=side,wait=wait,state=0} or nil
end
local function lookAround(o)
  local l=o.looks
  if l.wait>0 then l.wait=l.wait-1 return end
  if l.state==0 then
    local first=l.dir<2 and 2 or 0
    if l.side==0 then l.turns={first,first+1,l.dir} else l.turns={first+1,first,l.dir} end
    l.state=1
  end
  local turn=l.turns[l.state]
  o.next={0,turn}
  if turn==l.dir then l.wait,l.state=45,1 else l.wait,l.state=30,l.state+1 end
end
-- Called after the scripts of the frame.
function Room:looks()
  for i=1,OBJECTS do
    local o=self.objects[i]
    if o and o.looks and not o.task then lookAround(o) end
  end
end

-- ------- loose pictures

-- Tiles, colors, cells and animations by kind (frontier_map_sprites.c).
local propFiles={[0]={33,60,35,34},{33,60,35,34},{24,58,26,25},{27,59,29,28}}
function Room:addProp(slot,kind,x,y,draw,active)
  self.props[slot]={kind=kind,x=x,y=y,draw=draw~=0 and draw~=false,active=active,
    anim={seq=0,frame=1,ticks=0}}
end
function Room:prop(slot) return assert(self.props[slot],"no such picture in a Frontier room") end
function Room:runProp(slot,seq)
  local prop=self:prop(slot)
  if prop.anim.seq~=seq then start(prop.anim,seq) end
  prop.active=true
end
function Room:propRuns(slot)
  local prop=self.props[slot]
  return prop and prop.active and not prop.anim.done
end

-- ------- effects

function Room:particles(slot,member)
  self.seed=(self.seed or 0)+1
  self.lights[slot]={list=Spl.new(self.cart,lights,member,Spl.random(self.seed*7919))}
end
function Room:emit(slot,resource)
  local light=assert(self.lights[slot],"no particles in a Frontier room")
  return light.list:emit(resource)
end
function Room:sparkling()
  for _,light in pairs(self.lights) do if #light.list.emitters>0 then return true end end
  return false
end

function Room:shakes(x,y,interval,count) self.shake={x=x,y=y,interval=interval,count=count,frame=0} end
local function quake(self)
  local s=self.shake
  s.frame=s.frame+1
  if s.frame<=s.interval then return end
  s.frame,s.count=0,s.count-1
  if s.count<0 then self.shake=nil return end
  s.x,s.y=-s.x,-s.y
end

-- A part of the screen without people, after a while.
function Room:windowLater(box,delay,on) self.windowTask={box=box,delay=delay,on=on} end
local function openWindow(self)
  local w=self.windowTask
  if w.delay>0 then w.delay=w.delay-1 return end
  self.window,self.windowTask=w.on and w.box or nil,nil
end

-- ------- the room

-- State that lasts while another screen is open is in objects, props and sets.
function Room.new(cart,id)
  local self=setmetatable({cart=cart,id=id,params=Room.params(cart,id),objects={},props={},sets={},
    walking=0,x=0,y=0,time=0,mons={},lights={},layers={[2]=true,[3]=true}},Room)
  self:enter()
  return self
end

-- FrontierMap_InitEffect: which layer covers which, and what blinks.
function Room:enter()
  local id=self.id
  self.rank={[2]=1,[3]=3}
  self.time,self.window,self.windowTask,self.shake=0,nil,nil,nil
  self.lights,self.mons,self.layers={},{},{[2]=true,[3]=true}
  self.lightRank=0
  if id==3 then self.rank[2],self.rank[3]=3,2
  elseif id==10 or id==16 then
    self.rank[2],self.lightRank=2,1
    self.layers[2]=false
  elseif id==12 then self.rank[2],self.lightRank=2,2 end
end

-- FrontierMap_SaveObjects, before another screen, and the way back.
function Room:back()
  for i=1,OBJECTS do
    local o=self.objects[i]
    if o then
      o.fromX,o.fromY,o.frame,o.action,o.next=o.x,o.y,0,0,nil
      o.anim,o.kind,o.count,o.shownAction={seq=0,frame=1,ticks=0},0,0,nil
      o.keptKind,o.drawn=nil,nil
      if o.task then o.task,self.walking=nil,self.walking-1 end
    end
  end
  self:enter()
end

function Room:update()
  self.time=self.time+1
  if self.windowTask then openWindow(self) end
  for i=1,OBJECTS do if self.objects[i] then advanceObject(self.objects[i]) end end
  for i=1,OBJECTS do
    local o=self.objects[i]
    if o and o.task then follow(self,o) end
  end
  for i=1,OBJECTS do
    local o=self.objects[i]
    if o and o.next then move(o,o.next[1],o.next[2]) o.next=nil end
  end
  if self.shake then quake(self) end
  local player=self.objects[PLAYER]
  if player then
    local x,y=self:pose(player)
    self.x,self.y=x-112,y-96
  end
  for i=1,OBJECTS do if self.objects[i] then pose(self,self.objects[i]) end end
  for slot=0,7 do
    local prop=self.props[slot]
    if prop and prop.active then
      advance(prop.anim,sequences(self.cart,props,propFiles[prop.kind][4]),1)
    end
  end
  for _,light in pairs(self.lights) do
    light.shown=light.list:list()
    light.list:update()
  end
end

-- ------- drawing

local function image(self,key,make)
  local images=store(self.cart).images
  images[key]=images[key] or make()
  return images[key]
end

-- Drawn by the palette of 256 colors. Only the lobby for two systems has more.
local function layer(self,number)
  local files=number==3 and self.params.bg3 or self.params.bg2
  local screen,char=files.screen,files.char
  -- FrontierMapBgAnim_TileTask: the stage's lamps take turns.
  if self.id==10 and number==3 and self.time>=13 and floor(self.time/13)%2==0 then
    screen,char=21,15
  end
  return image(self,"room/"..screen,function()
    return Art.screen(self.cart,rooms,char,screen,files.palette,{width=512,height=512})
  end)
end

function Room:camera()
  local s=self.shake
  return self.x+(s and s.x or 0),self.y+(s and s.y or 0)
end

local quad
local function background(self,g,number,x,y)
  local picture=layer(self,number)
  if number==2 and not self.params.follows then x,y=0,0 end
  local rows=self.rows -- {x,y} for every second line, see Transition.lua
  if not rows then return g.draw(picture,-x,-y) end
  local w,h=picture:getDimensions()
  quad=quad or g.newQuad(0,0,1,1,1,1)
  for i=1,96 do
    local line=(i-1)*2
    local sx,sy=x+rows[i][1],y+rows[i][2]
    if rows.mode==1 then sx,sy=(sx<0 and sx+256 or sx),abs(sy) sx=math.fmod(sx,256)
    else sx,sy=math.fmod(sx,256),math.fmod(sy,256) end
    sy=sy+line
    -- Nothing is outside the picture.
    local from=math.max(0,sx)
    local wide=math.min(w,sx+256)-from
    if wide>0 and sy>=0 and sy<h then
      quad:setViewport(from,sy,wide,2,w,h)
      g.draw(picture,quad,from-sx,line)
    end
  end
end

local function person(self,g,o,x,y)
  local cell=shown(o.anim,sequences(self.cart,people,o.anims))
  local draw=image(self,("person/%d/%d/%d"):format(o.char,o.cells,cell),function()
    return Art.cell(self.cart,people,o.char*2+14,o.cells,cell,o.char*2+13,0,4)
  end)
  local shadow=image(self,"shadow",function()
    return Art.cell(self.cart,people,2,0,0,character(self.cart,0)*2+13,0,4)
  end)
  shadow(x+8,y+14)
  draw(x,y)
end

local function prop(self,g,p,x,y)
  local files=propFiles[p.kind]
  local cell=shown(p.anim,sequences(self.cart,props,files[4]))
  local draw=image(self,("prop/%d/%d"):format(files[1],cell),function()
    return Art.cell(self.cart,props,files[1],files[3],cell,files[2],0,4)
  end)
  if p.glass then g.setBlendMode("add") end
  if p.flip then g.push() g.translate(x,y) g.scale(-1,1) draw(0,0) g.pop() else draw(x,y) end
  if p.glass then g.setBlendMode("alpha") end
end

local transform
local function sparks(self,g,light)
  local list=light.shown
  if not list then return end
  transform=transform or love.math.newTransform()
  local banks=store(self.cart)
  banks.lights=banks.lights or {}
  banks.lights[list.id]=banks.lights[list.id] or Particles.decode(self.cart:member(lights,list.id))
  local set=banks.lights[list.id]
  for i=1,#list,14 do
    local tex=Particles.texture(g,set,list[i])
    if tex and list[i+9]>0 then
      local s,t=list[i+7],list[i+8]
      local w,h=tex.width*abs(s),tex.height*abs(t)
      tex.frontier=tex.frontier or g.newQuad(0,0,w,h,tex.width,tex.height)
      tex.frontier:setViewport(0,0,w,h)
      local ax,ay,bx,by=list[i+3],list[i+4],list[i+5],list[i+6]
      local x,y=list[i+1]-ax+bx,list[i+2]-ay+by
      if s<0 then x,y,ax,ay=x+2*ax,y+2*ay,-ax,-ay end
      if t<0 then x,y,bx,by=x-2*bx,y-2*by,-bx,-by end
      transform:setMatrix(2*ax/w,-2*bx/h,0,x, 2*ay/w,-2*by/h,0,y, 0,0,1,0, 0,0,0,1)
      g.setColor(list[i+10]/31,list[i+11]/31,list[i+12]/31,list[i+9]/31)
      g.draw(tex.image,tex.frontier,transform)
    end
  end
  g.setColor(1,1,1)
end

-- A picture of the party's: mon is its record, in slot 0 to 3.
function Room:addMon(slot,mon,x,y,rank,blend,color)
  self.mons[slot]={mon=mon,x=x,y=y,rank=rank or 0,blend=blend,color=color}
end
local function mon(self,g,m,x,y)
  local record=m.mon
  local pose=1
  if (m.blend or 0)>0 then pose={frame=1,fade=m.blend,color=m.color or 0} end
  g.draw(Portrait.get(self.cart,Portrait.of(record),false,pose,record.gender==1,record.shiny),x-40,y-40)
end

-- Draws only what falls into a part of the screen.
function Room.clip(g,x,y,w,h,draw,...)
  if w<=0 or h<=0 then return end
  local a,b,c,d=g.getScissor()
  local left,top=g.transformPoint(x,y)
  local right,bottom=g.transformPoint(x+w,y+h)
  g.intersectScissor(left,top,right-left,bottom-top)
  draw(...)
  if a then g.setScissor(a,b,c,d) else g.setScissor() end
end

local function inhabitants(self,g,rank,x,y)
  if rank==2 then
    local order={}
    for i=1,OBJECTS do
      local o=self.objects[i]
      if o and o.visible then
        local px,py=self:pose(o)
        order[#order+1]={o=o,x=px,y=py,i=i}
      end
    end
    table.sort(order,function(a,b) if a.y~=b.y then return a.y<b.y end return a.i>b.i end)
    for _,each in ipairs(order) do
      local light=1-math.max(self.darkMen or 0,each.o.dark or 0)/16
      g.setColor(light,light,light)
      person(self,g,each.o,each.x-x,each.y-y)
    end
    local light=1-(self.darkMen or 0)/16
    g.setColor(light,light,light)
  elseif rank==1 then
    for slot=7,0,-1 do
      local p=self.props[slot]
      if p and p.draw then prop(self,g,p,p.x-x,p.y-y) end
    end
  end
  for slot=3,0,-1 do
    local m=self.mons[slot]
    if m and m.rank==rank then mon(self,g,m,m.x-x,m.y-y) end
  end
end

-- over(rank) draws what else belongs on a level, nearer than the people of
-- it. The text is on level 0. self.dim blackens the walls and the floor and
-- self.darkMen the people, as the introduction of a Frontier Brain does. The
-- Arcade darkens one at a time with o.dark.
function Room:draw(g,over)
  local x,y=self:camera()
  local wall=1-(self.dim or 0)/16
  local folk=1-(self.darkMen or 0)/16
  for rank=3,0,-1 do
    g.setColor(wall,wall,wall)
    if self.rank[3]==rank and self.layers[3] then background(self,g,3,x,y) end
    if self.params.bg2 and self.rank[2]==rank and self.layers[2] then background(self,g,2,x,y) end
    g.setColor(1,1,1)
    if over then over(rank,"text") end
    if self.lightRank==rank then
      for slot=0,3 do if self.lights[slot] then sparks(self,g,self.lights[slot]) end end
    end
    g.setColor(folk,folk,folk)
    local box=self.window
    if box and rank<3 and rank>0 then
      -- Everything but the box: above, below, and at both sides.
      Room.clip(g,0,0,256,box[2],inhabitants,self,g,rank,x,y)
      Room.clip(g,0,box[4],256,192-box[4],inhabitants,self,g,rank,x,y)
      Room.clip(g,0,box[2],box[1],box[4]-box[2],inhabitants,self,g,rank,x,y)
      Room.clip(g,box[3],box[2],256-box[3],box[4]-box[2],inhabitants,self,g,rank,x,y)
    else inhabitants(self,g,rank,x,y) end
    if over then over(rank,"pictures") end
  end
  g.setColor(1,1,1)
end

-- The lower screen has the same picture in every room.
function Room.lower(cart,g)
  local known=store(cart).images
  known.lower=known.lower or Art.screen(cart,rooms,129,130,190,{opaque=true})
  g.setColor(1,1,1)
  g.draw(known.lower,0,0)
end

return Room
