-- The Ready button's list, overlay 21 0x021c4f7c. Save block 0x36 keeps up
-- to 25 numbers in the order of the list, and text bank 173 names them.
local Art=require("src.core.game4.UiArt")
local Services=require("src.core.game5.menu.Services")
local Inventory=require("src.core.game5.Inventory")
local DSMenus=require("src.mods.DSMenus")
local Ready={limit=25,over=true,quiet=true,items={[450]=0,[442]=1,[465]=2,[447]=4,[471]=5,[466]=6},summary=7,bag=10,dex=15,card=21,options=24}
local floor,min,max=math.floor,math.min,math.max
local path="a/1/2/8"
local missing="Missing or damaged Ready button data. Please re-import Black."
local held={}
for item,id in pairs(Ready.items) do held[id]=item end

function Ready.valid(list)
  if type(list)~="table" then return false end
  local n,seen=0,{}
  for k,id in pairs(list) do
    if type(k)~="number" or k%1~=0 or k<1 or k>Ready.limit or type(id)~="number" or id%1~=0
      or id<0 or id>=Ready.limit or seen[id] then return false end
    n,seen[id]=n+1,true
  end
  return n==#list
end

local function find(p,id)
  for i,v in ipairs(p.ready or {}) do if v==id then return i end end
end

function Ready.has(p,id) return find(p,id)~=nil end

