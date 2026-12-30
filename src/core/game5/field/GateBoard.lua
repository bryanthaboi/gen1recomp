-- The bulletin boards in the gates. Overlay 48 +0x000 builds the prop,
-- +0x6b8 chooses its messages and +0x1560 runs the close view.
local Binary=require("src.import.gen5.Binary")
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Materials=require("src.core.game4.title.Materials")
local Outbreak=require("src.core.game5.field.Outbreak")
local GateBoard={}
local floor=math.floor
local none=427

local function load(field)
  if field.boardData then return field.boardData end
  local cart=field.cart
  local places,news=cart:archive("a/1/7/4"),cart:archive("a/1/6/6")
  local data={places={},news={},model=cart:archive("a/1/3/0"),weather=cart:archive("a/0/9/7"),days={}}
  local function row(archive,i,size)
    local r,out=Binary.reader(archive.member(i)),{}
    for n=0,size-1 do out[n]=r.u32(n*4) end
    return out
  end
  local skip=(cart.version=="white") and 21 or 20
  for i=0,places.count-1 do
    local record=row(places,i,31)
    -- 20 is White, 21 is Black and 0 is both.
    if record[1]~=skip then data.places[record[0]]=record end
  end
  for i=0,news.count-1 do
    local record=row(news,i,9)
    if record[0]~=skip then data.news[#data.news+1]=record end
  end
  local r=Binary.reader(data.weather.member(1))
  for i=0,r.u16(0)-1 do data.days[r.u16(2+i*4)]=r.u16(4+i*4) end
  field.boardData=data
  return data
end

-- Overlay 10 +0xf6ec: one weather byte for each day of a leap year.
local months={0,31,29,31,30,31,30,31,31,30,31,30}
local function weather(field,data,id,date)
  local first=data.days[id]
  if not first then return field:zone(field:mapName(id)).weather end
  local day=date.day-1
  for i=1,date.month do day=day+months[i] end
  return data.weather.member(0):byte(first+day+1)
end

function GateBoard.weather(field,id,date) return weather(field,load(field),id,date) end

-- +0x1a54
local conditions={[0]=181,182,183,184,186,187,190,191,189,188,188,188,185,188,188}

local function forecast(field,data,record,date,text)
  local rows={}
  -- Icirrus City comes first on a day of unusual weather.
  local list={record[25],record[26],record[27],record[28]}
  local special=weather(field,data,113,date)
  if special>=6 and special<=8 then list={113} end
  for _,id in ipairs(list) do
    if id~=none then
      local place=text:get(89,field:zone(field:mapName(id)).place)
      local condition=text:get(38,conditions[weather(field,data,id,date)])
      rows[#rows+1]=(text:get(38,192):gsub("{0105:0}",place):gsub("{0100:1}",condition))
    end
  end
  return (text:get(38,192+#rows):gsub("{0100:(%d)}",function(i) return rows[i+1] end))
end

-- Record columns for each weekday from Sunday, +0xa44 to +0xc4c.
local city={{15,16,17},{12,13,14},{9,10,11},{13,14,15},{10,11,12},{14,15,16},{11,12,13}}

function GateBoard.fame(p,time)
  local party={}
  for _,mon in ipairs(p.party or {}) do
    if not mon.egg then party[#party+1]=mon.id end
  end
  if p.services and #party>0 then p.services.fame={at=time or os.time()+(p.clock and p.clock.offset or 0),party=party} end
end

-- Overlay 10 +0xa88c keeps the announcement for 1440 minutes.
local function famous(p,now)
  local fame=p.services and p.services.fame
  return fame and p.flags[0x960] and now>=fame.at and now-fame.at<86400 and fame or nil
end

local function headlines(p,data,id)
  local out={}
  for _,record in ipairs(data.news) do
    local near=true
    for i=5,8 do near=near and record[i]==none end
    for i=5,8 do near=near or record[i]==id end
    if p.flags[record[1]] and near and #out<4 then
      out[#out+1]=record[3]
      if record[2]==1 then p.flags[record[1]]=nil end
    end
  end
  return out
end

function GateBoard.messages(field,p,text,now)
  local data=load(field)
  local id=field:zone(p.map).id
  local record=data.places[id]
  if not record or record[30]==0 then return end
  now=now or os.time()+(p.clock and p.clock.offset or 0)
  local date=os.date("*t",now)
  local list={(text:get(38,record[6]):gsub("{0180:0}",text:get(278,date.month-1))
    :gsub("{0201:1}",date.day):gsub("{0201:2}",("%02d"):format(date.year%100)))}
  list[2]=forecast(field,data,record,date,text)
  local fame=famous(p,now)
  if fame then
    list[3]=text:get(38,204+#fame.party):gsub("{0100:6}",function() return p.name end)
      :gsub("{0101:(%d)}",function(i) return text:get(70,fame.party[i+1]) end)
  else
    local news=headlines(p,data,id)
    if #news>0 then
      for _,line in ipairs(news) do list[#list+1]=text:get(38,line) end
    else
      for _,column in ipairs(city[date.wday]) do list[#list+1]=text:get(38,record[column]) end
    end
  end
  list[#list+1]=text:get(38,record[date.wday==1 and 24 or date.wday+16])
  local outbreak=Outbreak.announced(field.cart,p)
  if outbreak then
    local place=text:get(89,field:zone(field:mapName(outbreak)).place)
    table.insert(list,1,(text:get(38,record[8]):gsub("{0105:0}",function() return place end)))
  end
  for i,line in ipairs(list) do list[i]=line:gsub("%s+"," ") end
  return list,record
end

-- Messages stay the same until the player leaves the gate.
function GateBoard.enter(g)
  local field,p=g.field,g.player
  if field.boardMap==p.map then return end
  field.boardMap,field.board=p.map,nil
  local zone=g.text and field.zone and field.cart and field:zone(p.map)
  if not zone or not p.flags then return end
  local ok,list,record=pcall(GateBoard.messages,field,p,g.text)
  if not ok then
    -- Imports made before the boards were added.
    if field.cart.read and pcall(field.cart.archive,field.cart,"a/1/7/4") then error(list,0) end
    field.boardError=list
    return
  end
  if not list then return end
  field.board={record=record,list=list,start=g.time,x=record[2]/16-0.5,h=record[3],y=record[4]/16-0.5,
    angle=record[5]==3 and math.pi/2 or record[5]==0 and math.pi or record[5]==2 and -math.pi/2 or 0}
end

local font
local function strip(board,resources,time)
  local lg=love.graphics
  font=font or require("src.core.game5.Font").new(resources.cart)
  if not board.canvas then
    board.canvas=lg.newCanvas(112,16,{dpiscale=1})
    board.canvas:setFilter("nearest","nearest")
    board.total=0
    board.width={}
    -- +0x1208: the next message starts three cells after this one ends.
    for i,line in ipairs(board.list) do
      board.width[i]=font:width(line)+39
      board.total=board.total+board.width[i]
    end
  end
  local pos=floor(30*(time-board.start))*1024/resources.scroll.frames
  local x=112-pos
  if pos>=board.total then x=112-pos%board.total-board.total end
  lg.push("all")
  lg.reset()
  lg.setCanvas(board.canvas)
  lg.clear(0,0,0,0)
  while x<112 do
    for i,line in ipairs(board.list) do
      if x<112 and x+board.width[i]>0 then
        font:draw(line,x,0,{color=resources.ink,shadow=resources.shadow})
      end
      x=x+board.width[i]
    end
    if pos<board.total then break end
  end
  lg.pop()
  return board.canvas
end

local function decode(field,board)
  local archive=load(field).model
  local bytes,set=archive.member(0),Nitro.textures(archive.member(1))
  local out={cart=field.cart,bytes=bytes,set=set,
    scroll=Materials.textureAnimation(archive.member(9)),
    -- +0x17d4 lists the picture clips from 17 on, with 16 last.
    pattern=Materials.texturePattern(archive.member(board.record[29]==12 and 16 or 17+board.record[29]))}
  local palette=Nitro.pixels and set.palettes["gelboard_1_pl"]
  local r=Binary.reader(archive.member(1))
  local function color(i)
    local c=r.u16(palette+i*2)
    return {c%32/31,floor(c/32)%32/31,floor(c/1024)%32/31}
  end
  out.ink,out.shadow=color(3),color(2)
  return out
end

function GateBoard.draw(scene,_,time,meshes,_,draw)
  local board=scene.field.board
  local resources=board.resources
  if not resources then
    resources=decode(scene.field,board)
    board.resources=resources
    local parts=meshes(resources.bytes,resources.set)
    local skin=Model.new(resources.bytes,resources.set):skin()
    board.parts={}
    for i,part in ipairs(parts) do
      if part.material=="gelboard_1_lm1" then
        local vertices,seen=skin[i].vertices,{}
        for _,v in ipairs(vertices) do
          if not seen[v] then v[4],seen[v]=v[4]*1024/112,true end
        end
        part.mesh:setVertices(vertices)
        board.text=part
      end
      if not part.material:match("^gelboard_[2-7]_") then board.parts[#board.parts+1]=part end
      if part.material=="geat_tv_lm1" then board.screen=part end
    end
  end
  board.text.mesh:setTexture(strip(board,resources,time))
  local sample=resources.pattern:sample(30*(time-board.start),"geat_tv_lm1")
  if sample.texture~=board.picture then
    board.picture=sample.texture
    board.screen.mesh:setTexture(require("src.core.game5.field.Scene").image(resources.set,
      resources.set.textures[sample.texture],resources.set.palettes[sample.palette],0))
  end
  draw(board.parts,board.x,board.h,board.y,board.angle)
end

-- +0x1590 closes in on the player and moves the view target alone 108
-- units towards the board and 27 up. A board on the left wall also turns
-- the camera a quarter. Overlay 21 +0x1c540 adds the target to the view.
local Camera={}
Camera.__index=Camera
local focal=96/math.tan(floor(3640/16)*math.pi/2048)

function Camera:lens()
  local t=math.max(0,math.min(1,(self.g.time-self.start)/self.duration))
  if self.back then t=1-t end
  local pitch=floor((9688-5875*t)/16)*math.pi/2048
  local yaw=self.side and t*math.pi/2 or 0
  local length,far=237-103*t,108*t
  local run=length*math.cos(pitch)
  local ex,ez=run*math.sin(yaw),run*math.cos(yaw)
  local dx,dz=(self.side and -far or 0)-ex,(self.side and 0 or -far)-ez
  local across=math.sqrt(dx^2+dz^2)
  return ex,ez,length*math.sin(pitch),4+23*t,across,dx/across,dz/across
end

function Camera:axis()
  local _,_,_,target,_,dx,dz=self:lens()
  return -dz,dx,target
end

function Camera:project(x,y,zoom)
  local ex,ez,height,target,across,dx,dz=self:lens()
  local rise=height-target
  local distance=math.sqrt(rise^2+across^2)
  return x+(ex+across*dx)/16,y+(ez+across*dz)/16,focal/distance*(zoom or 1),
    rise/distance,across/distance,1/distance
end

function GateBoard.install(C)
  C[0x17e]=function(s)
    local g,ticks=s.g,s:word()
    local Scenes=require("src.core.game5.Scenes")
    local field=g.field
    GateBoard.enter(g)
    assert(field.board,field.boardError or "missing bulletin board")
    g.audio:effect(0x547)
    local camera=setmetatable({map=g.player.map,g=g,start=g.time,duration=ticks/30,
      side=field.board.record[5]==3},Camera)
    field.gateCamera=camera
    Scenes.timed(g,"gate",ticks/30)
    g.mode="board"
    coroutine.yield()
    camera.start,camera.back=g.time,true
    Scenes.timed(g,"gate",ticks/30)
    field.gateCamera=nil
  end
end

return GateBoard
