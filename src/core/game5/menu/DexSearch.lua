-- The Pokédex search, overlay 210. Art a/1/5/9, text bank 277, orders and
-- shapes a/0/9/8. The criteria last while the Pokédex is open.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Detail=require("src.core.game5.menu.DexDetail")
local Info=require("src.core.game5.menu.DexInfo")
local Ready=require("src.core.game5.menu.Ready")
local Records=require("src.core.game5.menu.Records")
local Search={orders="a/0/9/8"}
local path,common,bank="a/1/5/9","a/0/8/3",277
local floor,max,min=math.floor,math.max,math.min
local MOVE,CHOOSE,BACK,CLOSE,REGISTER=0x548,0x54c,0x551,0x556,0x646
local SCAN,FOUND,NONE=0x63f,0x76f,0x557

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local function ink(color,shadow,align) return {color=color,shadow=shadow,align=align} end
local white,grey=rgb(255,255,255),rgb(165,165,173)
local value,right=ink(white,grey),ink(white,grey,"right")
local entry=ink(rgb(222,222,222),rgb(132,132,132))
local scan=ink(white,rgb(66,107,107))
local prompt=ink(rgb(90,82,82),rgb(165,165,173))

-- 0x021c0720
local shapes={[0]=0,13,1,7,5,12,8,4,6,3,2,9,11,10}
-- 0x021c072e
local typeNames={[0]=42,34,44,40,38,32,47,37,43,45,46,35,39,33,36,41,31}

-- 0x021bff68
local rows={
  {x=128,y=0,w=128,h=24,up=6,down=2,label=12},
  {x=128,y=24,w=128,h=24,up=1,down=3,label=13},
  {x=128,y=48,w=128,h=24,up=2,down=4,label=14},
  {x=128,y=72,w=128,h=24,up=3,down=5,label=15},
  {x=128,y=96,w=128,h=40,up=4,down=6,label=16},
  {x=112,y=144,w=144,h=24,up=5,down=1,side=7},
  {x=0,y=144,w=56,h=24,up=5,down=1,side=6},
}
local START,RESET=6,7

local lists={
  {field="order",count=6,map=89,prompt=4,first=25,none=25},
  {field="letter",count=26,map=88,prompt=5,first=51,none=95},
  {field="type1",count=17,map=90,prompt=6,none=48},
  {field="color",count=10,map=86,prompt=8,first=96,none=106},
  {field="shape",count=14,map=87,prompt=7,height=40,bar=98,shown=4},
}
for _,l in ipairs(lists) do
  l.height,l.bar,l.shown=l.height or 24,l.bar or 97,l.shown or min(7,l.count)
end

local function frames(g,since) return floor((g.time-since)*60+1e-6) end

-- 0x021c9380
local function clear(f)
  f.order,f.letter,f.type1,f.type2,f.color,f.shape=0,nil,nil,nil,nil,nil
end

function Search.open(g,filters)
  if g.player.dexUpgrade~=true then return end
  g.dex={filters=filters or {order=0},row=1}
end

local function tables(g)
  if g.dexOrders then return g.dexOrders end
  local t={}
  for i=0,9 do
    local r,wide=Binary.reader(g.cart:member(Search.orders,i)),i==0 or i>2
    local list={}
    for n=0,r.size/(wide and 2 or 1)-1 do list[n]=wide and r.u16(n*2) or r.u8(n) end
    t[i]=list
  end
  g.dexOrders=t
  return t
end

-- 0x021c9918
local function shape(t,id,form)
  local at=id
  for _=1,form do
    at=t[0][at] or 0
    if at==0 then break end
  end
  return t[2][at]
end

