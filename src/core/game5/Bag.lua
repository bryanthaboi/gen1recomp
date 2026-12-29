-- Black's stacked field Bag. Both rendering and touch use the same
-- six-row scroll window in the current pocket.
local Art = require("src.core.game4.UiArt")
local Inventory = require("src.core.game5.Inventory")
local Buttons = require("src.core.game5.menu.Buttons")
local Mail = require("src.core.game5.Mail")
local Ready = require("src.core.game5.menu.Ready")
local Trash = require("src.core.game5.menu.Trash")
local Bag = {}
local path,common = "a/0/8/8","a/0/8/3"
local white = {1,1,1}
local label = {color=white,shadow={0.28,0.28,0.28}}
local center = {color=white,shadow=label.shadow,align="center"}
local ink = {color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}
local names={use=0,trash=1,give=3,cancel=8,check=16}

local function choices(g,id)
  local rows={}
  if g.bagPick then rows[1]="use"
  elseif Mail.is(id) then rows={"check","give"}
  elseif Inventory.usable(g.cart,id) then rows[1]="use" end
  if not g.bagPick and Trash.allowed(g,id) then rows[#rows+1]="trash" end
  rows[#rows+1]="cancel"
  return rows
end

local function window(g)
  local id=g.items[g.cursor]
  if not id then return 0,1,0 end
  local page=Inventory.info(g.cart,id).pocket
  local first,last=g.cursor,g.cursor
  while first>1 and Inventory.info(g.cart,g.items[first-1]).pocket==page do first=first-1 end
  while last<#g.items and Inventory.info(g.cart,g.items[last+1]).pocket==page do last=last+1 end
  first=math.max(first,math.min(g.cursor-2,last-5))
  return page,first,math.min(first+5,last)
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
    checks={[true]=Art.cell(cart,path,31,30,0,32,nil,4),[false]=Art.cell(cart,path,31,30,1,32,nil,4)},
    window=Art.tiles(cart,"a/0/0/5",9,3,3,3),
    buttons=Buttons.new(cart,g.font),parts={},tabs={},items={},frame={},keys={}
  }
  for i=0,9 do
    a.parts[i]=Art.cell(cart,path,blue and 15 or 11,blue and 14 or 10,i,blue and 16 or 12,nil,4)
  end
  for _,i in ipairs({0,1,4,5}) do a.keys[i]=Art.cell(cart,common,20,21,i,19) end
  for page,cell in pairs({[0]=3,[1]=4}) do a.tabs[page]=Art.cell(cart,path,31,30,cell,32,nil,4) end
  for i=0,8 do a.frame[i]=love.graphics.newQuad(i%3*8,math.floor(i/3)*8,8,8,24,24) end
  return a
end

local function upper(g,a,id)
  local lg=love.graphics
  lg.draw(a.upper,0,0)
  if not id or not g.bagDetail then return end
  lg.draw(a.detail,0,0)
  if not a.items[id] then
    local tile,pal=Inventory.icon(g.cart,id)
    a.items[id]=Art.tiles(g.cart,"a/0/2/5",tile,pal,4,4)
  end
  lg.draw(a.items[id],116,64)
  g.font:draw(g.text:get(54,id),128,44,{color=white,align="center",shadow=a.shadow})
  if Inventory.info(g.cart,id).pocket~=4 then
    local count=Inventory.count(g.player,id)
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
  local rows=choices(g,id)
  for i,row in ipairs(rows) do
    a.buttons:draw(g.text:get(3,g.bagPick and row=="use" and 5 or names[row]),152,168-24*(#rows-i),104,
      g.bagDetail==row,row=="cancel")
  end
end

local function lower(g,a,id)
  local lg=love.graphics
  local page,first,last=window(g)
  lg.draw(a.lower,0,0)
  for _,part in ipairs({4,0,3,2,1}) do
    local selected=part==(page+4)%5
    a.parts[part+(selected and 5 or 0)](0,selected and 87 or 80)
  end
  local y=24
  for i=first,last do
    local item=g.items[i]
    lg.setColor(white)
    a.row(140,y)
    if a.tabs[page] then a.tabs[page](116,y) end
    if page==4 and Ready.items[item] then a.checks[Ready.has(g.player,Ready.items[item])](117,y) end
    g.font:draw(g.text:get(54,item),140,y-8,item==id and label or {color={0.7,0.7,0.7}})
    y=y+24
  end
  lg.setColor(white)
  lg.draw(a.footer,0,0)
  a.keys[4](0,168)
  a.keys[5](120,168)
  a.sort(146,176)
  a.checks[Ready.has(g.player,Ready.bag+page)](170,180)
  a.keys[0](192,168)
  a.keys[1](224,168)
  g.font:draw(g.text:get(55,page),72,172,center)
  if id and g.bagDetail and g.mode=="bag" then actions(g,a,id) end
end

function Bag.draw(g,index)
  g.bagList=g.bagList or load(g)
  love.graphics.setColor(white)
  if index==1 then upper(g,g.bagList,g.items[g.cursor])
  else lower(g,g.bagList,g.items[g.cursor]) end
end

-- Apps.open carries out "use", "give", "check" and "trash".
function Bag.act(g,action)
  g.bagAction=action
  return g:resume(g.items[g.cursor])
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
    local rows=choices(g,id)
    if dir then
      for i,row in ipairs(rows) do
        if row==g.bagDetail then
          g.bagDetail=rows[(i-1+dir)%#rows+1]
          return
        end
      end
    elseif key=="a" or key=="b" then
      local row=key=="a" and g.bagDetail
      g.bagDetail=nil
      if row and row~="cancel" then return Bag.act(g,row) end
    end
  elseif dir then g.cursor=(g.cursor-1+dir)%#g.items+1
  elseif key=="a" then g.bagDetail=choices(g,id)[1] end
end

function Bag.tap(g,x,y)
  local id=g.items[g.cursor]
  if g.bagDetail then
    local rows=choices(g,id)
    local row=rows[#rows-math.floor((191-y)/24)]
    if x<152 or not row then return g:press("b") end
    g.bagDetail=row
    return g:press("a")
  end
  if y>=168 then
    if x>=192 then return g:press("b") end
    if x<144 then return g:press(x<72 and "left" or "right") end
    if x>=168 and not g.bagPick then Ready.toggle(g.player,Ready.bag+window(g)) end
    return
  end
  if x<116 then return g:press(x<58 and "left" or "right") end
  if y<12 then return end
  local row=math.floor((y-12)/24)
  local _,first,last=window(g)
  if first+row<=last then
    g.cursor=first+row
    return g:press(x<136 and not g.bagPick and Ready.items[g.items[g.cursor]] and "y" or "a")
  end
end

return Bag
