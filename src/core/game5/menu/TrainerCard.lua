-- The Trainer Card, overlay 111. Art a/0/4/0, text bank 187.
local Animation=require("src.import.gen5.Animation")
local Art=require("src.core.game4.UiArt")
local CardData=require("src.core.game5.CardData")
local Graphics=require("src.import.gen5.Graphics")
local Phrases=require("src.core.game5.script.Phrases")
local Ready=require("src.core.game5.menu.Ready")
local Services=require("src.core.game5.menu.Services")
local Card={quiet=true}
local path,common,bank="a/0/4/0","a/0/8/3",187
local floor,max,min,abs=math.floor,math.max,math.min,math.abs
local MOVE,CHOOSE,BACK,CLOSE,SLIDE,MARK,ZOOM,SHRINK,FLIP,PEN,ERASER=
  0x548,0x54c,0x551,0x556,0x645,0x646,0x648,0x649,0x65a,0x65c,0x7cf
local wide,tall=192,64

-- 0x021c43c4, by rank for White and Black.
local palettes={white={15,16,17,18,19,20,11},black={5,6,7,8,9,10,11}}
-- 0x021c4524, 0x021c4530 and 0x021c4754
local faces={white={tiles=32,front=42,back=39,moving=38},black={tiles=28,front=41,back=36,moving=37}}

local function frames(g,since) return floor((g.time-since)*60+1e-6) end

local function load(g)
  local a={cells={},canvas=love.graphics.newCanvas(256,192,{dpiscale=1})}
  a.canvas:setFilter("nearest","nearest")
  local face=faces[g.version] or faces.black
  local pal=palettes[g.version] or palettes.black
  a.palette=pal[CardData.rank(g)+1]
  a.ground=Art.screen(g.cart,path,30,40,a.palette,{opaque=true})
  a.front=Art.screen(g.cart,path,face.tiles,face.front,a.palette)
  a.back=Art.screen(g.cart,path,face.tiles,face.back,a.palette)
  a.moving=Art.screen(g.cart,path,face.tiles,face.moving,a.palette)
  a.portrait=Art.screen(g.cart,path,31,g.player.gender=="girl" and 44 or 43,a.palette)
  a.footer=Art.screen(g.cart,common,28,29,27)
  a.own=assert(Animation.nanr(Art.member(g.cart,path,48)))
  a.shared=assert(Animation.nanr(Art.member(g.cart,common,24)))
  local colors=Graphics.nclr(Art.member(g.cart,path,a.palette)).colors
  local function look(ink,shadow)
    local function rgb(i) local c=colors[i+1] return {c.r/255,c.g/255,c.b/255} end
    return {color=rgb(ink),shadow=rgb(shadow)}
  end
  a.ink,a.drag=look(1,2),look(4,3)
  a.pen=colors[8]
  a.sheet=love.image.newImageData(wide,tall)
  a.image=love.graphics.newImage(a.sheet)
  a.image:setFilter("nearest","nearest")
  a.halves={love.graphics.newQuad(0,0,96,tall,wide,tall),love.graphics.newQuad(96,0,96,tall,wide,tall)}
  return a
end

local function art(g)
  local s=g.service
  s.art=s.art or load(g)
  return s.art
end

function Card.release(s)
  local a=s.art
  if not a then return end
  for _,key in ipairs({"canvas","ground","front","back","moving","portrait","footer","image","sheet"}) do a[key]:release() end
  s.art=nil
end

-- A sequence of the card's own buttons or of the shared ones, a/0/8/3.
local function button(g,a,own,sequence,x,y,age)
  local key=(own and "o" or "s")..Animation.frame(own and a.own or a.shared,sequence,age or 0).cell_id
  a.cells[key]=a.cells[key] or (own and Art.cell(g.cart,path,29,46,tonumber(key:sub(2)),12)
    or Art.cell(g.cart,common,20,21,tonumber(key:sub(2)),19))
  a.cells[key](x,y)
end

local function put(g,look,text,x,y,align)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,align=align,spacing=16})
  love.graphics.setColor(1,1,1)
end

local function message(g)
  return Phrases.text(g.text,Phrases.saved(g.player,0))
end

function Card.class(p)
  local c=CardData.read(p)
  return c.class and CardData.classes[(p.gender=="girl" and 8 or 0)+c.class] or 0
end

