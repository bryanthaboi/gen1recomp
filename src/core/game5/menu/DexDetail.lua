-- The Pokédex pages, overlay 208. Art a/1/5/9, text banks 234 to 275.
local Art=require("src.core.game4.UiArt")
local Ready=require("src.core.game5.menu.Ready")
local Services=require("src.core.game5.menu.Services")
local Detail={quiet=true,path="a/1/5/9"}
local common="a/0/8/3"
local floor,min=math.floor,math.min
local TURN,BACK,CLOSE=0x54a,0x551,0x556

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local light={color=rgb(255,255,255),shadow=rgb(115,115,115),spacing=16}

-- 0x021be504
local pages={
  {name="info",ready=17,cell=1,x=48,row=0},
  {name="area",ready=18,cell=3,x=80,row=2},
  {name="cry",ready=19,cell=5,x=112,row=1},
  {name="forms",ready=20,cell=7,x=144,row=3},
}
Detail.pages=pages

function Detail.glow(time) return (math.cos(time*60*math.pi/32)+1)/2 end

function Detail.put(g,text,x,y,look,align)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,spacing=16,align=align})
end

local function load(g)
  local cart=g.cart
  local a={cells={},images={},footer=Art.screen(cart,common,28,29,27)}
  g.dexArt=a
  function a.screen(tiles,map,pal,x,y,opts)
    local key=map..":"..pal..":"..(opts and opts.bank or "")
    a.images[key]=a.images[key] or Art.screen(cart,Detail.path,tiles,map,pal,opts)
    love.graphics.draw(a.images[key],x or 0,y or 0)
  end
  function a.image(key,make)
    a.images[key]=a.images[key] or make()
    return a.images[key]
  end
  function a.slide(image,y)
    local x=-floor(g.time*15)%256-256
    for i=0,1 do love.graphics.draw(image,x+256*i,y or 0) end
  end
  function a.wall(row)
    a.slide(a.image("wall",function() return Art.screen(cart,Detail.path,12,36,2) end))
    a.slide(a.image("wall"..row,function()
      return Art.screen(cart,Detail.path,12,36,2,{height=168,bank=2-row})
    end))
  end
  function a.floor(map,row)
    a.slide(a.image("floor"..map,function() return Art.screen(cart,Detail.path,11,map,1) end))
    a.slide(a.image("strip"..map,function()
      return Art.screen(cart,Detail.path,11,map,1,{height=16,bank=-row})
    end))
  end
  function a.cell(path,tiles,cells,index,pal,x,y,bank,stride)
    local key=path..":"..tiles..":"..index..":"..(bank or "")
    a.cells[key]=a.cells[key] or Art.cell(cart,path,tiles,cells,index,pal,bank,stride)
    a.cells[key](x,y)
  end
  -- 0x021be20c
  function a.button(cell,x,y,chosen)
    if not chosen then return a.cell(Detail.path,13,27,cell,3,x,y,nil,4) end
    a.cell(Detail.path,13,27,cell,3,x,y,1,4)
    love.graphics.setColor(1,1,1,Detail.glow(g.time))
    a.cell(Detail.path,13,27,cell,3,x,y,3,4)
    love.graphics.setColor(1,1,1)
  end
  return a
end

function Detail.art(g) return g.dexArt or load(g) end

local function id(s) return s.list[s.index] end
Detail.species=id

local function wide(g) return g.player.dexUpgrade and 0 or 1 end

local function buttonX(g,i) return pages[i].x+wide(g)*8*i end

local function available(g,i)
  return pages[i].module~=nil and (i<4 or g.player.dexUpgrade==true)
end

local function page(g,s) return pages[s.page].module end

local function enter(g,s,fresh)
  s.at=g.time
  if page(g,s).enter then page(g,s).enter(g,s,fresh) end
end

local function turn(g,s,to)
  if to==s.page then return end
  s.page=to
  g.audio:effect(TURN)
  enter(g,s,true)
end

-- 0x021bc3cc, 0x021bc40c
local function step(g,s,by)
  local at=s.index
  repeat at=(at-1+by)%#s.list+1 until at==s.index or g.player.seen[tostring(s.list[at])]
      and not (page(g,s).skip and page(g,s).skip(g,s,s.list[at]))
  if at==s.index then return end
  s.index=at
  g.audio:effect(TURN)
  enter(g,s)