function Ready.toggle(p,id)
  local i=find(p,id)
  if i then
    table.remove(p.ready,i)
    if #p.ready==0 then p.ready=nil end
  else
    p.ready=p.ready or {}
    p.ready[#p.ready+1]=id
  end
end

-- The number of the page or item under the cursor in the Bag.
function Ready.bagRow(g)
  local id=g.items[g.cursor]
  if not id then return g.bagPocket and Ready.bag+g.bagPocket end
  local page=Inventory.info(g.cart,id).pocket
  if page==4 then return Ready.items[id] end
  return Ready.bag+page
end

-- The box in the footer of a screen, a/0/8/3 cells 6 and 7.
function Ready.box(g,id,x,y)
  g.readyBox=g.readyBox or {[false]=Art.cell(g.cart,"a/0/8/3",20,21,6,19),
    [true]=Art.cell(g.cart,"a/0/8/3",20,21,7,19)}
  love.graphics.setColor(1,1,1)
  g.readyBox[Ready.has(g.player,id)](x,y)
end

-- Overlay 21 0x021c5440. Five rows fit. The cursor stops one row from
-- either edge while there is more to show.
local function follow(s,count)
  local row=s.index-1
  if row-s.top>3 then s.top=row-3 elseif row-s.top<1 then s.top=row-1 end
  s.top=max(0,min(max(0,count-5),s.top))
end

local function reorder(g,s,key)
  local list=g.player.ready
  if key=="up" then s.line=s.line==0 and #list or s.line-1
  elseif key=="down" then s.line=s.line==#list and 0 or s.line+1
  elseif key=="b" then s.line=nil return
  else
    local id=table.remove(list,s.index)
    local at=s.line<s.index and s.line+1 or s.line
    table.insert(list,at,id)
    s.index,s.line=at,nil
    g.audio:effect(0x54c)
    return follow(s,#list)
  end
  g.audio:effect(0x548)
  if s.line<s.top then s.top=s.line elseif s.line>s.top+5 then s.top=s.line-5 end
end

function Ready.press(g,key)
  local s,list=g.service,g.player.ready
  if s.line then
    if key~="left" and key~="right" and key~="start" then reorder(g,s,key) end
    return
  end
  if key=="up" then s.index=(s.index-2)%#list+1
  elseif key=="down" then s.index=s.index%#list+1
  elseif key=="select" then
    s.line=s.index-1
    g.audio:effect(0x54c)
    return
  elseif key=="a" or key=="y" then
    g.audio:effect(0x54c)
    return g:resume(list[s.index])
  elseif key=="b" or key=="start" then
    g.audio:effect(0x551)
    return g:resume()
  else return end
  g.audio:effect(0x548)
  follow(s,#list)
end

function Ready.tap(g,x,y)
  local s=g.service
  if y<88 or x<8 or x>=248 then return Ready.press(g,"b") end
  if y<100 then return Ready.press(g,"select") end
  local row=s.top+floor((y-104)/16)+1
  if y<104 or not g.player.ready[row] then return end
  if s.line then s.line=row-1 return reorder(g,s,"a") end
  if s.index==row then return Ready.press(g,"a") end
  s.index=row
  g.audio:effect(0x548)
end

-- Text colors 0, 1 and 2 of palette member 6 in the list.
local ink={[0]={color={245/255,245/255,245/255},shadow={128/255,128/255,128/255}},
  {color={192/255,0,0},shadow={107/255,21/255,21/255}},
  {color={21/255,21/255,245/255},shadow={11/255,21/255,96/255}}}

local function line(g,id,y,active)
  local x=21
  for tag,part in ("{ff00:0}"..g.text:get(173,id)):gmatch("{ff00:(%d)}([^{]*)") do
    local tint=tonumber(tag)
    if active and tint==2 then tint=0 end
    g.font:draw(part,x,y,ink[tint])
    x=x+g.font:width(part)
  end
end

-- The panel covers three quarters of the field behind it.
function Ready.draw(g)
  local lg,s,list=love.graphics,g.service,g.player.ready
  local a=g.readyArt
  if not a then
    a={panel=Art.screen(g.cart,path,5,7,6),line=Art.cell(g.cart,path,3,2,0,4,nil,2),
      arrow=Art.cell(g.cart,path,3,2,1,4,nil,2),
      canvas=lg.newCanvas(256,192,{dpiscale=1})}
    a.canvas:setFilter("nearest","nearest")
    g.readyArt=a
  end
  lg.push("all")
  lg.reset()
  lg.setCanvas(a.canvas)
  lg.clear(0,0,0,0)
  lg.draw(a.panel)
  lg.setScissor(8,97,240,95)
  lg.setColor(0,0,200/255)
  lg.rectangle("fill",8,104+16*(s.index-1-s.top),240,16)
  for i=max(1,s.top),min(#list,s.top+6) do
    lg.setColor(1,1,1)
    line(g,list[i],104+16*(i-1-s.top),i==s.index)
  end
  lg.pop()
  -- It slides in over four ticks.
  local y=192-48*min(4,floor((g.time-s.since)*60)+1)
  lg.setColor(1,1,1,0.75)
  lg.draw(a.canvas,0,y)
  lg.setColor(1,1,1)
  if s.line then
    local at=104+16*(s.line-s.top)
    a.line(128,at)
    a.arrow(11,at)
    lg.push()
    lg.translate(245,at)
    lg.scale(-1,1)
    a.arrow(0,0)
    lg.pop()
  end
end

function Ready.release() end

local card={release=function() end}
function card.press(g,key)
  if key=="y" then Ready.toggle(g.player,Ready.card)
  elseif key=="a" or key=="b" or key=="start" then return g:resume() end
end
function card.tap(g,x,y)
  if y<168 then return end
  if x>=172 and x<204 then return card.press(g,"y") end
  if x>=224 then return card.press(g,"b") end
end
function card.draw(g)
  g.menu.game,g.menu.card=g,true
  g.menu:draw(g.player,g.time)
  g.menu.card=false
end

local function run(g,id,useMenu,switchPage)
  local Apps=require("src.core.game5.Apps")
  local item=held[id]
  if item then
    if Inventory.count(g.player,item)==0 then return g:say(g.text:get(18,91)) end
    return DSMenus.useItem(g,nil,item,nil,function(v) return Apps.useItem(g,v,switchPage) end)
  elseif id>=Ready.bag and id<Ready.dex then
    g.bagPage=id-Ready.bag
    return useMenu(g,2)
  elseif id==Ready.dex then return useMenu(g,3)
  elseif id>=Ready.summary and id<Ready.summary+3 then
    local party=g.player.party
    if not party[1] then return end
    switchPage(g)
    require("src.core.game5.menu.Summary").open(g,party[1],{list=party,index=1,page=id-Ready.summary,ready=true})
    return switchPage(g)
  elseif id==Ready.options then return useMenu(g,5)
  elseif id==Ready.card then
    switchPage(g)
    Services.open(g,card,{})
    return switchPage(g)
  end
end

-- Overlay 10 0x0215ff34. One entry is used at once.
function Ready.open(g,useMenu,switchPage)
  local list=g.player.ready
  if not list then return end
  local id=list[1]
  if #list>1 then
    if not pcall(g.cart.archive,g.cart,path) then return g:say(missing) end
    id=Services.open(g,Ready,{index=1,top=0,since=g.time})
  end
  if id then return run(g,id,useMenu,switchPage) end
end

return Ready
