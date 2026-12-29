local T = require("tests.harness").suite("HeartGold HP bars")
local Widgets = require("src.core.game4.battle.Widgets")

-- Only record the painted pixels. The rest of the track comes from the
-- underlying cartridge artwork and must stay untouched.
local original, ink, rows = love
local function noop() end
love = {graphics={
  setColor=function(color) ink=color end,
  rectangle=function(_,x,y,w,h)
    for row=y,y+h-1 do rows[row]={x,w,ink} end
  end,
}}
local ui = setmetatable({hp={1,2,3,4,5,6,7,8,9,10}}, Widgets)
local function check(hp,total,length,color,fill)
  rows={}
  ui:hpBar(50,42,{hp=hp,maxHp=total},fill)
  local expected={}
  if length>0 then
    expected[42]={50,length,color}
    expected[43]={50,length,color+1}
    expected[44]={50,length,color+1}
  end
  T.same(rows,expected,("HP %s/%d"):format(fill or hp,total))
end
check(19,19,48,5)
check(10,19,25,5)
check(51,100,24,7) -- more than half the HP, exactly half the pixels
check(4,19,10,7)
check(21,101,9,9)
check(1,200,1,9)
check(0,19,0)
check(1,19,24,7,9.875)
check(0,19,0,nil,0.25)
T.eq(Widgets.gender({gender="male"}),0,"male level marker")
T.eq(Widgets.gender({gender=1}),1,"female level marker")
T.eq(Widgets.gender({gender=2}),nil,"genderless level marker")
T.eq(Widgets.gender({species=29,gender=1}),nil,"avoid duplicating the name's symbol")
T.eq(Widgets.gender({species=29,gender=1,nickname="Nina"}),1,"marker beside a nickname")

local rom = os.getenv("HEARTGOLD_ROM")
if rom and rom~="" then
  local f = assert(io.open(rom,"rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  love.image={newImageData=function() return {setPixel=noop,setFilter=noop,release=noop} end}
  local g=love.graphics
  g.getColor=function() return 1,1,1,1 end
  g.draw,g.newQuad,g.newImage=noop,noop,function(data) return data end
  local function roster(panel,x,y,colors,index)
    rows={}
    panel:draw()
    T.check(not rows[y-1] and not rows[y+4],"leave both borders visible")
    for i=0,3 do
      local edge=i==0 or i==3
      T.same(rows[y+i],{x,25,colors[index+(edge and 1 or 0)]},"party HP row "..i)
    end
  end
  local p={starter=155,level=5,hp=10}
  local switch=require("src.core.game4.battle.Panels").new(cart,p,"party")
  local battleColors=Widgets.colors(cart,"a/0/7/1",23)
  roster(switch,64,25,battleColors,9*16+1)
  T.same(rows[168],{16,176,1},"switch prompt fits the frame beside Cancel")
  T.same(switch.partyInk.color,battleColors[9*16+7],"switch name uses the party palette")
  switch.page="summary"
  roster(switch,200,49,battleColors,9*16+1)
  local field=require("src.core.game4.Party").new(cart,p)
  roster(field,64,26,Widgets.colors(cart,"a/0/2/1",16),3*16+9)
end
love=original
T.finish()
