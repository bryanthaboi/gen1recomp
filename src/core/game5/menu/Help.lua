-- The PC's Help System, overlay 225. Archives a/2/2/3 and a/2/3/1, text
-- banks 61 and 62.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Buttons=require("src.core.game5.menu.Buttons")
local Services=require("src.core.game5.menu.Services")
local bit=require("bit")
local Help={}
local path,pictures,common="a/2/2/3","a/2/3/1","a/0/8/3"
local floor,min,max=math.floor,math.min,math.max
-- 0x021b9cdc
local plain=72
local white={color={1,1,1},shadow={17/31,17/31,17/31}}
local ink={color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}
local dim={color={15/31,15/31,15/31},shadow={8/31,8/31,10/31}}

local function table16(cart,rows,offsets)
  local index,data=Binary.reader(cart:member(path,offsets)),Binary.reader(cart:member(path,rows))
  local out={}
  for i=0,index.u16(0)-1 do out[i+1]=index.u16(2+2*i) end
  return out,data.u16
end

-- 0x021b9bc8 to 0x021b9c40 read the topics and the categories.
local function contents(cart)
  local topics,groups={},{}
  local at,u16=table16(cart,11,12)
  for i,first in ipairs(at) do
    local topic={title=u16(first+6),needs=u16(first+8),mark=u16(first+10),pages={}}
    for page=1,u16(first+12) do
      topic.pages[page]={text=u16(first+10+4*page),picture=u16(first+12+4*page)}
    end
    topics[i]=topic
  end
  at,u16=table16(cart,9,10)
  for i,first in ipairs(at) do
    local group={title=u16(first+2),topics={}}
    for k=1,u16(first+4) do group.topics[k]=topics[u16(first+4+2*k)+1] end
    groups[i]=group
  end
  return topics,groups
end

-- 0x021b9c58
local function open(g,topic)
  if topic.needs==1 then return g.player.nationalDex==true end
  if topic.needs==2 then return (g.player.flags or {})[0x960]==true end
  return topic.needs==0
end

