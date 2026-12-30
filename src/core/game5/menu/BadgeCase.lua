-- The Badge case, overlay 111 0x021c6fc4. Art a/0/4/0, text bank 187.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local CardData=require("src.core.game5.CardData")
local Joints=require("src.core.game4.title.Joints")
local Model=require("src.core.game4.title.Model")
local Ready=require("src.core.game5.menu.Ready")
local Scene3D=require("src.core.game5.field.Scene3D")
local Services=require("src.core.game5.menu.Services")
local Case={quiet=true}
local path,common,bank="a/0/4/0","a/0/8/3",187
local floor,max,min,abs=math.floor,math.max,math.min,math.abs
local CARD,BACK,CLOSE,MARK,LEADER,BADGE,RUB,SHINE=0x54c,0x551,0x556,0x646,0x65e,0x65f,0x660,0x661
local turn,stop,near=0x100000,0x20000,10000
local ink={color={90/255,82/255,82/255},shadow={165/255,165/255,173/255}}

-- 0x021c8894
local leaders={61,64,67,70,73,76,79,82}
local versions={black={model=50,joints=52,leader=82},white={model=49,joints=51,leader=85}}

-- 0x021c898c: top, bottom, left, right.
local faces={{33,87,95,159},{23,71,40,88},{16,23,32,80},{11,23,80,103},{12,31,112,143},{13,22,152,176},
  {14,23,176,223},{15,71,168,215}}

local function level(shine) return min(5,floor(shine/96)) end

local function load(g)
  local cart=g.cart
  local v=versions[g.version] or versions.black
  local a={cells={},
    grid=Art.screen(cart,path,25,34,0,{opaque=true}),
    slate=Art.screen(cart,path,25,33,0),
    above=Art.screen(cart,path,25,34,1,{opaque=true}),
    logo=Art.screen(cart,path,26,35,1),
    footer=Art.screen(cart,common,28,29,27),
    own=assert(Animation.nanr(Art.member(cart,path,47)))}
  local model,joints=Model.new(Art.member(cart,path,v.model)),Joints.new(Art.member(cart,path,v.joints))
  -- 0x021c8810, 0x021c8938, 0x021c8944 and 0x021c8950
  local rise,far=(5734+6103)/4096,22487/4096
  local length=math.sqrt(rise*rise+far*far)
  model:face(rise/length,far/length)
  a.scene={objects={{model=model,meshes={},joints=joints}},painted=true,frames=joints.frames,
    eye={0,5734/4096,far},back={0,rise/length,far/length},up={0,far/length,-rise/length},
    focal=96/math.tan(227*2*math.pi/4096)}
  return a
end

local function art(g)
  local s=g.service
  s.art=s.art or load(g)
  return s.art
end

function Case.release(s)
  local a=s.art
  if not a then return end
  for _,key in ipairs({"grid","slate","above","logo","footer"}) do a[key]:release() end
  Scene3D.release(a.scene)
  s.art=nil
end

local function button(g,a,sequence,x,y,age)
  local id=Animation.frame(a.own,sequence,age or 0).cell_id
  a.cells[id]=a.cells[id] or Art.cell(g.cart,path,27,45,id,2)
  a.cells[id](x,y)
end

local function shared(g,a,id,x,y)
  local key="s"..id
  a.cells[key]=a.cells[key] or Art.cell(g.cart,common,20,21,id,19)
  a.cells[key](x,y)
end

local function received(g,id)
  local date=CardData.read(g.player).dates
  date=date and date[id]
  local at={["0201:1"]=date and date.month,["0201:2"]=date and date.day,["0203:0"]=date and date.year}
  return (g.text:get(bank,85+3*id):gsub("{(%x+:%d)}",function(key) return tostring(at[key] or "--") end))
end

function Case.lines(g,text)
  local id=text.id
  if text.badge then return {received(g,id),g.text:get(bank,86+3*id),g.text:get(bank,87+3*id)} end
  local base=id==8 and (versions[g.version] or versions.black).leader or leaders[id]
  return {g.text:get(bank,base),g.text:get(bank,base+1),g.player.badges[id] and g.text:get(bank,base+2) or nil}
end

local function words(g,y)
  local text=g.service.text
  require("src.core.game5.View").frame(g,8,y-8,240,g.dualScreen and 112 or 96)
  for i,line in ipairs(Case.lines(g,text)) do
    g.font:draw(line,16,y+32*(i-1),{color=ink.color,shadow=ink.shadow,spacing=16})
  end
  love.graphics.setColor(1,1,1)
end

local function ground(g,image)
  local at=floor(g.service.tick%256/2)%8
  for y=0,1 do for x=0,1 do love.graphics.draw(image,at-256*x,at-192*y) end end
end

function Case.upper(g)
  local a=art(g)
  love.graphics.setColor(1,1,1)
  ground(g,a.above)
  love.graphics.setBlendMode("add")
  love.graphics.setColor(1,1,1,7/16)
  love.graphics.draw(a.logo,0,0)
  love.graphics.setBlendMode("alpha")
  love.graphics.setColor(1,1,1)
  if g.service.text then words(g,80) end
end

