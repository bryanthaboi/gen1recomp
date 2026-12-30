-- Black's Bag, overlay 70 (itemmenu.c). The upper screen describes the item
-- under the cursor, the lower one lists a pocket. Graphics are a/0/8/8.
local Art = require("src.core.game4.UiArt")
local Animation = require("src.import.gen5.Animation")
local Inventory = require("src.core.game5.Inventory")
local Buttons = require("src.core.game5.menu.Buttons")
local Mail = require("src.core.game5.Mail")
local Ready = require("src.core.game5.menu.Ready")
local Trash = require("src.core.game5.menu.Trash")
local Bag = {}
local path,common = "a/0/8/8","a/0/8/3"
local shown,pockets = 6,5
local white = {1,1,1}
local label = {color=white,shadow={0.28,0.28,0.28}}
local center = {color=white,shadow=label.shadow,align="center"}
local ink = {color={11/31,10/31,10/31},shadow={20/31,20/31,21/31}}
local names={use=0,trash=1,register=2,give=3,walk=6,cancel=8,check=16,deselect=18}
-- 0x021bba80 and the frames of a/0/8/8 member 13.
local parts={[0]=4,2,3,1,0}
local depth={4,0,3,1,2}

local function grey(v) return {v/31,v/31,v/31} end
-- The rows' palette, a/0/8/8 member 21.
local plain={color=grey(31),shadow=grey(19)}
local bright={color=grey(31),shadow=grey(21)}
local faint={color=grey(21),shadow=grey(16)}
local hidden={[plain]={color={25/31,15/31,1},shadow={15/31,10/31,18/31}},
  [bright]={color={29/31,26/31,1},shadow={23/31,18/31,25/31}},
  [faint]={color={18/31,13/31,21/31},shadow={11/31,8/31,12/31}}}

