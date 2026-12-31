-- The Pokédex list, overlay 209. Art a/1/5/9, text bank 276.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Detail=require("src.core.game5.menu.DexDetail")
local Icons=require("src.core.game5.Icons")
local Info=require("src.core.game5.menu.DexInfo")
local Ready=require("src.core.game5.menu.Ready")
local Records=require("src.core.game5.menu.Records")
local Search=require("src.core.game5.menu.DexSearch")
local Services=require("src.core.game5.menu.Services")
local Dex={quiet=true}
local path,common="a/1/5/9","a/0/8/3"
local floor,max,min=math.floor,math.max,math.min
local MOVE,CHOOSE,TURN,BACK,CLOSE=0x548,0x54c,0x54a,0x551,0x556
local SHOWN=7

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local light={color=rgb(222,222,222),shadow=rgb(132,132,132)}
local focus={color=rgb(214,255,123),shadow=rgb(107,173,57)}
local dark={color=rgb(49,49,49),shadow=rgb(140,140,140),align="right"}

local function rows(g) return g.dex and g.dex.results or g.regional end

function Dex.last(g)
  if g.dex and g.dex.results then return #g.dex.results end
  for i=#g.regional,1,-1 do
    if g.player.seen[tostring(g.regional[i])] then return i end
  end
  return 1
end

local function known(g,id) return id~=nil and g.player.seen[tostring(id)]==true end