end

function Detail.press(g,key)
  local s=g.service
  if page(g,s).press and page(g,s).press(g,s,key) then return end
  if key=="b" then g.audio:effect(BACK) return g:resume("back") end
  if key=="x" then g.audio:effect(CLOSE) return g:resume("close") end
  if key=="y" then g.audio:effect(TURN) return Ready.toggle(g.player,pages[s.page].ready) end
  if key=="up" then return step(g,s,-1) end
  if key=="down" then return step(g,s,1) end
  if key=="left" or key=="right" then
    local to,by=s.page,key=="left" and -1 or 1
    repeat to=(to-1+by)%4+1 until available(g,to)
    return turn(g,s,to)
  end
end

-- 0x021c8440
function Detail.tap(g,x,y)
  local s=g.service
  if page(g,s).tap and page(g,s).tap(g,s,x,y) then return end
  if y<168 then return end
  if x>=232 then return Detail.press(g,"b") end
  if x>=208 then return Detail.press(g,"x") end
  if x>=184 then return Detail.press(g,"y") end
  for i=1,4 do
    if available(g,i) and x>=buttonX(g,i) and x<buttonX(g,i)+32 then return turn(g,s,i) end
  end
  if x<24 then return Detail.press(g,"up") end
  if x<48 then return Detail.press(g,"down") end
end

function Detail.drag(g,x,y)
  local s=g.service
  if page(g,s).drag then page(g,s).drag(g,s,x,y) end
end

function Detail.lift(g)
  local s=g.service
  if page(g,s).lift then page(g,s).lift(g,s) end
end

function Detail.update(g,dt,held)
  local s=g.service
  if page(g,s).update then page(g,s).update(g,s,dt,held) end
end

-- 0x021bc46c
local function veil(g,s,ground)
  local shown=min(8,floor((g.time-s.at)*60+1e-6))/8
  if shown>=1 then return end
  love.graphics.setColor(1,1,1,1-shown)
  ground()
  love.graphics.setColor(1,1,1)
end

function Detail.header(g,s,a)
  a.screen(14,37,4,0,0,{height=24,bank=1-pages[s.page].row})
  Detail.put(g,g.text:get(234,page(g,s).title and page(g,s).title(s) or 177+s.page),24,5,light)
end

function Detail.footer(g,s,a)
  if page(g,s).footer and page(g,s).footer(g,s,a) then return end
  love.graphics.draw(a.footer)
  a.cell(common,20,21,3,19,0,168)
  a.cell(common,20,21,2,19,24,168)
  for i=1,4 do
    if available(g,i) then a.button(pages[i].cell,buttonX(g,i),168,i==s.page) end
  end
  Ready.box(g,pages[s.page].ready,184,172)
  a.cell(common,20,21,0,19,208,168)
  a.cell(common,20,21,1,19,232,168)
end

local function both(g,s,upper)
  local a=Detail.art(g)
  love.graphics.setColor(1,1,1)
  local view=page(g,s)
  local ground=function() view.ground(g,s,a,upper) end
  ground()
  view.draw(g,s,a,upper)
  veil(g,s,ground)
  if upper then return Detail.header(g,s,a) end
  Detail.footer(g,s,a)
  if view.over then view.over(g,s,a) end
end

function Detail.upper(g) return both(g,g.service,true) end

function Detail.draw(g) return both(g,g.service,false) end

function Detail.release() end

function Detail.open(g,list,index,first)
  for _,path in ipairs({"a/1/7/8","a/0/9/8","a/1/6/7","a/2/3/3"}) do
    if not pcall(g.cart.archive,g.cart,path) then
      g:say("Missing or damaged Pokédex data. Please re-import Black.")
      return index,"back"
    end
  end
  local s={list=list,index=index,page=first and available(g,first) and first or 1,at=g.time}
  enter(g,s,true)
  local action=Services.open(g,Detail,s)
  return s.index,action
end

pages[1].module=require("src.core.game5.menu.DexInfo")
pages[2].module=require("src.core.game5.menu.DexArea")
pages[3].module=require("src.core.game5.menu.DexCry")
pages[4].module=require("src.core.game5.menu.DexForms")

return Detail
