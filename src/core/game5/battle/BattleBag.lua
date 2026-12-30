-- The Bag of a battle, overlay 197: four pockets, a list of six items a page and USE.
local UiArt=require("src.core.game4.UiArt")
local Balls=require("src.core.game5.battle.Balls")
local Inventory=require("src.core.game5.Inventory")
local Items=require("src.core.game5.battle.Items")
local Press=require("src.core.game5.battle.Press")
local BattleBag={}
local art="a/0/9/9"
local white={1,1,1}
local titles={{22,23},{24,25},{26},{27}}

-- Pocket buttons: HP/PP, status, Poké Balls, battle items, the last item and the way back.
local pocketButtons={{0,8,128,64},{0,80,128,64},{128,8,128,64},{128,80,128,64},{8,152,200,40},{216,152,40,40}}
local pocketMoves={{down=2,right=3},{up=1,down=5,left=2,right=4},{down=4,left=1},{up=3,down=6,left=2},
  {up=2,right=6},{up=4,left=5}}
local useButtons={{8,152,200,40},{216,152,40,40}}
local listButtons={{0,8,128,48},{128,8,128,48},{0,56,128,48},{128,56,128,48},{0,104,128,48},{128,104,128,48},
  {0,152,40,40},{40,152,40,40},{216,152,40,40}}