local function choices(g,id)
  local rows={}
  local info=Inventory.info(g.cart,id)
  if g.bagPick then rows[1]="use"
  elseif Mail.is(id) then rows={"check","give"}
  else
    if Inventory.usable(g.cart,id) then
      rows[1]=id==450 and g.player.cycling and "walk" or "use"
    end
    if Ready.items[id] then rows[#rows+1]=Ready.has(g.player,Ready.items[id]) and "deselect" or "register" end
    if info.pocket~=4 and not info.machine then rows[#rows+1]="give" end
  end
  if not g.bagPick and Trash.allowed(g,id) then rows[#rows+1]="trash" end
  rows[#rows+1]="cancel"
  return rows
end

local function pocket(g,i)
  local id=g.items[i]
  return id and Inventory.info(g.cart,id).pocket
end

-- The pocket on show, its first and last item, and the first row in view.
local function window(g)
  local page=pocket(g,g.cursor) or g.bagPocket or 0
  local first,last
  for i=1,#g.items do
    if pocket(g,i)==page then first,last=first or i,i end
  end
  if not first then return page,1,0,1 end
  local tops=g.bagTops or {}
  g.bagTops=tops
  local top=first+(tops[page] or 0)
  top=math.max(first,math.min(top,last-shown+1))
  if g.cursor<top then top=g.cursor elseif g.cursor>top+shown-1 then top=g.cursor-shown+1 end
  tops[page]=top-first
  return page,first,last,top
end

-- Shows a pocket at the row it was left on.
local function turn(g,page)
  local old,first=window(g)
  g.bagRows=g.bagRows or {}
  g.bagRows[old]=g.cursor-first
  g.bagPocket,g.cursor,g.bagTurned=page,0,g.time
  local _,from,to=window(g)
  if to>=from then g.cursor=math.min(to,from+(g.bagRows[page] or 0)) end
end

-- The item the Bag opens at, 0 for an empty pocket.
function Bag.first(g)
  local page=g.bagPage or g.bagPocket or 0
  g.bagPage,g.bagPocket,g.cursor=nil,page,0
  local _,first,last=window(g)
  if last>=first then return math.min(last,first+(g.bagRows and g.bagRows[page] or 0)) end
  return g.dualScreen and 0 or 1
end

-- 0x021b7394. Sorts the pocket, except for the machines and the Berries.
local function sortable(g)
  local page,first,last=window(g)
  return page~=2 and page~=3 and last>first,first,last
end

local function arrange(g)
  g.player.bagOrder={}
  for i,id in ipairs(g.items) do g.player.bagOrder[i]=id end
end

local function sort(g)
  local able,first,last=sortable(g)
  if not able then return end
  Inventory.sort(g.cart,g.items,first,last)
  arrange(g)
  g.bagSorted=true
  g.audio:effect(0x663)
end

-- 0x021b67a6. The item goes along with the cursor until A or SELECT.
local function carry(g,key)
  local _,first,last=sortable(g)
  if key=="up" or key=="down" then
    local to=g.cursor+(key=="down" and 1 or -1)
    if to<first or to>last then return end
    g.items[g.cursor],g.items[to]=g.items[to],g.items[g.cursor]
    g.cursor=to
    g.audio:effect(0x548)
  elseif key=="a" or key=="select" then
    g.bagCarry=nil
    arrange(g)
    g.audio:effect(0x54c)
  elseif key=="b" then
    table.insert(g.items,g.bagCarry,table.remove(g.items,g.cursor))
    g.cursor,g.bagCarry=g.bagCarry,nil
    g.audio:effect(0x551)
  end
end

-- Lists the items again and finds the next one in the pocket, or the one
-- before it.
function Bag.after(g,item,at)
  g.items,g.bagDetail=Inventory.list(g.cart,g.player),nil
  local page=Inventory.info(g.cart,item).pocket
  if at>1 and pocket(g,at)~=page and pocket(g,at-1)==page then at=at-1 end
  if g.dualScreen and pocket(g,at)~=page then
    g.bagPocket=page
    return 0
  end
  return math.max(1,math.min(at,#g.items))
end

-- Sells items until the player leaves.
function Bag.sell(g)
  g.items,g.bagDetail,g.bagPick=Inventory.list(g.cart,g.player),nil,"sell"
  g.mode,g.cursor="bag",Bag.first(g)
  local item=coroutine.yield()
  while item do
    local at=g.cursor
    Trash.sell(g,item,function(index) Bag.draw(g,index) end)
    g.mode,g.cursor="bag",Bag.after(g,item,at)
    item=coroutine.yield()
  end
  g.items,g.bagPick=nil,nil
end

local function load(g)
  local cart,blue=g.cart,g.player.gender=="boy"
  local side=blue and -1 or 0
  local a={
    upper=Art.screen(cart,path,6,7,8,{opaque=true,bank=side}),
    panels={[false]=Art.screen(cart,path,17,23,8,{bank=side}),[true]=Art.screen(cart,path,17,24,8,{bank=side})},
    shadow=blue and {15/31,18/31,21/31} or {28/31,15/31,18/31},
    lower=Art.screen(cart,path,blue and 3 or 0,blue and 5 or 2,blue and 4 or 1,{opaque=true}),
    footer=Art.screen(cart,common,28,29,27),rows={},sort={},marks={},thumbs={},parts={},items={},frame={},keys={},kinds={},
    window=Art.tiles(cart,"a/0/0/5",9,3,3,3),pulse=assert(Animation.nanr(Art.member(cart,path,25))),
    buttons=Buttons.new(cart,g.font)
  }
  for i=0,2 do a.rows[i]=Art.cell(cart,path,20,19,0,21,i,4) end
  for i=0,14 do
    a.parts[i]=Art.cell(cart,path,blue and 15 or 11,blue and 14 or 10,i,blue and 16 or 12,nil,4)
  end
  for i=0,7 do a.marks[i]=Art.cell(cart,path,31,30,i,32,nil,4) end
  for i=2,5 do a.thumbs[i]=Art.cell(cart,path,27,26,i,28,nil,4) end
  for _,i in ipairs({0,4}) do a.sort[i]=Art.cell(cart,path,38,37,i,39,nil,4) end
  for _,i in ipairs({0,1,4,5,8,9}) do a.keys[i]=Art.cell(cart,common,20,21,i,19) end
  for i=0,8 do a.frame[i]=love.graphics.newQuad(i%3*8,math.floor(i/3)*8,8,8,24,24) end
  return a
end

-- Bank 3 lines 69 and 71 center the number and the move.
local function title(g,id)
  local info=Inventory.info(g.cart,id)
  if not info.machine then return g.text:get(54,id) end
  local index=id>=618 and id-525 or id-327
  local hm=index>92 and id<618
  local values={hm and tostring(index-92) or ("%02d"):format(index),g.battle:move(info.machine).name}
  return (g.text:get(3,hm and 71 or 69):gsub("{bd02:0}",""):gsub("　","  ")
    :gsub("{%x+:(%d)}",function(n) return values[tonumber(n)+1] end))
end

local function machine(g,a,id)
  local move=g.battle:move(id)
  local style={color=white,shadow=a.shadow}
  local function put(text,x,y) g.font:draw(text,x,y,style) end
  local none=g.text:get(3,23)
  put(g.text:get(3,102),8,156)
  put(g.text:get(3,93),8,176)
  put(g.text:get(3,91),112,156)
  put(g.text:get(3,92),112,176)
  put(g.text:get(3,90),208,156)
  put(move.power>1 and tostring(move.power) or none,176,156)
  put(move.accuracy>0 and move.accuracy<=100 and tostring(move.accuracy) or none,176,176)
  put(tostring(move.pp),232,156)
  love.graphics.setColor(white)
  require("src.core.game5.menu.SummaryView").kinds(g,move,82,165,80,184)
end

local function upper(g,a,id)
  local lg=love.graphics
  lg.draw(a.upper,0,0)
  lg.draw(a.panels[window(g)==2],0,0)
  if not id then return end
  if not a.items[id] then
    local tile,pal=Inventory.icon(g.cart,id)
    a.items[id]=Art.tiles(g.cart,"a/0/2/5",tile,pal,4,4)
  end
  lg.draw(a.items[id],116,64)
  local info=Inventory.info(g.cart,id)
  g.font:draw(title(g,id),128,44,{color=white,align="center",shadow=a.shadow})
  if info.pocket~=4 and not info.machine then
    g.font:draw(g.battle:msg(3,131,Inventory.count(g.player,id)),160,68,{color=white,shadow=a.shadow})
  end
  g.font:draw(g.text:get(53,id),16,100,{color=white,spacing=16,shadow=a.shadow})
  if info.machine then machine(g,a,info.machine) end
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

-- 0x021ba4a4. Items show what they are for, TMs a disc, Key Items a box.
local function mark(g,page,id)
  if page==0 then
    local kind=Inventory.info(g.cart,id).kind
    return kind==4 and 3 or kind==5 and 4 or kind==1 and 5
  elseif page==2 then return id>=420 and id<618 and 7 or 6
  elseif page==4 and Ready.items[id] then return Ready.has(g.player,Ready.items[id]) and 0 or 1 end
end

-- a/0/8/3 member 24, sequences 8 and 9. The key that closes the Bag changes
-- its look every fourth tick, and the screens darken from the 20th.
local function flash(g,key)
  if not g.bagLeft or (g.bagKey or 1)~=key then return false end
  local tick=math.floor((g.time-g.bagLeft)*60+1e-6)
  return tick>=3 and tick<15 and math.floor((tick-3)/4)%2==0
end

function Bag.leave(g)
  local Scenes=require("src.core.game5.Scenes")
  g.bagLeft,g.reveal=g.time,nil
  g.cover={view="bag",fade=6/60,start=g.time+20/60}
  Scenes.timed(g,"fade",26/60)
  g.cover,g.bagLeft,g.bagKey=nil,nil,nil
  Scenes.reveal(g,4)
end

local function lower(g,a,id)
  local lg=love.graphics
  local page,first,last,top=window(g)
  lg.draw(a.lower,0,0)
  local opened=g.time-(g.bagTurned or -1)>=5/60
  for _,i in ipairs(depth) do
    a.parts[parts[i]+(i==page and (opened and 10 or 5) or 0)](0,80)
  end
  for row=0,shown+1 do
    local i=top+row-1
    local item=i>=first and i<=last and g.items[i]
    if item then
      local y=24*row
      lg.setColor(white)
      a.rows[i==g.cursor and 1 or 0](140,y)
      local cell=mark(g,page,item)
      if cell then a.marks[cell](116,y) end
      local info=Inventory.info(g.cart,item)
      local style=(row<1 or row>shown) and faint or i==g.cursor and bright or plain
      if info.machine and item>=420 and item<618 then style=hidden[style] end
      g.font:draw(info.machine and g.battle:move(info.machine).name or g.text:get(54,item),140,y-8,style)
    end
  end
  lg.setColor(white)
  local n=last-first+1
  if n>shown then
    a.thumbs[Animation.frame(a.pulse,0,g.time*60).index](248,26+math.floor(116*(top-first)/(n-shown)))
  end
  if n<1 then g.font:draw(g.text:get(3,135),144,76,label) end
  lg.setColor(white)
  lg.draw(a.footer,0,0)
  -- 0x021bb08c, the money takes the place of the pocket's name.
  local money=g.service and g.service.sell and g.service.step~="refused"
  if not money then
    a.keys[4](0,168)
    a.keys[5](120,168)
    g.font:draw(g.text:get(55,page),72,172,center)
    lg.setColor(white)
  end
  a.sort[sortable(g) and 0 or 4](146,176)
  if not g.bagPick then Ready.box(g,Ready.bag+page,173,172) end
  for i=0,1 do a.keys[flash(g,i) and i+8 or i](192+32*i,168) end
  if id and g.bagDetail and g.mode=="bag" then actions(g,a,id) end
  if g.bagSorted then
    lg.setColor(white)
    require("src.core.game5.View").frame(g,0,0,256,48)
    g.font:draw(g.text:get(3,138),8,8,ink)
  end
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

local function move(g,down)
  local _,first,last=window(g)
  if last<=first then return end
  g.cursor=g.cursor+(down and 1 or -1)
  if g.cursor<first then g.cursor=last elseif g.cursor>last then g.cursor=first end
  g.audio:effect(0x548)
end

function Bag.press(g,key)
  local id=g.items[g.cursor]
  if g.bagSorted then
    if key=="a" or key=="b" then g.bagSorted=nil end
    return
  elseif g.bagCarry then return carry(g,key)
  elseif key=="start" and not g.bagDetail then return sort(g)
  elseif key=="select" and not g.bagDetail then
    if sortable(g) then g.bagCarry=g.cursor end
    return
  end
  if key=="b" and not g.bagDetail then
    g.audio:effect(0x551)
    local page,first=window(g)
    g.bagPocket,g.bagRows=page,g.bagRows or {}
    g.bagRows[page]=math.max(0,g.cursor-first)
    return g:resume()
  end
  if g.bagDetail then
    local rows=choices(g,id)
    if key=="up" or key=="down" then
      for i,row in ipairs(rows) do
        if row==g.bagDetail then
          g.bagDetail=rows[(i-1+(key=="up" and -1 or 1))%#rows+1]
          return g.audio:effect(0x548)
        end
      end
    elseif key=="a" or key=="b" then
      local row=key=="a" and g.bagDetail
      g.bagDetail=nil
      g.audio:effect((not row or row=="cancel") and 0x551 or 0x54d)
      if row=="register" or row=="deselect" then return Ready.toggle(g.player,Ready.items[id]) end
      if row=="walk" then row="use" end
      if row and row~="cancel" then return Bag.act(g,row) end
    end
  elseif key=="left" or key=="right" then
    g.audio:effect(0x7d9)
    return turn(g,(window(g)+(key=="right" and 1 or -1))%pockets)
  elseif not id then return
  elseif key=="up" or key=="down" then return move(g,key=="down")
  elseif key=="a" then
    g.audio:effect(0x54c)
    if g.bagPick=="sell" then return g:resume(id) end
    g.bagDetail=choices(g,id)[1]
  end
end

function Bag.tap(g,x,y)
  local id=g.items[g.cursor]
  if g.bagSorted or g.bagCarry then return g:press("b") end
  if g.bagDetail then
    local rows=choices(g,id)
    local row=rows[#rows-math.floor((191-y)/24)]
    if x<152 or not row then return g:press("b") end
    g.bagDetail=row
    return g:press("a")
  end
  if y>=168 then
    if x>=192 then
      g.bagKey=x<224 and 0 or 1
      return g:press("b")
    end
    if x<144 then return g:press(x<72 and "left" or "right") end
    if x<168 then return sort(g) end
    if x>=168 and not g.bagPick then Ready.toggle(g.player,Ready.bag+(window(g))) end
    return
  end
  if x<116 then return Bag.touch(g,x,y) end
  if y<12 then return end
  local row=math.floor((y-12)/24)
  local _,first,last,top=window(g)
  if first<=last and row<shown and top+row<=last then
    g.cursor=top+row
    return g:press(x<136 and not g.bagPick and Ready.items[g.items[g.cursor]] and "y" or "a")
  end
end

-- 0x021bba04, the pockets by top, bottom, left and right.
local spots={{100,147,0,36},{105,144,37,73},{94,128,74,111},{56,93,64,115},{40,104,0,63}}

function Bag.touch(g,x,y)
  for i,spot in ipairs(spots) do
    if y>=spot[1] and y<=spot[2] and x>=spot[3] and x<=spot[4] then
      if window(g)==i-1 then return end
      g.audio:effect(0x7d9)
      return turn(g,i-1)
    end
  end
end

return Bag