local function front(g,a)
  local p,lg=g.player,love.graphics
  lg.draw(a.front)
  lg.draw(a.portrait)
  local function row(id,value,y,right)
    put(g,a.ink,g.text:get(bank,id),24,y)
    if value then put(g,a.ink,value,right or 152,y,"right") end
  end
  row(0,p.name,32)
  row(1,g.text:get(191,Card.class(p)),48)
  row(2,g.text:get(bank,31+(CardData.read(p).nature or 0)),64)
  if p.stage>=4 then row(3,tostring(CardData.seen(p)),80) end
  row(4,g.text:get(bank,57):gsub("{0206:0}",("%7d"):format(p.money)),104,232)
  put(g,a.ink,message(g),24,120)
end

-- 0x021c63b8. The date and time fill in bank 187 lines 58 and 59.
local function stamp(g,id,date)
  local at={["0201:1"]=date.month,["0201:2"]=date.day,["0203:0"]=date.year,["0201:3"]=date.hour,
    ["0201:4"]=date.min and ("%02d"):format(date.min)}
  return (g.text:get(bank,id):gsub("{(%x+:%d)}",function(key) return tostring(at[key]) end))
end

function Card.rows(g)
  local p=g.player
  local c,r=CardData.read(p),CardData.records(p)
  local minutes=floor(p.playtime/60)
  local debut=CardData.debut(p)
  local function blank() return g.text:get(bank,24) end
  local rows={
    {5,("%05d"):format(p.trainerId or 0),112},
    {6,time={min(999,floor(minutes/60)),minutes%60}},
    {7},{nil,c.began and stamp(g,58,c.began) or blank(),232},
    {8},{nil,debut and stamp(g,debut.hour and 59 or 58,debut) or blank(),232},
    {9,r.linked},{10,r.battles},{11,r.wins},{12,r.losses},{13,r.trades},{14,r.wild},{15,r.trainers},
  }
  if p.cgear then
    rows[#rows+1]={17,r.feelings}
    rows[#rows+1]={16,p.services and p.services.passed or 0}
  end
  if r.shows>0 then rows[#rows+1]={19,r.shows} end
  if r.transfer>0 then rows[#rows+1]={20,r.transfer} end
  if r.tested then rows[#rows+1]={21,r.score} end
  return rows
end

local function back(g,a)
  local s,lg=g.service,love.graphics
  local moving=CardData.read(g.player).moving
  lg.draw(moving and a.moving or a.back)
  local look=s.sliding and s.slid and a.drag or a.ink
  lg.setScissor(16,16,224,64)
  for i,row in ipairs(s.rows) do
    local y=16*i+s.scroll
    if y>0 and y<80 then
      if row[1] then put(g,look,g.text:get(bank,row[1]),16,y) end
      if row.time then
        put(g,look,("%02d"):format(row.time[2]),232,y,"right")
        put(g,look,tostring(row.time[1]),213,y,"right")
        if floor(g.time*2)%2==0 then put(g,look,g.text:get(bank,23),214,y) end
      elseif row[2] then put(g,look,tostring(row[2]),row[3] or 224,y,"right") end
    end
  end
  lg.setScissor()
  if s.fresh~=true then
    a.sheet:mapPixel(function(x,y)
      if s.ink[y*wide+x] then return a.pen.r/255,a.pen.g/255,a.pen.b/255,1 end
      return 0,0,0,0
    end)
    a.image:replacePixels(a.sheet)
    s.fresh=true
  end
  -- 0x021c5aec swaps the halves of a moving picture.
  if moving then lg.draw(a.image,a.halves[1+floor(frames(g,s.since)/21)%2],80,88)
  else lg.draw(a.image,32,88) end
end

-- 0x021c4b9c: sixteen steps to the edge, three to swap and sixteen back.
local function flip(g)
  local s=g.service
  if not s.flip then return 1 end
  local t=frames(g,s.flip)
  if t<=16 then return math.cos(math.pi/32*max(0,t)) end
  return math.cos(math.pi/32*max(0,16-max(0,t-19)))
end

local function ground(g,a)
  local at=floor(frames(g,g.service.since)/2)%8
  for y=0,1 do for x=0,1 do love.graphics.draw(a.ground,at-256+256*x,at-192+192*y) end end
end

function Card.upper(g)
  love.graphics.setColor(1,1,1)
  ground(g,art(g))
end

local function footer(g,a)
  local s=g.service
  local moving=CardData.read(g.player).moving
  local behind=s.page=="back"
  love.graphics.draw(a.footer)
  if s.zoomed or s.zoom then
    button(g,a,true,20,36,168)
    button(g,a,true,s.eraser and 6 or 8,68,168)
    button(g,a,false,14,204,168)
    button(g,a,false,15,228,168)
  else
    if behind then
      button(g,a,true,moving and 12 or 10,4,168)
      if not moving then
        button(g,a,true,18,36,168)
        button(g,a,true,s.eraser and 6 or 8,68,168)
      end
    else button(g,a,true,16,4,168) end
    button(g,a,true,s.flip and frames(g,s.flip)<8 and 23 or 22,100,168)
    button(g,a,false,0,204,168)
    button(g,a,false,1,228,168)
  end
  Ready.box(g,behind and Ready.reverse or Ready.card,180,172)
end

function Card.draw(g)
  local lg,s=love.graphics,g.service
  local a=art(g)
  lg.setColor(1,1,1)
  ground(g,a)
  lg.push("all")
  lg.reset()
  lg.setCanvas(a.canvas)
  lg.clear(0,0,0,0)
  if s.page=="back" then back(g,a) else front(g,a) end
  lg.pop()
  lg.push()
  local grow=s.grow or 1
  if grow>1 then
    lg.translate(s.focus,152)
    lg.scale(grow,grow)
    lg.translate(-s.focus,-152)
  else
    lg.translate(128,0)
    lg.scale(flip(g),1)
    lg.translate(-128,0)
  end
  -- The card has its own colors behind clear ones.
  lg.setBlendMode("alpha","premultiplied")
  lg.draw(a.canvas)
  lg.setBlendMode("alpha")
  lg.pop()
  if s.zoomed then
    lg.setColor(0,0,0,0.5)
    lg.rectangle("fill",s.half==0 and 224 or 0,0,32,168)
    lg.setColor(1,1,1)
  end
  footer(g,a)
end

local function sound(g,id) g.audio:effect(id) end

local function busy(s) return s.flip or s.zoom end

local function leave(g,result,id)
  local s=g.service
  if s.drawn then CardData.sign(g.player,s.ink) end
  s.drawn=nil
  if id then sound(g,id) end
  return g:resume(result)
end

local function turn(g)
  g.service.flip,g.service.swapped=g.time,nil
  sound(g,FLIP)
end

local function zoom(g)
  local s=g.service
  s.stroke=nil
  s.zoom={way=s.zoomed and "out" or "in",at=g.time}
  s.focus=s.half==0 and 32 or 224
  sound(g,s.zoomed and SHRINK or ZOOM)
end

local function mark(g)
  sound(g,MARK)
  Ready.toggle(g.player,g.service.page=="back" and Ready.reverse or Ready.card)
end

function Card.press(g,key)
  local s=g.service
  if busy(s) then return end
  if key=="y" then return mark(g) end
  if s.zoomed then return end
  if key=="b" then return leave(g,"back",BACK) end
  if key=="x" or key=="start" then return leave(g,"close",CLOSE) end
  if key=="left" or key=="right" then return turn(g) end
  if key=="a" and s.page=="front" then return leave(g,"badges",CHOOSE) end
end

-- 0x021c5bcc and 0x021c5f64: where the pen's 4x4 shape goes.
local function spot(s,x,y)
  if s.zoomed then
    if x<32 or x>=224 or y<24 or y>=152 then return end
    x,y=floor((x-32+wide*s.half)/2)+32,floor((y-24)/2)+88
    return x-34,y-90
  end
  if x<32 or x>=225 or y<88 or y>=152 then return end
  return x-36,y-90
end

local shape={{1,0},{2,0},{0,1},{1,1},{2,1},{3,1},{0,2},{1,2},{2,2},{3,2},{1,3},{2,3}}
local small={{1,1},{2,1},{1,2},{2,2}}

local function dab(s,x,y)
  for _,d in ipairs(s.zoomed and small or shape) do
    local px,py=x+d[1],y+d[2]
    if px>=0 and py>=0 and px<wide and py<tall and (not s.zoomed or floor(px/96)==s.half) then
      s.ink[py*wide+px]=not s.eraser or nil
    end
  end
end

-- 0x021c5db8 joins two touches along the longer side.
local function stroke(g,x,y)
  local s=g.service
  local px,py=spot(s,floor(x),floor(y))
  if not px then s.stroke=nil return end
  local from=s.stroke
  s.stroke={px,py}
  s.drawn,s.fresh=true,nil
  if not from then return dab(s,px,py) end
  local across=abs(px-from[1])>abs(py-from[2])
  local i=across and 1 or 2
  local to=s.stroke
  if to[i]<from[i] then from,to=to,from end
  local steps,rise=to[i]-from[i],to[3-i]-from[3-i]
  local way,error,at=rise>0 and 1 or -1,floor(steps/2),from[3-i]
  rise=abs(rise)
  for n=0,steps do
    if n>0 then
      error=error-rise
      if error<0 then error,at=error+steps,at+way end
    end
    if across then dab(s,from[1]+n,at) else dab(s,at,from[2]+n) end
  end
  if steps>=5 and g.time>=(s.scratch or 0) then
    sound(g,s.eraser and ERASER or PEN)
    s.scratch=g.time+6/60
  end
end

local function drawable(g)
  return g.service.page=="back" and not CardData.read(g.player).moving
end

function Card.tap(g,x,y)
  local s,p=g.service,g.player
  if busy(s) then return end
  if y>=168 then
    if x>=180 and x<204 then return mark(g) end
    if drawable(g) then
      if x>=36 and x<60 then return zoom(g) end
      if x>=68 and x<92 then
        s.eraser=not s.eraser or nil
        return sound(g,MOVE)
      end
    end
    if s.zoomed then return end
    if x>=228 and x<252 then return Card.press(g,"b") end
    if x>=204 and x<228 then return Card.press(g,"x") end
    if x>=100 and x<164 then return turn(g) end
    if x>=4 and x<28 then
      if s.page=="front" then return Card.press(g,"a") end
      local c=CardData.state(p)
      c.moving=not c.moving or nil
      s.since,s.stroke=g.time,nil
      sound(g,MOVE)
    end
    return
  end
  if s.page=="front" then
    if x>=16 and x<239 and y>=120 and y<151 then return leave(g,"words",MOVE) end
    if x<24 or x>=160 then return end
    local c=CardData.state(p)
    if y>=48 and y<64 then c.class=(c.class or 8)%8+1
    elseif y>=64 and y<80 then c.nature=((c.nature or 0)+1)%25
    else return end
    return sound(g,MOVE)
  end
  if s.zoomed and (x>=231 and s.half==0 or x<24 and s.half==1) then
    s.zoom={way="across",at=g.time}
    return sound(g,MOVE)
  end
  if not s.zoomed and y>=16 and y<80 and x>=16 and x<240 then
    s.sliding,s.slid={y=y,scroll=s.scroll},nil
    return
  end
  if drawable(g) then
    s.pen,s.stroke=true,nil
    -- 0x021c5bcc remembers the half that was touched last.
    if not s.zoomed and spot(s,x,y) then s.half=x>=128 and 1 or 0 end
    stroke(g,x,y)
  end
end

function Card.drag(g,x,y)
  local s=g.service
  if busy(s) then return end
  if s.sliding then
    if y<16 or y>=80 or x<16 or x>=240 then return end
    local to=floor(max(-16*(#s.rows-4),min(0,s.sliding.scroll+y-s.sliding.y)))
    if to~=s.scroll then
      s.scroll,s.slid=to,true
      sound(g,SLIDE)
    end
  elseif s.pen then
    if not s.zoomed and spot(s,x,y) then s.half=x>=128 and 1 or 0 end
    stroke(g,x,y)
  end
end

function Card.lift(g)
  local s=g.service
  s.sliding,s.slid,s.pen,s.stroke=nil,nil,nil,nil
end

-- 0x021c4e0c
local function scale(g,s)
  local z=s.zoom
  local t=frames(g,z.at)
  if z.way=="across" then
    s.focus=s.half==0 and min(224,32+8*t) or max(32,224-8*t)
    if t>=24 then s.half,s.zoom=1-s.half,nil end
  elseif z.way=="in" then
    s.grow=min(2,1+t/16)
    if t>=16 then s.zoomed,s.zoom=true,nil end
  else
    s.zoomed=nil
    s.grow=max(1,2-t/16)
    if t>=16 then s.grow,s.zoom=nil,nil end
  end
end

function Card.update(g)
  local s=g.service
  if s.flip then
    local t=frames(g,s.flip)
    if t>16 and not s.swapped then
      s.page,s.swapped=s.page=="front" and "back" or "front",true
    end
    if t>=35 then s.flip=nil end
  end
  if s.zoom then scale(g,s) end
end

-- Overlay 10 0x0216f174. The Badges come first until the Hall of Fame.
function Card.open(g,page)
  local p=g.player
  page=page or CardData.debut(p) and "front" or "badges"
  while true do
    local result
    if page=="badges" then result=require("src.core.game5.menu.BadgeCase").open(g)
    else
      result=Services.open(g,Card,{page=page,since=g.time,scroll=0,half=0,rows=Card.rows(g),
        ink=CardData.ink(CardData.read(p))})
    end
    if result=="words" then
      local words=require("src.core.game5.menu.Words").run(g,"sentence",{kind=0,id=0,Phrases.blank,Phrases.blank})
      if words then Phrases.save(p,0,words) end
      page="front"
    elseif result=="badges" then page="badges"
    elseif result=="card" then page="front"
    else return result end
  end
end

return Card
