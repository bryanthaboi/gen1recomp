-- Throwing items away from the Bag. Text bank 3 and archive a/0/8/8.
local Art=require("src.core.game4.UiArt")
local Inventory=require("src.core.game5.Inventory")
local Trash={}
local path,common="a/0/8/8","a/0/8/3"
local ink={color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}
local white={color={1,1,1},shadow={0.28,0.28,0.28}}

-- TMs, HMs and Key Items stay.
function Trash.allowed(g,item)
  local info=Inventory.info(g.cart,item)
  return info~=nil and not info.machine and info.pocket~=4
end

local function message(g,id,item,n)
  return g.battle:msg(3,id,g.text:get(n==1 and 54 or 280,item),n)
end

-- The question about the amount names more than one if there is only one.
local function question(g,item) return g.battle:msg(3,53,g.text:get(280,item)) end

function Trash.draw(g)
  local s=g.service
  local a,lg=s.art,love.graphics
  if not a then
    a={panel=Art.screen(g.cart,path,33,35,34,{width=136,height=48}),
      buttons=require("src.core.game5.menu.Buttons").new(g.cart,g.font)}
    for i=1,3 do a[i]=Art.cell(g.cart,common,20,21,i,19) end
    s.art=a
  end
  if s.behind then s.behind(2) end
  lg.setColor(0,0,0,0.5)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1)
  require("src.core.game5.View").frame(g,0,0,256,48)
  g.font:draw(s.text,8,8,ink)
  lg.setColor(1,1,1)
  if s.step=="amount" then
    lg.draw(a.panel,128,96)
    a[3](232,96)
    a[2](232,120)
    a[1](224,168)
    g.font:draw(g.battle:msg(17,10,s.n),136,104,white)
  elseif s.step=="sure" then
    a.buttons:draw(g.text:get(430,22,true),192,48,64,s.yes)
    a.buttons:draw(g.text:get(430,23,true),192,72,64,not s.yes)
  end
end

function Trash.upper(g)
  if g.service.behind then g.service.behind(1) end
end

function Trash.release(s)
  if s.art and s.art.panel.release then s.art.panel:release() end
  s.art=nil
end

local function change(g,s,by)
  s.n=s.n+by
  if s.n>s.most then s.n=1 elseif s.n<1 then s.n=s.most end
  g.audio:effect(0x548)
end

local steps={up=1,down=-1,right=10,left=-10}

function Trash.press(g,key)
  local s=g.service
  if s.step=="amount" then
    if steps[key] then
      if s.most>1 then change(g,s,steps[key]) end
    elseif key=="a" then
      g.audio:effect(0x54d)
      s.step,s.yes,s.text="sure",true,message(g,55,s.item,s.n)
    elseif key=="b" then
      g.audio:effect(0x551)
      g:resume()
    end
  elseif s.step=="sure" then
    if key=="up" or key=="down" then
      s.yes=not s.yes
      g.audio:effect(0x548)
    elseif key=="a" and s.yes then
      g.audio:effect(0x54d)
      s.step,s.text="done",message(g,54,s.item,s.n)
    elseif key=="a" or key=="b" then
      g.audio:effect(0x551)
      g:resume()
    end
  elseif key=="a" or key=="b" then g:resume(Inventory.remove(g.player,s.item,s.n) and s.n or nil) end
end

function Trash.tap(g,x,y)
  local s=g.service
  if s.step=="amount" then
    if y>=168 and x>=224 then return Trash.press(g,"b") end
    if x>=232 and y>=96 and y<144 then return Trash.press(g,y<120 and "up" or "down") end
    if x>=128 and y>=96 and y<144 then return Trash.press(g,"a") end
  elseif s.step=="sure" then
    if x<192 or y<48 or y>=96 then return end
    s.yes=y<72
    return Trash.press(g,"a")
  else return Trash.press(g,"a") end
end

-- Asks how many to throw away and does it. Returns the amount, or nothing.
-- behind(index) draws the Bag below on each screen.
function Trash.run(g,item,behind)
  if not Trash.allowed(g,item) then return end
  local most=Inventory.count(g.player,item)
  if most<1 then return end
  return require("src.core.game5.menu.Services").open(g,Trash,
    {item=item,most=most,n=1,step="amount",text=question(g,item),behind=behind})
end

return Trash
