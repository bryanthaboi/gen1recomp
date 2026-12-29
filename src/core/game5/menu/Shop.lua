-- The buying screen of Black's shops, overlay 21 0x021b3258. Graphics are
-- a/0/5/4 and its lines are in story bank 423.
local Art=require("src.core.game4.UiArt")
local Box=require("src.core.game5.menu.Box")
local Inventory=require("src.core.game5.Inventory")
local Shop={over=true}
local path,bank="a/0/5/4",423
local shown,most=7,99
local BALL,PREMIER=4,12
local white={color={1,1,1},shadow={0.53,0.53,0.53}}
local list={color={8/31,12/31,16/31},shadow={13/31,20/31,23/31}}
local soft={color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}

local function line(g,id,...)
  local slots={...}
  return (g.text:get(bank,id,true):gsub("{be05:%d+}",""):gsub("{be01:0}\n?","\f")
    :gsub("{%x+:(%d+)}",function(n) return tostring(assert(slots[tonumber(n)+1])) end))
end

local function art(g)
  local a=g.shopArt
  if a then return a end
  a={back=Art.screen(g.cart,path,0,2,1),bar=Art.cell(g.cart,path,7,8,0,10,nil,2),
    arrows={Art.cell(g.cart,path,4,5,2,10,nil,2),Art.cell(g.cart,path,4,5,3,10,nil,2)},items={}}
  g.shopArt=a
  return a
end

local function wallet(g,s) return s.points and s.points.points or g.player.money end

local function price(g,s,id) return s.prices[id] or Inventory.info(g.cart,id).price end

local function machine(g,id) return Inventory.info(g.cart,id).machine end

