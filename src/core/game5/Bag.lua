-- Black's stacked field Bag. Keep the route inventory in Game5 and
-- group the items in the current pocket for display on the touch screen.
local Art = require("src.core.game4.UiArt")
local Buttons = require("src.core.game5.menu.Buttons")
local Bag = {}
local path,common = "a/0/8/8","a/0/8/3"
local icons = {[4]={8,9},[17]={24,25},[442]={439,440},[621]={825,999},[626]={825,826}}
local white = {1,1,1}
local label = {color=white,shadow={0.28,0.28,0.28}}
local center = {color=white,shadow=label.shadow,align="center"}
local ink = {color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}
local function pocket(id)
  return id==17 and 1 or (not id or id==4) and 0 or 4
end

local function load(g)
  local cart,blue=g.cart,g.player.gender=="boy"
  local a={
    upper=Art.screen(cart,path,6,7,8,{opaque=true,bank=blue and -1 or 0}),
    detail=Art.screen(cart,path,17,23,8,{bank=blue and -1 or 0}),
    shadow=blue and {0.06,0.22,0.5} or {0.62,0.1,0.19},
    lower=Art.screen(cart,path,blue and 3 or 0,blue and 5 or 2,blue and 4 or 1,{opaque=true}),
    footer=Art.screen(cart,common,28,29,27),
    row=Art.cell(cart,path,20,19,0,blue and 22 or 21,nil,4),
    sort=Art.cell(cart,path,38,37,4,39,nil,4),
    check=Art.cell(cart,path,31,30,1,32,nil,4),
    window=Art.tiles(cart,"a/0/0/5",9,3,3,3),
    buttons=Buttons.new(cart,g.font),parts={},tabs={},items={},frame={},keys={}
  }
  for i=0,9 do
    a.parts[i]=Art.cell(cart,path,blue and 15 or 11,blue and 14 or 10,i,blue and 16 or 12,nil,4)
  end
  for _,i in ipairs({0,1,4,5}) do a.keys[i]=Art.cell(cart,common,20,21,i,19) end
  for page,cell in pairs({[0]=3,[1]=4,[4]=5}) do a.tabs[page]=Art.cell(cart,path,31,30,cell,32,nil,4) end
  for i=0,8 do a.frame[i]=love.graphics.newQuad(i%3*8,math.floor(i/3)*8,8,8,24,24) end
  return a
end

local function upper(g,a,id)
  local lg=love.graphics
  lg.draw(a.upper,0,0)
  if not id or not g.bagDetail then return end
  lg.draw(a.detail,0,0)
  local pair=icons[id]
  a.items[id]=a.items[id] or Art.tiles(g.cart,"a/0/2/5",pair[1],pair[2],4,4)
  lg.draw(a.items[id],116,64)
  g.font:draw(g.text:get(54,id),128,44,{color=white,align="center",shadow=a.shadow})
  if id==4 or id==17 then
    local count=id==4 and g.player.balls or g.player.potions
    g.font:draw(g.battle:msg(17,10,count),160,68,{color=white,shadow=a.shadow})
  end
  g.font:draw(g.text:get(53,id),16,100,{color=white,spacing=16,shadow=a.shadow})
end

local function actions(g,a,id)
  local lg=love.graphics
  lg.setColor(0,0,0,0.5)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(white)
  for i=0,8 do
    local col,row=i%3,math.floor(i/3)
    lg.draw(a.window,a.frame[i],col==2 and 248 or 8*col,row==2 and 40 or row*8,
      0,col==1 and 30 or 1,row==1 and 4 or 1)
  end
  g.font:draw(g.battle:msg(3,43,g.text:get(54,id)),8,8,ink)
  if id==17 then a.buttons:draw(g.text:get(3,0),152,144,104,g.bagDetail=="use") end
  a.buttons:draw(g.text:get(3,8),152,168,104,id==17 and g.bagDetail=="cancel",true)
end

local function lower(g,a,id)
  local lg=love.graphics
  local page=pocket(id)
  lg.draw(a.lower,0,0)
  for _,part in ipairs({4,0,3,2,1}) do
    local selected=part==(page==0 and 4 or page==1 and 0 or 3)
    a.parts[part+(selected and 5 or 0)](0,selected and 87 or 80)
  end
  local y=24
  for _,item in ipairs(g.items) do
    if pocket(item)==page then
      lg.setColor(white)
      a.row(140,y)
      a.tabs[page](116,y)
      g.font:draw(g.text:get(54,item),140,y-8,item==id and label or {color={0.7,0.7,0.7}})
      y=y+24
    end
  end
  lg.setColor(white)
  lg.draw(a.footer,0,0)
  a.keys[4](0,168)
  a.keys[5](120,168)
  a.sort(146,176)
  a.check(170,180)
  a.keys[0](192,168)
  a.keys[1](224,168)
  g.font:draw(g.text:get(55,page),72,172,center)
  if id and g.bagDetail then actions(g,a,id) end
end

function Bag.draw(g,index)
  g.bagList=g.bagList or load(g)
  love.graphics.setColor(white)
  if index==1 then upper(g,g.bagList,g.items[g.cursor])
  else lower(g,g.bagList,g.items[g.cursor]) end
end

function Bag.press(g,key)
  local id=g.items[g.cursor]
  local dir=(key=="left" or key=="up") and -1 or (key=="right" or key=="down") and 1
  if key=="start" or key=="b" and not g.bagDetail then
    g.bagDetail=nil
    return g:resume()
  end
  if not id then return end
  if g.bagDetail then
    if dir and id==17 then
      g.bagDetail=g.bagDetail=="use" and "cancel" or "use"
    elseif key=="a" or key=="b" then
      local use=key=="a" and id==17 and g.bagDetail=="use"
      g.bagDetail=nil
      if use then return g:resume(17) end
    end
  elseif dir then g.cursor=(g.cursor-1+dir)%#g.items+1
  elseif key=="a" then g.bagDetail=id==17 and "use" or "cancel" end
end

function Bag.tap(g,x,y)
  local id=g.items[g.cursor]
  if g.bagDetail then
    if x>=152 and y>=144 and y<168 and id==17 then
      g.bagDetail="use"
      return g:press("a")
    end
    return g:press("b")
  end
  if y>=168 then
    if x>=192 then return g:press("b") end
    if x<144 then return g:press(x<72 and "left" or "right") end
    return
  end
  if x<116 then return g:press(x<58 and "left" or "right") end
  if y<12 then return end
  local row=math.floor((y-12)/24)
  for i,item in ipairs(g.items) do
    if pocket(item)==pocket(id) then
      if row==0 then g.cursor=i return g:press("a") end
      row=row-1
    end
  end
end

return Bag