-- 0x021c9468
local function matches(g,t,f,id,form,caught)
  if not caught and (f.order>1 or f.type1 or f.type2) then return false end
  if f.letter and t[1][id]~=f.letter then return false end
  local mon=g.battle.data:personal(id,form)
  if f.type1 and mon.kind~=f.type1 and mon.secondary~=f.type1 then return false end
  if f.type2 and mon.kind~=f.type2 and mon.secondary~=f.type2 then return false end
  if f.color and mon.tint~=f.color then return false end
  return not f.shape or shape(t,id,form)==shapes[f.shape]
end

-- 0x021c9968 lists the members in which the species are already in order.
local members={[0]=4,5,8,9,6,7}
function Search.find(g)
  local f,t=g.dex.filters,tables(g)
  local caught,own=Records.caught(g.player),{}
  for _,id in ipairs(g.regional) do own[id]=true end
  local list=t[f.order==0 and g.national and 3 or members[f.order]]
  local results={}
  local forms=#list+1>g.cart.maxSpecies
  for i=0,#list do
    local id,form=list[i]%1024,floor(list[i]/1024)
    if own[id] and g.player.seen[tostring(id)] then
      local shown=Info.shown(g,id)
      if (not forms or form==shown) and matches(g,t,f,id,shown,caught[id]) then results[#results+1]=id end
    end
  end
  -- The cartridge's lists don't have what mods added.
  for _,id in ipairs(g.regional) do
    if Species.added(id) and g.player.seen[tostring(id)] and matches(g,t,f,id,Info.shown(g,id),caught[id]) then results[#results+1]=id end
  end
  return results,#list+1
end

local function act(g,button,fn)
  g.dex.act={at=g.time,button=button,fn=fn}
end

local function leave(g,fn)
  g.dex.leave={at=g.time,fn=fn}
end

-- 0x021bce0c
function Search.away(g,since)
  local v=g.dex
  if v and v.leave then return 8*min(6,frames(g,v.leave.at)) end
  return 48-8*max(0,min(6,frames(g,since)))
end

function Search.enter(g)
  local v=g.dex
  v.page,v.row,v.at,v.moved,v.touch="main",1,g.time,g.time,nil
end

function Search.start(g)
  g.audio:effect(CHOOSE)
  act(g,"start",function() leave(g,function() Search.enter(g) end) end)
end

local function done(g,fn)
  leave(g,function() g.dex.page=nil fn() end)
end

local function openList(g,i)
  g.dex.page,g.dex.moved="list",g.time
  g.dex.list={kind=lists[i],cursor=1,top=1}
end

-- 0x021bd3ac
local function run(g)
  local v=g.dex
  v.page="run"
  g.audio:effect(SCAN)
  local found,total=Search.find(g)
  v.run={at=g.time,found=found,scan=4+math.ceil(total/7),step=0}
end

local function choose(g,i)
  local v=g.dex
  v.row=i
  g.audio:effect(CHOOSE)
  act(g,"row",function()
    v.moved=g.time
    if i==START then return run(g) end
    if i==RESET then return clear(v.filters) end
    openList(g,i)
  end)
end

-- Species load slowly, so the bar takes two frames a step until all are read.
local function step(g)
  local r=g.dex.run
  local at=frames(g,r.at)
  return min(121,at<2*r.scan and floor(at/2) or at-r.scan)
end

local function finish(g)
  local v=g.dex
  local found=v.run.found
  if #found>0 then return done(g,function() v.run,v.results=nil,found v.closed(g) end) end
  v.run=nil
  v.page,v.moved="main",g.time
end

function Search.update(g)
  local v=g.dex
  if not v then return end
  if v.act and frames(g,v.act.at)>=16 then
    local fn=v.act.fn
    v.act=nil
    fn()
  elseif v.leave and frames(g,v.leave.at)>=6 then
    local fn=v.leave.fn
    v.leave=nil
    fn()
  elseif v.run and not v.leave then
    local r=v.run
    if not r.ended then
      r.step=step(g)
      if r.step>=100 and not r.quiet and g.audio.stopEffect then r.quiet=true g.audio:stopEffect(SCAN) end
      if r.step>=121 then
        r.ended=g.time
        g.audio:effect(#r.found>0 and FOUND or NONE)
      end
    elseif frames(g,r.ended)>=90 then finish(g) end
  end
end

function Search.busy(g)
  local v=g.dex
  return v~=nil and (v.act~=nil or v.leave~=nil)
end

local function go(g,l,cursor,top,page)
  if cursor==l.cursor and top==l.top then return end
  g.audio:effect(MOVE)
  if top~=l.top then
    l.move={top=l.top,at=g.time,page=page,length=page and math.abs(top-l.top)+1 or 8}
  end
  l.cursor,l.top,g.dex.moved=cursor,top,g.time
end

local function line(g,l,by)
  local to=l.cursor+by
  if to<1 or to>l.kind.count then return end
  go(g,l,to,max(to-l.kind.shown+1,min(to,l.top)))
end

local function page(g,l,by)
  local n,last=l.kind.shown,l.kind.count
  l.blink={by=by,at=g.time}
  go(g,l,max(1,min(last,l.cursor+by*n)),max(1,min(max(1,last-n+1),l.top+by*n)),true)
end

local function top(g,l)
  local m=l.move
  if not m then return l.top end
  local at=frames(g,m.at)
  if at>=m.length then
    l.move,g.dex.moved=nil,m.at+m.length/60
    return l.top
  end
  if m.page then return l.top>m.top and min(l.top,m.top+at) or max(l.top,m.top-at) end
  return m.top+(l.top-m.top)*at/8
end

-- 0x021be0e4, 0x021be12c, 0x021be190
local function pick(g,l)
  local f,field,i=g.dex.filters,l.kind.field,l.cursor-1
  g.audio:effect(CHOOSE)
  if field=="order" then f.order=i
  elseif field~="type1" then f[field]=f[field]~=i and i or nil
  elseif not f.type1 then f.type1=i
  elseif f.type1==i then f.type1,f.type2=f.type2,nil
  elseif not f.type2 then f.type2=i
  elseif f.type2==i then f.type2=nil
  else f.type1,f.type2=f.type2,i end
end

local function pressList(g,key)
  local v=g.dex
  local l=v.list
  if key=="b" or key=="start" then
    g.audio:effect(BACK)
    return act(g,"back",function() v.page,v.list,v.moved="main",nil,g.time end)
  end
  if key=="select" then
    g.audio:effect(CHOOSE)
    if l.kind.field=="order" then v.filters.order=0
    else
      v.filters[l.kind.field]=nil
      if l.kind.field=="type1" then v.filters.type2=nil end
    end
    return
  end
  if l.move and frames(g,l.move.at)<l.move.length then return end
  if key=="up" then return line(g,l,-1) end
  if key=="down" then return line(g,l,1) end
  if key=="left" or key=="right" then
    if l.kind.count>l.kind.shown then page(g,l,key=="left" and -1 or 1) end
    return
  end
  if key=="a" then return pick(g,l) end
end

local function register(g)
  g.audio:effect(REGISTER)
  Ready.toggle(g.player,Ready.search)
end

function Search.press(g,key)
  local v=g.dex
  if v.page=="run" then
    if v.run.ended and (key=="a" or key=="b") then v.touch=nil finish(g) end
    return
  end
  local touch=v.touch
  v.touch=nil
  if touch and (key=="a" or key=="up" or key=="down" or key=="left" or key=="right") then
    v.moved=g.time
    return g.audio:effect(MOVE)
  end
  if v.page=="list" then return pressList(g,key) end
  if key=="x" then
    g.audio:effect(CLOSE)
    return act(g,"close",function() leave(g,function() v.quit(g) end) end)
  end
  if key=="b" then
    g.audio:effect(BACK)
    return act(g,"back",function() done(g,function() v.closed(g) end) end)
  end
  if key=="y" then return register(g) end
  if key=="start" then return choose(g,START) end
  if key=="select" then return choose(g,RESET) end
  if key=="a" then return choose(g,v.row) end
  local row=rows[v.row]
  local to=key=="up" and row.up or key=="down" and row.down or row.side
  if to and to~=v.row then
    g.audio:effect(MOVE)
    v.row,v.moved=to,g.time
  end
end

local function slide(g,l,y)
  local rest=l.kind.count-l.kind.shown
  local to=1+floor(max(0,min(144,y-12))*rest/144+0.5)
  if to==l.top then return end
  l.cursor,l.top,l.move=l.cursor+to-l.top,to,nil
end

local function tapList(g,x,y)
  local l=g.dex.list
  local wide=l.kind.count>l.kind.shown
  if y>=168 then
    if x>=232 then return pressList(g,"b") end
    if wide and x>=184 then return pressList(g,x<208 and "left" or "right") end
    return
  end
  if wide and x>=248 then g.dex.held=true return slide(g,l,y) end
  local row=floor(y/l.kind.height)
  if x<128 or x>=248 or row>=l.kind.shown or l.move and frames(g,l.move.at)<l.move.length then return end
  l.cursor=l.top+row
  return pick(g,l)
end

-- 0x021c0b14
function Search.tap(g,x,y)
  local v=g.dex
  if v.page=="run" then
    if v.run.ended then v.touch=true finish(g) end
    return
  end
  v.touch=true
  if v.page=="list" then return tapList(g,x,y) end
  if y>=168 then
    if x>=232 then return Search.press(g,"b") end
    if x>=208 then return Search.press(g,"x") end
    if x>=184 then return register(g) end
    return
  end
  if y>=144 then
    if x>=113 then return choose(g,START) end
    if x<=50 then return choose(g,RESET) end
    return
  end
  if x<128 or y>=136 then return end
  return choose(g,min(5,floor(y/24)+1))
end

function Search.drag(g,y)
  local v=g.dex
  if v.held and v.list then slide(g,v.list,y) end
end

function Search.lift(g) g.dex.held=nil end

local function load(g)
  local cart=g.cart
  local a={cells={},buttons={},shapes={},lists={},bars={},bands={},
    header=Art.screen(cart,path,80,94,74),
    upper=Art.screen(cart,path,80,96,74,{opaque=true}),
    lower=Art.screen(cart,path,79,95,73,{opaque=true}),
    labels=Art.screen(cart,path,81,92,73),
    frame=Art.screen(cart,path,81,91,73),
    footer=Art.screen(cart,common,28,29,27),
    bar=Art.cell(cart,path,77,83,0,72,nil,4),
    values={},quads={},
    layer=love.graphics.newCanvas(256,192,{dpiscale=1})}
  a.layer:setFilter("nearest","nearest")
  for i=0,2 do a.values[i]=Art.screen(cart,path,81,93,73,{bank=-i}) end
  for i,r in ipairs(rows) do a.quads[i]=love.graphics.newQuad(r.x,r.y,r.w,r.h,a.values[0]:getDimensions()) end
  for _,l in ipairs(lists) do
    a.lists[l]=Art.screen(cart,path,81,l.map,73)
    if not a.bars[l.bar] then
      a.bars[l.bar]={upper=Art.screen(cart,path,81,l.bar,74)}
      for i=0,2 do a.bars[l.bar][i]=Art.screen(cart,path,81,l.bar,73,{bank=-i}) end
    end
  end
  for i=0,2 do a.cells[i]=Art.cell(cart,path,78,84,i,75,nil,4) end
  for i=0,13 do a.shapes[i]=Art.cell(cart,path,82,85,i,76,nil,4) end
  for _,i in ipairs({0,1,4,5,8,9,12,13,14,15,18,19,21,22}) do a.buttons[i]=Art.cell(cart,common,20,21,i,19) end
  -- 0x021bc318
  for height,bands in pairs({[24]={{0,72,4},{72,24,6},{96,24,8},{120,24,9},{144,24,10},{168,24,11}},
    [40]={{0,32,6},{32,40,8},{72,40,9},{112,40,10},{152,40,11}}}) do
    a.bands[height]={}
    for i,band in ipairs(bands) do
      a.bands[height][i]={quad=love.graphics.newQuad(0,band[1],256,band[2],256,192),y=band[1],alpha=band[3]/16}
    end
  end
  g.dexSearch=a
  return a
end

local function ground(g,image)
  local x=-floor(g.time*15)%256-256
  for i=0,1 do love.graphics.draw(image,x+256*i,0) end
end

local function name(g,kind,i)
  if not i then return g.text:get(bank,kind.none) end
  return g.text:get(bank,kind.field=="type1" and typeNames[i] or kind.first+i)
end

local function centre(g,text,x,y,look)
  g.font:draw(text,x-floor(g.font:width(text)/2),y,look)
end

local function glow(g) return Detail.glow(g.time-g.dex.moved) end

local function list(g,a,y)
  local lg,l,f=love.graphics,g.dex.list,g.dex.filters
  local kind,h=l.kind,l.kind.height
  local from=top(g,l)
  local bars=a.bars[kind.bar]
  for i=max(1,floor(from-y/h)),min(kind.count,floor(from+(191-y)/h)+1) do
    local at,n=floor(y+(i-from)*h+0.5),i-1
    local chosen=y==0 and i==l.cursor and not l.move and not g.dex.touch
    lg.draw(y>0 and bars.upper or bars[chosen and 1 or 0],128,at)
    if chosen then
      lg.setColor(1,1,1,glow(g))
      lg.draw(bars[2],128,at)
      lg.setColor(1,1,1)
    end
    if kind.field=="shape" then a.shapes[n](204,at+20)
    else centre(g,name(g,kind,n),196,at+4,entry) end
    lg.setColor(1,1,1)
    if f[kind.field]==n or kind.field=="type1" and f.type2==n then a.cells[2](140,at+h/2) end
  end
end

function Search.upper(g)
  local lg,v=love.graphics,g.dex
  local a=g.dexSearch or load(g)
  lg.setColor(1,1,1)
  if not v.leave then ground(g,a.upper) end
  if v.page=="list" then
    local target=lg.getCanvas()
    lg.push("all")
    lg.reset()
    lg.setCanvas(a.layer)
    lg.clear(0,0,0,0)
    list(g,a,192)
    lg.setCanvas(target)
    lg.pop()
    lg.setBlendMode("alpha","premultiplied")
    for _,band in ipairs(a.bands[v.list.kind.height]) do
      lg.setColor(band.alpha,band.alpha,band.alpha,band.alpha)
      lg.draw(a.layer,band.quad,0,band.y)
    end
    lg.setBlendMode("alpha")
    lg.setColor(1,1,1)
  end
  local y=-Search.away(g,v.at)
  lg.draw(a.header,0,y)
  g.font:draw(g.text:get(bank,g.national and 18 or 17),8,y+4,value)
  if v.page~="run" then
    g.font:draw(g.text:get(bank,v.page=="list" and v.list.kind.prompt or 1),8,y+28,prompt)
  end
  lg.setColor(1,1,1)
end

local function blinks(at) return at<4 or at>=8 and at<12 end

local function pressed(g,button)
  local a=g.dex.act
  return a~=nil and a.button==button and blinks(frames(g,a.at))
end
Search.pressed=pressed

-- 0x021be564
local function types(g,f)
  if not (f.type1 and f.type2) then return centre(g,name(g,lists[3],f.type1),192,52,value) end
  local slash=g.text:get(bank,49)
  local x=128+64-floor(g.font:width(slash)/2)
  centre(g,slash,194,52,value)
  g.font:draw(name(g,lists[3],f.type1),x+2,52,right)
  g.font:draw(name(g,lists[3],f.type2),x+g.font:width(slash)+2,52,value)
end

local function labels(image)
  local lg=love.graphics
  lg.setBlendMode("alpha","premultiplied")
  lg.setColor(1,1,1,10/16)
  lg.draw(image)
  lg.setBlendMode("alpha")
  lg.setColor(1,1,1)
end

local function main(g,a)
  local lg,v=love.graphics,g.dex
  local f=v.filters
  labels(a.labels)
  lg.draw(a.values[0])
  local r=rows[v.row]
  if v.act and v.act.button=="row" then
    if floor(frames(g,v.act.at)/5)%2==1 then lg.draw(a.values[1],a.quads[v.row],r.x,r.y) end
  elseif not v.touch and v.page=="main" then
    lg.draw(a.values[1],a.quads[v.row],r.x,r.y)
    lg.setColor(1,1,1,glow(g))
    lg.draw(a.values[2],a.quads[v.row],r.x,r.y)
    lg.setColor(1,1,1)
  end
  for i=1,5 do centre(g,g.text:get(bank,rows[i].label),64,rows[i].y+(i==5 and 12 or 4),value) end
  centre(g,name(g,lists[1],f.order),192,4,value)
  centre(g,name(g,lists[2],f.letter),192,28,value)
  types(g,f)
  centre(g,name(g,lists[4],f.color),192,76,value)
  centre(g,g.text:get(bank,20),192,148,value)
  lg.setColor(1,1,1)
  if f.shape then a.shapes[f.shape](192,116) end
end

local function chooser(g,a)
  local l,f=g.dex.list,g.dex.filters
  local kind=l.kind
  labels(a.lists[kind])
  centre(g,g.text:get(bank,rows[g.dex.row].label),64,64,value)
  if kind.field=="shape" then
    love.graphics.setColor(1,1,1)
    if f.shape then a.shapes[f.shape](64,104) end
  else
    centre(g,name(g,kind,f[kind.field]),64,88,value)
    if kind.field=="type1" then centre(g,name(g,kind,f.type2),64,112,value) end
  end
  love.graphics.setColor(1,1,1)
  list(g,a,0)
  if kind.count>kind.shown then
    a.cells[1](252,84)
    a.cells[0](252,12+floor(144*(top(g,l)-1)/(kind.count-kind.shown)))
  end
end

local function footer(g,a)
  local v=g.dex
  local y,run=Search.away(g,v.at),v.page=="run"
  love.graphics.setColor(1,1,1)
  love.graphics.draw(a.footer,0,y)
  if v.page=="list" then
    local l=v.list
    if l.kind.count>l.kind.shown then
      local lit=l.blink and blinks(frames(g,l.blink.at)) and l.blink.by
      a.buttons[lit==-1 and 12 or l.cursor==1 and 18 or 4](188,168)
      a.buttons[lit==1 and 13 or l.cursor==l.kind.count and 19 or 5](208,168)
    end
  elseif run then
    a.buttons[Ready.has(g.player,Ready.search) and 21 or 22](188,172+y)
    a.buttons[14](208,168+y)
  else
    Ready.box(g,Ready.search,188,172+y)
    a.buttons[pressed(g,"close") and 8 or 0](208,168+y)
  end
  a.buttons[run and 15 or pressed(g,"back") and 9 or 1](232,168+y)
end

function Search.draw(g)
  local lg,v=love.graphics,g.dex
  local a=g.dexSearch or load(g)
  lg.setColor(1,1,1)
  if v.leave then return footer(g,a) end
  ground(g,a.lower)
  if v.page=="list" then chooser(g,a) else main(g,a) end
  footer(g,a)
  if v.run then
    a.bar(8+2*v.run.step,168)
    lg.draw(a.frame,0,136)
    centre(g,g.text:get(bank,not v.run.ended and 11 or #v.run.found>0 and 9 or 10),128,144,scan)
  end
end

return Search