-- Numbers keep the width of all their digits.
local function sum(g,id,n,digits,x,y,style)
  local before,after=g.text:get(bank,id,true):match("^(.-){.-}(.*)$")
  local text=tostring(n)
  g.font:draw(before,x,y,style)
  g.font:draw(text..after,x+g.font:width(before)+(digits-#text)*g.font:width("0"),y,style)
end

local function open(g,s)
  s.rows={}
  for i,id in ipairs(s.items) do
    local move=machine(g,id)
    s.rows[i]=move and line(g,29,Shop.number(id),g.battle:move(move).name) or g.text:get(54,id)
  end
  s.rows[#s.rows+1]=line(g,11)
end

-- TM01 to TM92 are items 328 to 419, TM93 to TM95 items 618 to 620.
function Shop.number(id) return id>=618 and id-525 or id-327 end

local function message(g,s)
  local View=require("src.core.game5.View")
  View.frame(g,0,144,256,48)
  local rate=({15,30,120})[g.player.speed]
  local printed=math.floor(s.age*rate)
  View.lines(g,s.lines,8,152,printed)
  if s.stage=="tell" and s.wait and printed>=s.length then
    love.graphics.draw(g.arrow,240,176+math.floor(1.5*math.sin(6*g.time)))
  end
end

function Shop.draw(g)
  local s,a,lg=g.service,art(g),love.graphics
  local frame=require("src.core.game5.View").frame
  lg.setColor(1,1,1)
  lg.draw(a.back,0,0)
  g.font:draw(line(g,20),8,8,white)
  if s.points then sum(g,22,wallet(g,s),4,8,24,white)
  else sum(g,21,wallet(g,s),7,16,16,white) end
  local top=Box.first(s)
  a.bar(172,16*(s.index-top)+22)
  for i=top,math.min(#s.rows,top+shown-1) do
    local y=16*(i-top+1)
    g.font:draw(s.rows[i],96,y,list)
    local id=s.items[i]
    if id then
      local text=machine(g,id) and Inventory.count(g.player,id)>0 and line(g,14)
        or line(g,s.points and 13 or 12,Shop.number(id),price(g,s,id))
      g.font:draw(text,248,y,{color=list.color,shadow=list.shadow,align="right"})
    end
  end
  lg.setColor(1,1,1)
  local id=s.items[s.index]
  if id then
    if not a.items[id] then
      local tile,palette=Inventory.icon(g.cart,id)
      a.items[id]=Art.tiles(g.cart,"a/0/2/5",tile,palette,4,4)
    end
    lg.draw(a.items[id],5,156)
    g.font:draw(g.text:get(53,id),40,144,{color=white.color,shadow=white.shadow,spacing=16})
  end
  if s.stage=="list" then return end
  if s.stage=="amount" or s.last then
    frame(g,0,112,136,32)
    g.font:draw(line(g,23,Inventory.count(g.player,id)),8,120,soft)
  end
  message(g,s)
  if s.stage=="amount" then
    frame(g,136,112,120,32)
    g.font:draw(line(g,24,s.count),144,120,soft)
    sum(g,s.points and 26 or 25,s.count*price(g,s,id),7,s.points and 173 or 179,120,soft)
    lg.setColor(1,1,1)
    a.arrows[math.floor(g.time*60/16)%2+1](224,128)
  elseif s.stage=="sure" and s.asked then
    Box.yesNo(g,184,96,{g.text:get(430,22,true),g.text:get(430,23,true)},s.no and 2 or 1)
  end
end

function Shop.upper() end

local function count(text) return select(2,text:gsub("[^\128-\191]","")) end

-- Prints a line page by page. wait asks for a button after the last one.
local function say(g,s,stage,text,wait)
  s.stage,s.wait,s.asked,s.no,s.pages=stage,wait,nil,nil,{}
  for page in (text:gsub("\f$","").."\f"):gmatch("(.-)\f") do s.pages[#s.pages+1]=page end
  s.page=0
  Shop.turn(g,s)
end

function Shop.turn(g,s)
  s.page=s.page+1
  s.lines=g.font:wrap(s.pages[s.page],240)
  s.length,s.age=count(table.concat(s.lines)),0
end

local function browse(s) s.stage,s.last,s.lines=nil,nil,nil s.stage="list" end

local function name(g,id,n)
  return g.text:get(n and n>1 and 280 or 54,id)
end

local function confirm(g,s)
  local id=s.items[s.index]
  local total=price(g,s,id)*s.count
  local move=machine(g,id)
  local text
  if move then text=line(g,s.points and 8 or 7,Shop.number(id),g.battle:move(move).name,total)
  else text=line(g,s.points and 6 or 5,name(g,id),s.count,total) end
  say(g,s,"sure",text)
end

-- Overlay 21 0x021b3370
local function choose(g,s,id)
  local held,cost,have=Inventory.count(g.player,id),price(g,s,id),wallet(g,s)
  local room=(machine(g,id) and 1 or 999)-held
  s.count=1
  if room<1 then return say(g,s,"tell",line(g,10),true) end
  if have<cost then return say(g,s,"tell",line(g,s.points and 16 or 3),true) end
  s.last=have<2*cost and not machine(g,id)
  if have<2*cost or machine(g,id) then return confirm(g,s) end
  s.most=math.min(most,math.floor(have/cost),room)
  return say(g,s,"count",line(g,4,name(g,id)))
end

local function buy(g,s)
  local id=s.items[s.index]
  g.audio:effect(0x655)
  assert(Inventory.buy(g.cart,g.player,id,s.count,s.prices[id],s.points))
  s.bonus,s.last=id==BALL and s.count>=10,nil
  say(g,s,"tell",line(g,9,name(g,id,s.count),g.text:get(55,Inventory.info(g.cart,id).pocket)),true)
end

function Shop.update(g,dt)
  local s=g.service
  if not s.lines or s.stage=="amount" then return end
  s.age=s.age+dt
  if s.age*({15,30,120})[g.player.speed]<s.length then return end
  if s.stage=="count" then s.stage="amount" s.age=1000
  elseif s.stage=="sure" and s.page<#s.pages then Shop.turn(g,s)
  elseif s.stage=="sure" then s.asked=true end
end

local steps={up=1,down=-1,right=10,left=-10}

function Shop.press(g,key)
  local s=g.service
  if s.stage=="list" then
    if key=="b" or key=="a" and s.index==#s.rows then
      g.audio:effect(key=="b" and 0x551 or 0x54c)
      return g:resume()
    elseif key=="a" then
      g.audio:effect(0x54c)
      return choose(g,s,s.items[s.index])
    end
    local before=s.index
    Box.press(g,s,key)
    if s.index~=before then g.audio:effect(0x548) end
  elseif s.stage=="amount" then
    if key=="a" then
      g.audio:effect(0x54c)
      return confirm(g,s)
    elseif key=="b" then
      g.audio:effect(0x551)
      return browse(s)
    elseif steps[key] then
      local n=s.count+steps[key]
      if steps[key]==1 and n>s.most then n=1
      elseif steps[key]==-1 and n<1 then n=s.most end
      n=math.max(1,math.min(s.most,n))
      if n~=s.count then g.audio:effect(0x548) end
      s.count=n
    end
  elseif key=="a" or key=="b" or s.asked then
    if s.asked then
      if key=="up" or key=="down" then
        if s.no~=(key=="down") then g.audio:effect(0x548) end
        s.no=key=="down"
      elseif key=="b" or key=="a" and s.no then
        g.audio:effect(key=="b" and 0x551 or 0x54c)
        browse(s)
      elseif key=="a" then
        buy(g,s)
      end
      return
    end
    if s.age*({15,30,120})[g.player.speed]<s.length then s.age=1000 return end
    if s.stage~="tell" then return end
    g.audio:effect(0x547)
    if s.page<#s.pages then return Shop.turn(g,s) end
    if s.bonus then
      s.bonus=nil
      Inventory.add(g.player,PREMIER,1)
      return say(g,s,"tell",line(g,15),true)
    end
    browse(s)
  end
end

function Shop.tap(g,x,y)
  local s=g.service
  if s.stage=="list" then
    if x<88 then return end
    local row=math.floor(y/16)-1
    local i=row+Box.first(s)
    if row<0 or row>=shown or not s.rows[i] then return end
    if i~=s.index then
      s.index=i
      return g.audio:effect(0x548)
    end
  elseif s.asked then
    if x<184 or y<96 or y>=144 then return end
    s.no=y>=120
  elseif s.stage=="amount" and x>=136 and y>=104 and y<152 then
    return Shop.press(g,y<128 and "up" or "down")
  end
  return Shop.press(g,"a")
end

function Shop.release() end

-- items with optional prices and a Battle Points record.
function Shop.run(g,offer)
  local s={items=offer.items,prices=offer.prices or {},points=offer.points,index=1,top=1,stage="list",pageJump=true}
  open(g,s)
  return require("src.core.game5.menu.Services").open(g,Shop,s)
end

return Shop