local function build(g,unova)
  local filters=g.dex and g.dex.filters
  local p,last=g.player,501
  g.national=p.nationalDex==true and not unova
  for id,seen in pairs(p.seen) do
    if seen then
      id=tonumber(id)
      if (id<494 or Species.added(id)) and not p.nationalDex then g.national=true end
      if id<=Species.LAST then last=max(last,id) end
    end
  end
  g.regional={}
  local first=g.national and 1 or p.seen["494"] and 494 or 495
  local more={}
  if g.national then
    for _,id in ipairs(Species.list()) do if Species.page(id)==id and p.seen[tostring(id)] then more=Species.list() break end end
  end
  if #more>0 then last=Species.LAST end
  for id=first,last do g.regional[#g.regional+1]=id end
  for _,id in ipairs(more) do if Species.page(id)==id then g.regional[#g.regional+1]=id end end
  g.dex=nil
  Search.open(g,filters)
end

-- 0x021bc9a8
local function settle(g,s)
  local last=Dex.last(g)
  g.cursor=max(1,min(last,g.cursor))
  s.top=last>SHOWN and g.cursor>last-SHOWN and last-SHOWN+1 or g.cursor<=SHOWN and 1 or g.cursor
  s.move=nil
end

local function find(g,id)
  for i,v in ipairs(rows(g)) do if v==id then g.cursor=i return end end
  g.cursor=1
end

-- 0x021bd314
local function remember(g)
  local id=rows(g)[g.cursor]
  if known(g,id) then g.player.dexLast=id end
end

local function frames(g,since) return floor((g.time-since)*60+1e-6) end

local function moving(g)
  local s=g.service
  local m=s.move
  if not m then return s.top,g.cursor end
  local at=frames(g,m.at)
  if at>=m.length then s.move=nil return s.top,g.cursor end
  if not m.page then return m.top+(s.top-m.top)*min(8,at)/8,g.cursor end
  local part=floor(at/4)
  local function step(from,to) return to>from and min(to,from+part) or max(to,from-part) end
  return step(m.top,s.top),step(m.cursor,g.cursor)
end

local function go(g,cursor,top,page)
  local s=g.service
  if cursor==g.cursor then return end
  g.audio:effect(MOVE)
  if top~=s.top then
    s.move={top=s.top,cursor=g.cursor,at=g.time,page=page,
      length=page and 4*max(math.abs(top-s.top),math.abs(cursor-g.cursor))+1 or 9}
  end
  g.cursor,s.top=cursor,top
end

local function line(g,by)
  local s,to=g.service,g.cursor+by
  if to<1 or to>Dex.last(g) then return end
  go(g,to,max(to-SHOWN+1,min(to,s.top)))
end

local function page(g,by)
  local s,last=g.service,Dex.last(g)
  local top=max(1,min(max(1,last-SHOWN+1),s.top+by*SHOWN))
  s.blink={by=by,at=g.time}
  go(g,max(1,min(last,g.cursor+by*SHOWN)),top,true)
end

function Dex.inspect(g)
  if not known(g,rows(g)[g.cursor]) then return end
  g.audio:effect(CHOOSE)
  remember(g)
  g:resume("info")
end

local function toggle(g)
  local s,id=g.service,rows(g)[g.cursor]
  g.audio:effect(CHOOSE)
  remember(g)
  g.player.dexUnova=g.national or nil
  build(g,g.national)
  find(g,known(g,id) and id or g.player.dexLast)
  settle(g,s)
  s.at=g.time
end

function Dex.press(g,key)
  local s,view=g.service,g.dex
  if Search.busy(g) then return end
  if view and view.page then return Search.press(g,key) end
  if key=="x" then g.audio:effect(CLOSE) remember(g) return g:resume("close") end
  if key=="up" then return line(g,-1) end
  if key=="down" then return line(g,1) end
  if key=="left" then return page(g,-1) end
  if key=="right" then return page(g,1) end
  if key=="a" then return Dex.inspect(g) end
  if key=="b" then
    g.audio:effect(BACK)
    remember(g)
    if not (view and view.results) then return g:resume("back") end
    view.results=nil
    find(g,g.player.dexLast)
    return settle(g,s)
  end
  if key=="start" and view then
    remember(g)
    if not pcall(g.cart.archive,g.cart,Search.orders) then return g:resume("missing") end
    return Search.start(g)
  elseif view and view.results then return
  elseif key=="select" and g.player.nationalDex then return toggle(g)
  elseif key=="y" then
    g.audio:effect(TURN)
    return Ready.toggle(g.player,Ready.dex)
  end
end

local function slide(g,y)
  local s,last=g.service,Dex.last(g)
  if last<=SHOWN then return end
  local top=1+floor(max(0,min(144,y-12))*(last-SHOWN)/144+0.5)
  if top==s.top then return end
  g.cursor,s.top,s.move=g.cursor+top-s.top,top,nil
end

-- 0x021beae0
function Dex.tap(g,x,y)
  local s,view=g.service,g.dex
  if Search.busy(g) then return end
  if view and view.page then return Search.tap(g,x,y) end
  if y>=168 then
    if x<72 then return Dex.press(g,"start") end
    if x<136 then return Dex.press(g,"select") end
    if x<184 then return Dex.press(g,x<160 and "left" or "right") end
    return Dex.press(g,x<208 and "y" or x<232 and "x" or "b")
  end
  if x>=248 then s.held=true return slide(g,y) end
  if x<96 then return y<96 and Dex.press(g,"a") end
  local cursor=s.top+floor(y/24)
  if cursor>Dex.last(g) then return end
  g.cursor=cursor
  return Dex.press(g,"a")
end

function Dex.drag(g,_,y)
  if g.dex and g.dex.page then return Search.drag(g,y) end
  if g.service.held then slide(g,y) end
end

function Dex.lift(g)
  g.service.held=nil
  if g.dex then Search.lift(g) end
end

function Dex.update(g) Search.update(g) end

local function load(g)
  local cart=g.cart
  local a={
    header=Art.screen(cart,path,57,69,49),
    upper=Art.screen(cart,path,57,63,49,{opaque=true}),
    lower=Art.screen(cart,path,56,62,48,{opaque=true}),
    footer=Art.screen(cart,common,28,29,27),
    unseen=Art.cell(cart,path,54,60,0,50,nil,4),
    icons={},cells={},buttons={},bars={},
    layer=love.graphics.newCanvas(256,192,{dpiscale=1}),bands={},
  }
  a.layer:setFilter("nearest","nearest")
  for i=66,68 do
    a.bars[i]={}
    for bank=0,2 do a.bars[i][bank]=Art.screen(cart,path,58,i,48,{bank=-bank}) end
  end
  for i=0,6 do a.cells[i]=Art.cell(cart,path,55,61,i,51,nil,4) end
  for _,i in ipairs({0,1,4,5,12,13,18,19}) do a.buttons[i]=Art.cell(cart,common,20,21,i,19) end
  -- 0x021bc318
  for i,band in ipairs({{0,72,4},{72,24,6},{96,24,8},{120,24,9},{144,24,10},{168,24,12}}) do
    a.bands[i]={quad=love.graphics.newQuad(0,band[1],256,band[2],256,192),y=band[1],alpha=band[3]/16}
  end
  return a
end

local function icon(g,a,id,x,y,selected)
  local mon=Info.mon(g,id)
  local key=Icons.key(mon)
  if not a.icons[key] then
    local images={}
    for frame=0,1 do images[frame]=Icons.tiles(g.cart,mon,4,frame*16) end
    a.icons[key]=images
  end
  love.graphics.draw(a.icons[key][selected and floor(g.time*3)%2 or 0],x,y)
end

local function ground(g,image)
  local x=-floor(g.time*15)%256-256
  for i=0,1 do love.graphics.draw(image,x+256*i,0) end
end

local function list(g,a,caught,y)
  local lg,ids,last=love.graphics,rows(g),Dex.last(g)
  local top=moving(g)
  local still=not g.service.move
  for i=max(1,floor(top-y/24)),min(last,floor(top+(191-y)/24)+1) do
    local id=ids[i]
    local seen=known(g,id)
    local at=floor(y+(i-top)*24+0.5)
    local chosen=still and i==g.cursor
    local bars=a.bars[caught[id] and 66 or seen and 67 or 68]
    lg.draw(bars[chosen and 1 or 0],96,at)
    if chosen then
      lg.setColor(1,1,1,Detail.glow(g.time))
      lg.draw(bars[2],96,at)
      lg.setColor(1,1,1)
    end
    if seen then icon(g,a,id,96,at-8,chosen) end
    local look=chosen and focus or light
    g.font:draw(("%03d"):format(g.national and Species.national(id) or id-494),152,at+4,look)
    g.font:draw(seen and g.battle:name(id) or g.text:get(276,7),180,at+4,look)
    lg.setColor(1,1,1)
  end
end

local function away(g) return Search.away(g,g.service.at) end

function Dex.upper(g)
  local lg=love.graphics
  g.dexList=g.dexList or load(g)
  local a,view=g.dexList,g.dex
  if view and view.page then return Search.upper(g) end
  local caught=Records.caught(g.player)
  lg.setColor(1,1,1)
  if not (view and view.leave) then
    ground(g,a.upper)
    local target=lg.getCanvas()
    lg.push("all")
    lg.reset()
    lg.setCanvas(a.layer)
    lg.clear(0,0,0,0)
    list(g,a,caught,192)
    lg.setCanvas(target)
    lg.pop()
    lg.setBlendMode("alpha","premultiplied")
    for _,band in ipairs(a.bands) do
      lg.setColor(band.alpha,band.alpha,band.alpha,band.alpha)
      lg.draw(a.layer,band.quad,0,band.y)
    end
    lg.setBlendMode("alpha")
    lg.setColor(1,1,1)
  end
  local y=-away(g)
  lg.draw(a.header,0,y)
  g.font:draw(g.text:get(276,g.national and 1 or 0),8,y+4,light)
  if view and view.results then
    g.font:draw(g.text:get(276,4),216,y+28,dark)
    g.font:draw(tostring(#view.results),248,y+28,dark)
  else
    local seen,owned=0,0
    for _,id in ipairs(g.regional) do
      if known(g,id) then seen=seen+1 end
      if caught[id] then owned=owned+1 end
    end
    g.font:draw(g.text:get(276,2),88,y+28,dark)
    g.font:draw(tostring(seen),120,y+28,dark)
    g.font:draw(g.text:get(276,3),216,y+28,dark)
    g.font:draw(tostring(owned),248,y+28,dark)
  end
  lg.setColor(1,1,1)
end

local function lit(g,s,by)
  if not (s.blink and s.blink.by==by) then return false end
  local at=frames(g,s.blink.at)
  return at<16 or at>=28 and at<32
end

local function footer(g,a)
  local s,view,y=g.service,g.dex,away(g)
  local last,results=Dex.last(g),view and view.results
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.footer,0,y)
  if view then a.cells[Search.pressed(g,"start") and 4 or 0](36,180+y) end
  if g.player.nationalDex and not results then a.cells[1](104,180+y) end
  a.buttons[lit(g,s,-1) and 12 or g.cursor==1 and 18 or 4](136,168+y)
  a.buttons[lit(g,s,1) and 13 or g.cursor==last and 19 or 5](160,168+y)
  if not results then Ready.box(g,Ready.dex,188,172+y) end
  a.buttons[0](208,168+y)
  a.buttons[1](232,168+y)
end

function Dex.draw(g)
  g.dexList=g.dexList or load(g)
  local a,view=g.dexList,g.dex
  love.graphics.setColor(1,1,1)
  if view and view.page then return Search.draw(g) end
  if view and view.leave then return footer(g,a) end
  ground(g,a.lower)
  local top,cursor=moving(g)
  local id,last=rows(g)[cursor],Dex.last(g)
  if known(g,id) then
    Info.sprite(g,Info.mon(g,id),48,48)
    a.cells[6](48,48)
  else a.unseen(48,48) end
  list(g,a,Records.caught(g.player),0)
  if last>SHOWN then
    a.cells[3](252,84)
    a.cells[2](252,12+floor(144*(top-1)/(last-SHOWN)))
  end
  footer(g,a)
end

function Dex.release() end

local function closed(g)
  find(g,g.player.dexLast)
  settle(g,g.service)
  g.service.at=g.time
end

local function quit(g) g:resume("close") end

function Dex.open(g,entry)
  local p=g.player
  build(g,p.dexUnova)
  find(g,p.dexLast)
  local first=entry and entry>1 and known(g,rows(g)[g.cursor]) and entry-1
  if entry==1 and g.dex and pcall(g.cart.archive,g.cart,Search.orders) then Search.enter(g) end
  while true do
    if g.dex then g.dex.closed,g.dex.quit=closed,quit end
    local action="info"
    if not first then
      local s={at=g.time}
      settle(g,s)
      action=Services.open(g,Dex,s)
    end
    if action=="missing" then g:say("Missing or damaged Pokédex data. Please re-import Black.")
    elseif action~="info" then return action
    else
      g.cursor,action=Detail.open(g,rows(g),g.cursor,first)
      first=nil
      remember(g)
      if action=="close" then return action end
    end
  end
end

return Dex