local function list(s) return s.lists[s.pocket] end
local function pages(s) return math.max(1,math.ceil(#list(s)/6)) end
local function at(s,i) return list(s)[6*(s.sheet-1)+i] end

local function last(b)
  local id=b.lastItem
  if id and Items.left(b,id)>0 then
    for _,pocket in ipairs(b.sack.lists) do for _,other in ipairs(pocket) do if other==id then return id end end end
  end
end

function BattleBag.open(b)
  local old=b.sack
  b.sack={page="pockets",lists=Items.lists(b.cart,b.p),seen=old and old.seen or {{1,1},{1,1},{1,1},{1,1}},
    cursor=old and old.from or 1}
  if b.dream then b.sack.lists[3]={Balls.item(Balls.dream)} end
end

function BattleBag.show(b,id)
  b.sack.page,b.sack.item,b.sack.cursor,b.sack.quick="details",id,1,true
end

local function enter(s,pocket)
  s.pocket,s.from,s.page=pocket,pocket,"items"
  local seen=s.seen[pocket]
  s.sheet=math.min(seen[1],pages(s))
  s.cursor=math.min(seen[2],math.max(1,#list(s)-6*(s.sheet-1)))
end

local function sound(b,id) if b.audio then b.audio:effect(id) end end

local function details(b,id,quick)
  local s=b.sack
  if s.page=="items" then s.seen[s.pocket]={s.sheet,s.cursor} end
  s.page,s.item,s.quick,s.back,s.cursor="details",id,quick,s.cursor,1
end

local function back(b)
  local s=b.sack
  Press.start(b,"sack",s.page=="pockets" and 6 or s.page=="items" and 9 or 2)
  sound(b,0x552)
  if s.page=="pockets" then return b:advance(nil) end
  if s.page=="items" then
    if s.cursor<=6 then s.seen[s.pocket]={s.sheet,s.cursor} end
    s.page,s.cursor="pockets",s.pocket
  elseif s.quick then s.page,s.cursor="pockets",5
  else s.page,s.cursor="items",s.back end
end

local function turn(b,step)
  local s=b.sack
  if pages(s)<2 then return end
  Press.start(b,"sack",step<0 and 7 or 8)
  sound(b,0x54d)
  s.sheet=(s.sheet-1+step)%pages(s)+1
  while s.cursor<=6 and s.cursor>1 and not at(s,s.cursor) do s.cursor=s.cursor-1 end
end

local function choose(b)
  local s=b.sack
  if s.page=="pockets" then
    if s.cursor==6 then return back(b) end
    if s.cursor==5 then
      local id=last(b)
      if not id then return end
      Press.start(b,"sack",5)
      sound(b,0x54d)
      return details(b,id,true)
    end
    if #s.lists[s.cursor]==0 then return end
    Press.start(b,"sack",s.cursor)
    sound(b,0x54d)
    return enter(s,s.cursor)
  elseif s.page=="items" then
    if s.cursor==9 then return back(b) end
    if s.cursor>6 then return turn(b,s.cursor==7 and -1 or 1) end
    if not at(s,s.cursor) then return end
    Press.start(b,"sack",s.cursor)
    sound(b,0x54d)
    return details(b,at(s,s.cursor))
  end
  if s.cursor==2 then return back(b) end
  Press.start(b,"sack",1)
  sound(b,0x54d)
  local line=Items.refused(b,s.item)
  if line then s.line=b:msg(17,line) return end
  if Items.left(b,s.item)<1 then return end
  b.lastItem=s.item
  if not b.dream and Balls.valid(s.item) then b.ballId=s.item end
  b:advance(s.item)
end

function BattleBag.press(b,key)
  local s=b.sack
  if s.line then
    if key=="a" or key=="b" then s.line=nil end
    return
  end
  if key=="a" then choose(b)
  elseif key=="b" then back(b)
  elseif s.page=="pockets" then
    local to=pocketMoves[s.cursor][key]
    if to==5 and not last(b) then to=6 end
    if to then s.cursor=to sound(b,0x548) end
  elseif s.page=="details" then
    local to=key=="left" and 1 or key=="right" and 2
    if to and to~=s.cursor then s.cursor=to sound(b,0x548) end
  else
    local c=s.cursor
    if c==9 then
      if key~="up" then return end
      c=6
      while c>1 and not at(s,c) do c=c-1 end
    elseif key=="left" and c%2==1 then return turn(b,-1)
    elseif key=="right" and c%2==0 then return turn(b,1)
    else
      c=c+(key=="up" and -2 or key=="down" and 2 or key=="left" and -1 or key=="right" and 1 or 0)
      if key=="down" and (c>6 or not at(s,c)) then c=9 end
      if c<1 or c<9 and not at(s,c) then return end
    end
    if c~=s.cursor then s.cursor=c sound(b,0x548) end
  end
end

local function buttons(s)
  return s.page=="pockets" and pocketButtons or s.page=="items" and listButtons or useButtons
end

function BattleBag.tap(b,x,y)
  local s=b.sack
  if s.line then s.line=nil return end
  for i,r in ipairs(buttons(s)) do
    if x>=r[1] and x<r[1]+r[3] and y>=r[2] and y<r[2]+r[4] then
      if s.page=="items" and i>6 and i<9 then return turn(b,i==7 and -1 or 1) end
      if s.page=="items" and i<7 and not at(s,i) then return end
      if s.page=="pockets" and i<5 and #s.lists[i]==0 or s.page=="pockets" and i==5 and not last(b) then return end
      s.cursor=i
      return choose(b)
    end
  end
end

-- Buttons without a use show the third palette after their own.
local dim={[4]={128,64},[5]={128,64},[6]={128,64},[7]={128,64},[8]={128,48},[9]={40,40},[10]={40,40},[11]={40,40},[12]={200,40}}

function BattleBag.draw(controls,b)
  local s,g=b.sack,love.graphics
  local font,cart=controls.view.font,controls.cart
  controls.bagBg=controls.bagBg or UiArt.screen(cart,art,0,2,1)
  controls.bagSlots=controls.bagSlots or UiArt.screen(cart,art,0,3,1,{blocks=true,width=512,height=448})
  controls.bagDim,controls.itemIcons=controls.bagDim or {},controls.itemIcons or {}
  local function text(line,x,y,align) font:draw(line,x,y,{align=align,color=white,shadow={0.3,0.3,0.3},spacing=16}) end
  local function off(map,x,y,step)
    local key=map+(step and 100 or 0)
    controls.bagDim[key]=controls.bagDim[key] or UiArt.screen(cart,art,0,map,1,{bank=step or -2,width=dim[map][1],height=dim[map][2]})
    g.draw(controls.bagDim[key],x,y)
  end
  local pressed=s.pressed
  local function push()
    if not pressed then return end
    local map
    if s.page=="pockets" then map=pressed<5 and pressed+3 or pressed==5 and 12 or 11
    elseif s.page=="items" then map=pressed<7 and 8 or pressed<9 and pressed+2 or 11
    else map=pressed==1 and 12 or 11 end
    local r=buttons(s)[pressed]
    off(map,r[1],r[2],-1)
  end
  local function icon(id,x,y)
    if not controls.itemIcons[id] then
      local tiles,palette=Inventory.icon(cart,id)
      controls.itemIcons[id]=UiArt.tiles(cart,"a/0/2/5",tiles,palette,4,4)
    end
    g.setColor(white)
    g.draw(controls.itemIcons[id],x-16,y-16)
  end
  local function count(id) return b:msg(17,10,s.counts and s.counts[id] or Items.left(b,id)) end
  controls:drawPart(controls.bagBg,0,0,256,192,0,0)
  if s.page=="pockets" then
    controls:drawPart(controls.bagSlots,0,0,256,192,0,0)
    push()
    for i=1,4 do if #s.lists[i]==0 then off(i+3,pocketButtons[i][1],pocketButtons[i][2]) end end
    local recent=last(b)
    if not recent then off(12,8,152) end
    for i,at in ipairs({{64,32},{64,104},{192,40},{192,112}}) do
      if i<3 then
        text(b:msg(17,2*i-2),at[1],at[2],"center")
        text(b:msg(17,2*i-1),at[1],at[2]+16,"center")
      else text(b:msg(17,i==3 and 7 or 6),at[1],at[2],"center") end
    end
    text(b:msg(17,8),120,168,"center")
    if recent then icon(recent,36,180) end
  elseif s.page=="items" then
    controls:drawPart(controls.bagSlots,256,0,256,192,0,0)
    push()
    for i=1,6 do
      local id,r=at(s,i),listButtons[i]
      if id then
        text(b:msg(54,id),r[1]+64,r[2]+7,"center")
        text(count(id),r[1]+84,r[2]+24,"center")
        icon(id,r[1]+36,r[2]+37)
      else off(8,r[1],r[2]) end
    end
    if pages(s)<2 then off(9,0,152) off(10,40,152) end
    local lines=titles[s.pocket]
    for i,line in ipairs(lines) do text(b:msg(17,line),128,#lines==1 and 164 or 140+16*i,"center") end
    text(s.sheet.."/"..pages(s),188,164,"center")
  else
    controls:drawPart(controls.bagSlots,0,256,256,192,0,0)
    push()
    icon(s.item,40,44)
    text(b:msg(54,s.item),56,32)
    text(count(s.item),160,32)
    text(b:msg(53,s.item),16,72)
    text(b:msg(17,31),108,168,"center")
  end
  g.setColor(white)
  if s.line then controls:message(s.line)
  elseif b.showCursor and s.cursor and buttons(s)[s.cursor] then
    controls:cursor(unpack(buttons(s)[s.cursor]))
  end
end

-- Juniper demonstrates the pages with her own supply.
function BattleBag.lesson(b,page)
  local lists={{17},{18},{4},{57}}
  return {cart=b.cart,p=b.p,msg=b.msg,data=b.data,showCursor=false,
    sack={page=page=="balls" and "items" or page,lists=lists,pocket=3,sheet=1,item=4,counts={[4]=30}}}
end

return BattleBag