function Case.draw(g)
  local s,a,lg=g.service,art(g),love.graphics
  lg.setColor(1,1,1)
  ground(g,a.grid)
  lg.clear(false,false,true)
  lg.push()
  lg.translate(0.5,0.5)
  assert(Scene3D.draw(a.scene,1,s.at/4096))
  lg.pop()
  lg.setColor(1,1,1)
  lg.draw(a.slate)
  lg.draw(a.footer)
  for id=1,8 do
    if g.player.badges[id] then
      local x,shine=32*id-16,level(s.shine[id])
      local look=min(2,shine)
      local key=id.."/"..look
      a.cells[key]=a.cells[key] or Art.cell(g.cart,path,27,45,id-1,4-look)
      a.cells[key](x,128)
      if shine>=3 then button(g,a,9,x,112,s.tick) end
      if shine>=4 then button(g,a,10,x+16,136,s.tick) end
      if shine>=5 then button(g,a,8,x+8,152,s.tick) end
    end
  end
  button(g,a,11,8,168)
  shared(g,a,0,192,168)
  shared(g,a,1,224,168)
  Ready.box(g,Ready.badges,160,172)
  if s.text and not g.dualScreen then words(g,8) end
end

local function leave(g,result,id)
  CardData.polished(g.player,g.service.shine)
  g.audio:effect(id)
  return g:resume(result)
end

function Case.press(g,key)
  if key=="a" then return leave(g,"card",CARD) end
  if key=="b" then return leave(g,"back",BACK) end
  if key=="x" or key=="start" then return leave(g,"close",CLOSE) end
  if key=="y" then
    g.audio:effect(MARK)
    return Ready.toggle(g.player,Ready.badges)
  end
end

local function under(x,y)
  if y>=88 and y<168 and x>=0 and x<256 then return floor(x/32)+1 end
end

function Case.tap(g,x,y)
  local s=g.service
  if y>=168 then
    if x>=8 and x<40 then return Case.press(g,"a") end
    if x>=160 and x<191 then return Case.press(g,"y") end
    if x>=192 and x<224 then return Case.press(g,"x") end
    if x>=224 then return Case.press(g,"b") end
    return
  end
  if s.text and not g.dualScreen and y<88 then s.text=nil return end
  s.touch={x=floor(x),y=floor(y)}
  local id=under(x,y)
  if id then
    if not g.player.badges[id] then return end
    g.audio:effect(BADGE)
    s.text={badge=true,id=id}
    s.aim,s.speed=(id-1)*stop,40000
    return
  end
  if s.speed~=0 then return end
  for i,zone in ipairs(faces) do
    if y>=zone[1] and y<=zone[2] and x>=zone[3] and x<=zone[4] then
      g.audio:effect(LEADER)
      s.text={id=(i-1+floor(s.at/stop+0.5))%8+1}
      return
    end
  end
end

function Case.drag(g,x,y) g.service.touch={x=floor(x),y=floor(y)} end
function Case.lift(g) g.service.touch=nil end

-- 0x021c842c
local function rub(g,s)
  local now,was=s.touch,s.last
  local id=now and was and under(now.x,now.y)
  if id and g.player.badges[id] then
    local dx,dy=abs(now.x-was.x),abs(now.y-was.y)
    if dx<=40 and dy<=40 and (dx>=3 or dy>=3) then
      if s.quietFor>0 then s.quietFor=s.quietFor-1
      else
        g.audio:effect(s.shine[id]<0x211 and RUB or SHINE)
        s.quietFor=5
      end
      s.shine[id]=min(CardData.most,s.shine[id]+1)
    end
  end
  s.last=now
end

-- 0x021c7cd0
local function spin(s)
  local t=s.touch
  local x=t and t.y>=32 and t.y<=87 and t.x>=40 and t.x<=216 and t.x
  if x then
    if not s.held then s.held={x=x,at=s.at} else s.at=(s.held.at+(x-s.held.x)*0x400)%turn end
    s.before,s.latest=s.latest,x
    return
  end
  if s.held then
    if s.before then s.speed=(s.latest-s.before)*0x800 end
    s.speed=max(-40000,min(40000,s.speed))
    s.held,s.before,s.latest=nil,nil,nil
    return
  end
  s.at=(s.at+s.speed)%turn
  if s.aim then
    if abs(s.at-s.aim)<50000 then s.at,s.speed,s.aim=s.aim,0,nil end
    return
  end
  if s.speed>0x1000 then s.speed=s.speed-400
  elseif s.speed<-0x1000 then s.speed=s.speed+400
  elseif s.speed==0 then s.speed=0x1000 end
  for i=0,7 do
    if abs(s.at-i*stop)<near and abs(s.speed)<near then s.at,s.speed=i*stop,0 end
  end
end

function Case.update(g,dt)
  local s=g.service
  s.wait=s.wait+dt*60
  while s.wait>=1-1e-6 do
    s.wait=max(0,s.wait-1)
    s.tick=(s.tick+1)%7680
    spin(s)
    rub(g,s)
  end
end

function Case.open(g)
  return Services.open(g,Case,{at=0,speed=0,tick=0,wait=0,quietFor=0,shine=CardData.fade(g.player)})
end

return Case