local function filter(g,topics)
  local out={}
  for _,topic in ipairs(topics) do if open(g,topic) then out[#out+1]=topic end end
  return out
end

local function read(g,topic)
  for _,mark in ipairs(g.player.help or {}) do if mark==topic.mark then return true end end
  return false
end

function Help.valid(marks)
  if marks==nil then return true end
  if type(marks)~="table" or #marks==0 then return false end
  local seen,count={},0
  for i,mark in pairs(marks) do
    count=count+1
    if type(i)~="number" or i%1~=0 or i<1 or i>#marks or type(mark)~="number" or mark%1~=0
      or mark<0 or mark>255 or seen[mark] then return false end
    seen[mark]=true
  end
  return count==#marks
end

local function show(s,kind,rows,at)
  s.kind,s.rows,s.at,s.top=kind,rows,at and at.at or 1,at and at.top or 1
end

local function last(s) return max(1,#s.rows-5) end

local function start(s)
  show(s,"front",{{title=0},{title=1}},s.frontAt)
end

local function groups(g,s)
  local list={}
  for _,group in ipairs(s.groups) do if #filter(g,group.topics)>0 then list[#list+1]=group end end
  show(s,"groups",list,s.groupAt)
end

local function topics(g,s,list) show(s,"topics",filter(g,list),s.topicAt) end

local function where(s) return {at=s.at,top=s.top} end

-- Each step waits for the button's flash, 0x02028230.
local function enter(g,s)
  local row=s.rows[s.at]
  if s.kind=="front" then
    s.frontAt=where(s)
    s.groupAt,s.topicAt=nil,nil
    s.all=s.at==2
    if s.all then topics(g,s,s.topics) else groups(g,s) end
  elseif s.kind=="groups" then
    s.groupAt,s.topicAt=where(s),nil
    s.group=row
    topics(g,s,row.topics)
  else
    s.topicAt=where(s)
    s.kind,s.topic,s.page="topic",row,1
    if not read(g,row) then
      g.player.help=g.player.help or {}
      table.insert(g.player.help,row.mark)
    end
  end
end

local function back(g,s)
  g.audio:effect(0x551)
  if s.kind=="front" then return g:resume() end
  if s.kind=="topic" then return topics(g,s,s.all and s.topics or s.group.topics) end
  if s.kind=="topics" and not s.all then return groups(g,s) end
  start(s)
end

local function pick(g,s)
  s.flash=0
  g.audio:effect(0x54c)
end

local function move(s,key)
  local count,at,top=#s.rows,s.at,s.top
  if key=="up" then
    if at>top then at=at-1
    elseif count<7 then at=count
    elseif top>1 then top,at=top-1,at-1
    else top,at=last(s),count end
  elseif key=="down" then
    if at<min(count,top+5) then at=at+1
    elseif count<7 then at=1
    elseif at<count then top,at=top+1,at+1
    else top,at=1,1 end
  elseif key=="left" and at>1 then
    if count<7 then at=1 else top,at=max(1,top-6),max(1,at-6) end
  elseif key=="right" and at<count then
    if count<7 then at=count else top,at=min(last(s),top+6),min(count,at+6) end
  end
  if at==s.at then return false end
  s.at,s.top=at,top
  return true
end

local function turn(g,s,by)
  local page=s.page+by
  if page<1 or page>#s.topic.pages then return end
  s.page=page
  g.audio:effect(0x548)
end

function Help.press(g,key)
  local s=g.service
  if s.flash then return end
  if key=="b" then return back(g,s) end
  if key=="start" or key=="x" then
    if s.kind=="front" then
      g.audio:effect(0x556)
      g:resume("leave")
    end
  elseif s.kind=="topic" then
    if key=="left" then turn(g,s,-1) elseif key=="right" then turn(g,s,1) end
  elseif key=="a" then pick(g,s)
  elseif move(s,key) then g.audio:effect(0x548) end
end

local function rowY(s,i) return s.kind=="front" and 24*i or 24*(i-s.top)+12 end

-- 0x021bb1f4 and 0x021bb258 divide the bar between the places of the list.
local function slide(g,s,y)
  local count=last(s)
  local top=y<25 and 1 or y>=144 and count or 1
  if y>=25 and y<144 then
    for i=0,count-1 do
      if y>=floor(i*119/count)+25 and y<=floor((i+1)*119/count)+25 then top=i+1 break end
    end
  end
  if top==s.top then return end
  s.top,s.at=top,max(top,min(top+5,s.at))
  g.audio:effect(0x548)
end

local function knob(s)
  local count,i=last(s),s.top-1
  if i==0 then return 17 end
  if i==count-1 then return 135 end
  return max(17,min(135,floor((floor(i*119/count)+floor((i+1)*119/count)+50)/2)-8))
end

function Help.tap(g,x,y)
  local s=g.service
  if s.flash then return end
  if y>=168 then
    if x>=232 then return back(g,s) end
    if s.kind=="front" and x>=200 and x<224 then return Help.press(g,"x") end
    if s.kind=="topic" and x<40 then return turn(g,s,-1) end
    if s.kind=="topic" and x>=80 and x<104 then return turn(g,s,1) end
    return
  end
  if s.kind=="topic" then return end
  if s.kind~="front" and #s.rows>6 and x>=240 and x<248 and y>=17 and y<=150 then
    s.sliding=true
    return slide(g,s,y)
  end
  if x<(s.kind=="front" and 8 or 16) or x>=(s.kind=="front" and 248 or 240) then return end
  for i=s.top,min(#s.rows,s.top+5) do
    local at=rowY(s,i)
    if y>=at and y<at+24 then
      s.at=i
      return pick(g,s)
    end
  end
end

function Help.drag(g,_,y)
  local s=g.service
  if s.sliding then slide(g,s,floor(y)) end
end

function Help.lift(g) g.service.sliding=nil end

function Help.update(g,dt)
  local s=g.service
  s.tick=s.tick+dt*60
  if not s.flash then return end
  s.flash=s.flash+dt*60
  if s.flash>=16 then
    s.flash=nil
    enter(g,s)
  end
end

local function art(g,s)
  if s.art then return s.art end
  local cart=g.cart
  local a={buttons=Buttons.new(cart,g.font),keys={},footer=Art.screen(cart,common,28,29,27)}
  s.art=a
  a.front=Art.screen(cart,path,2,4,0)
  a.list=Art.screen(cart,path,2,5,0)
  a.topic=Art.screen(cart,path,2,6,0)
  a.knob=Art.cell(cart,path,3,7,0,1)
  a.new=Art.cell(cart,path,3,7,1,1)
  for _,i in ipairs({0,1,4,5}) do a.keys[i]=Art.cell(cart,common,20,21,i,19) end
  return a
end

-- 0x021b9e80 copies a whole screen of RGB555 pixels.
local function picture(g,a,id)
  if a.shown==id then return a.picture end
  local bytes=Art.member(g.cart,pictures,id)
  assert(#bytes==256*192*2,"Invalid Help System picture.")
  local out={}
  for i=1,#bytes,2 do
    local low,high=bytes:byte(i,i+1)
    local v=low+256*high
    local red,green,blue=bit.band(v,31),bit.band(bit.rshift(v,5),31),bit.band(bit.rshift(v,10),31)
    out[#out+1]=string.char(red*8+floor(red/4),green*8+floor(green/4),blue*8+floor(blue/4),255)
  end
  local data=love.image.newImageData(256,192,"rgba8",table.concat(out))
  if a.picture then a.picture:release() end
  a.shown,a.picture=id,love.graphics.newImage(data)
  a.picture:setFilter("nearest","nearest")
  data:release()
  return a.picture
end

function Help.upper(g)
  local s=g.service
  local id=s.kind=="topic" and s.topic.pages[s.page].picture or plain
  love.graphics.setColor(1,1,1)
  love.graphics.draw(picture(g,art(g,s),id),0,0)
end

local function drawTopic(g,s,a)
  local lg=love.graphics
  lg.draw(a.topic,0,0)
  g.font:draw(g.text:get(62,s.topic.title),8,1,{color=white.color,shadow=ink.shadow})
  local y=22
  for line in (g.text:get(62,s.topic.pages[s.page].text).."\n"):gmatch("(.-)\n") do
    g.font:draw(line,4,y,ink)
    y=y+16
  end
  lg.setColor(1,1,1)
  lg.draw(a.footer,0,0)
  if #s.topic.pages>1 then
    if s.page>1 then a.keys[4](16,168) end
    if s.page<#s.topic.pages then a.keys[5](80,168) end
    local count=g.text:get(61,4):gsub("{0200:(%d)}",function(i) return i=="0" and s.page or #s.topic.pages end)
    g.font:draw(count,48,172,white)
  end
end

local function drawList(g,s,a)
  local lg=love.graphics
  local front=s.kind=="front"
  lg.draw(front and a.front or a.list,0,0)
  for i=max(1,s.top-1),min(#s.rows,s.top+6) do
    local y,row=rowY(s,i),s.rows[i]
    local active=i==s.at and not (s.flash and floor(s.flash/4)%2==0)
    local outside=i<s.top or i>s.top+5
    local label=g.text:get(front and 61 or 62,row.title)
    a.buttons:draw(outside and "" or label,front and 8 or 16,y,front and 240 or 224,active,false,floor(s.tick))
    if outside then g.font:draw(label,26,y+6,dim) end
    lg.setColor(1,1,1)
    if s.kind=="topics" and not read(g,row) then a.new(0,y+4) end
  end
  if not front and #s.rows>6 then a.knob(240,knob(s)) end
  lg.draw(a.footer,0,0)
  if front then a.keys[0](200,168)
  else g.font:draw(g.text:get(61,s.kind=="groups" and 2 or 3),16,172,white) end
end

function Help.draw(g)
  local s=g.service
  local a=art(g,s)
  love.graphics.setColor(1,1,1)
  if s.kind=="topic" then drawTopic(g,s,a) else drawList(g,s,a) end
  love.graphics.setColor(1,1,1)
  a.keys[1](232,168)
end

function Help.release(s)
  if s.art and s.art.picture then s.art.picture:release() end
  s.art=nil
end

-- Returns "leave" to log out of the PC as well, and the screen for the fade.
function Help.open(g)
  local s={tick=0,screen=Help}
  s.topics,s.groups=contents(g.cart)
  start(s)
  return Services.open(g,Help,s),s
end

return Help
