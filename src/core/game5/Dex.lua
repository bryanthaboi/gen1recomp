-- Black's Unova list (ov209/zukan_list.c). The list extends to the last
-- sighting and preserves the numbered slots of unseen Pokémon in between.
local Art = require("src.core.game4.UiArt")
local Records = require("src.core.game5.menu.Records")
local Search = require("src.core.game5.menu.DexSearch")
local Ready = require("src.core.game5.menu.Ready")
local Dex = {}
Dex.open=Search.open
local path,common = "a/1/5/9","a/0/8/3"
local light = {color={0.88,0.88,0.88},shadow={0.33,0.33,0.33}}
local focus = {color={0.66,0.94,0.20},shadow=light.shadow}
local dark = {color={0.1,0.1,0.1},shadow={0.61,0.61,0.61},align="right"}

function Dex.last(g)
  if g.dex and g.dex.results then return #g.dex.results end
  for i=#g.regional,1,-1 do
    if g.player.seen[tostring(g.regional[i])] then return i end
  end
  return 1
end

local function rows(g)
  return g.dex and g.dex.results or g.regional
end

local function current(g)
  local s=g.dex
  local id=rows(g)[g.cursor]
  local entry=s.entries[id]
  local index=s.form or s.matches and s.matches[id] or 1
  return entry,entry and entry.forms[index],index
end

local function canBrowse(e)
  return e and e.multiple and #e.forms>0
end

-- On one LCD, the same entry replaces the list until Back. The two
-- LCD layout already shows it above the cursor, so A just plays the cry.
function Dex.inspect(g,id)
  if not id or not g.player.seen[tostring(id)] then return end
  g.audio:cry(id)
  if not g.dualScreen then g.dexDetail=true end
end

function Dex.press(g,key)
  local s=g.dex
  if key=="start" and s.page=="search" then return Search.run(g) end
  if key=="start" then return g:resume() end
  if s.page=="search" or s.page=="empty" then return Search.press(g,key) end
  if key=="y" and not s.page then return Ready.toggle(g.player,Ready.dex) end
  local e,_,index=current(g)
  local delta=(key=="left" or key=="up") and -1 or (key=="right" or key=="down") and 1
  if s.page=="forms" then
    if key=="b" then s.page,s.form=nil,nil
    elseif delta then s.form=(index-1+delta)%#e.forms+1
    elseif key=="a" then Dex.inspect(g,e.id) end
  elseif key=="select" then
    if not s.results then s.original=g.cursor end
    s.page="search"
  elseif key=="b" then
    if not s.results then return g:resume() end
    g.cursor=s.original
    s.results,s.matches=nil,nil
  elseif (key=="left" or key=="right") and canBrowse(e) then
    s.page,s.form="forms",index
  elseif delta then g.cursor=(g.cursor-1+delta)%Dex.last(g)+1
  elseif key=="a" and e then Dex.inspect(g,e.id) end
end

function Dex.tap(g,x,y)
  local s=g.dex
  if s.page=="empty" then return g:press("b") end
  if s.page=="search" then
    if y>=168 then return g:press(x>=168 and "b" or "select") end
    if y<24 then return end
    s.row=math.floor(y/24)
    if x>=88 then return g:press(x<120 and "left" or "right") end
  elseif s.page=="forms" then
    if y<168 then return g:press("a") end
    return g:press(x<80 and "left" or x<168 and "right" or "b")
  elseif y>=168 then
    if x<88 then return g:press(x<70 and "select" or "y") end
    if x<160 then
      if canBrowse(current(g)) then return g:press("right") end
      return
    end
    return g:press(x<200 and "a" or "b")
  else
    if x>=96 then
      local cursor=Dex.first(g)+math.floor(y/24)
      if cursor>Dex.last(g) then return end
      g.cursor=cursor
    end
    return g:press("a")
  end
end

function Dex.first(g)
  return math.max(1,math.min(g.cursor-3,Dex.last(g)-6))
end

local function load(cart)
  local a = {
    header=Art.screen(cart,path,57,69,49),
    upper=Art.screen(cart,path,57,63,49,{opaque=true}),
    lower=Art.screen(cart,path,56,62,48,{opaque=true}),
    info=Art.cell(cart,path,55,61,6,51,nil,4),
    footer=Art.screen(cart,common,28,29,27),
    icons={},buttons={},
  }
  for i=66,68 do a[i]=Art.screen(cart,path,58,i,48) end
  for _,i in ipairs({4,5,0,1}) do a.buttons[i]=Art.cell(cart,common,20,21,i,19) end
  return a
end

local function upper(g,a,caught)
  local lg=love.graphics
  lg.draw(a.upper)
  lg.draw(a.header)
  local seen,owned=0,0
  for _,known in pairs(g.player.seen) do if known then seen=seen+1 end end
  for _ in pairs(caught) do owned=owned+1 end
  g.font:draw(g.text:get(276,g.national and 1 or 0),8,4,light)
  g.font:draw(g.text:get(276,2),88,28,dark)
  g.font:draw(tostring(seen),120,28,dark)
  g.font:draw(g.text:get(276,3),216,28,dark)
  g.font:draw(tostring(owned),248,28,dark)
  local id=rows(g)[g.cursor]
  if not id or not g.player.seen[tostring(id)] then return end
  local form
  if g.dex then
    local _,row=current(g)
    form=row
  end
  local ink={color=dark.color,shadow=dark.shadow,spacing=13}
  local sprite=g.dex and form or not g.dex and id
  if sprite then g.battle:sprite(sprite,54,93,0.9,g.time) end
  local number=g.national and id or id-494
  g.font:draw(("%03d   %s"):format(number,g.battle:name(id)),108,52,ink)
  if form and form.label~="" then g.small:draw(form.label,108,caught[id] and 120 or 71,ink) end
  if not caught[id] then return end
  local species=g.battle.data:personal(id,form and form.form)
  local types=g.text:get(199,species.kind)
  if species.secondary~=species.kind then types=types.." / "..g.text:get(199,species.secondary) end
  local metric=form and form.form==1 and (id==487 and 696 or id==492 and 697) or id
  g.small:draw(g.text:get(260,id),108,71,ink)
  g.small:draw(types,108,88,ink)
  g.small:draw(g.text:get(245,metric).."   "..g.text:get(268,metric),108,105,ink)
  local description=g.text:get(236,id):gsub("\n"," ")
  g.small:draw(table.concat(g.small:wrap(description,232),"\n"),12,136,ink)
end

local function icon(g,a,id,x,y,selected)
  if not a.icons[id] then
    local images = {}
    for frame=0,1 do
      images[frame] = Art.tiles(g.cart,"a/0/0/7",id*2+7,0,4,4,
        {palette=g.cart:member("menu_tables",0):byte(id+1)%16,first=frame*16,
          ramp=require("src.mods.DSSprites").monRamp(id)})
    end
    a.icons[id]=images
  end
  local frame = selected and math.floor(g.time*3)%2 or 0
  love.graphics.draw(a.icons[id][frame],x,y-8)
end

local function lower(g,a,caught)
  local lg,p=love.graphics,g.player
  lg.draw(a.lower)
  local list=rows(g)
  local selected=list[g.cursor]
  local sprite=selected
  if g.dex then
    local _,row=current(g)
    sprite=row
  end
  if sprite and p.seen[tostring(selected)] then
    g.battle:sprite(sprite,48,48,1,g.time)
    if not g.dex then a.info(48,48) end
  end
  local first = Dex.first(g)
  for i=first,math.min(Dex.last(g),first+6) do
    local id = list[i]
    local known = p.seen[tostring(id)]
    local y = (i-first)*24
    lg.draw(a[caught[id] and 66 or known and 67 or 68],96,y)
    local entry=g.dex and g.dex.entries[id]
    if known and entry and entry.multiple then
      local row=entry.forms[g.dex.matches and g.dex.matches[id] or 1]
      if row then g.battle:sprite(row,112,y+12,0.3,g.time) end
    elseif known then icon(g,a,id,96,y,i==g.cursor) end
    -- Unseen slots have no animated icon to show the cursor.
    local style = (i==g.cursor and (g.dex or not known)) and focus or light
    g.font:draw(("%03d"):format(g.national and id or id-494),152,y+4,style)
    g.font:draw(known and g.battle:name(id) or g.text:get(276,7),180,y+4,style)
  end
  lg.draw(a.footer)
  if g.dex then
    if g.dex.results then
      g.small:draw(g.text:get(276,4),6,106,light)
      g.font:draw(tostring(#list),6,120,focus)
    elseif not g.dualScreen then
      g.small:draw(g.text:get(276,2),6,109,light)
      g.small:draw(g.text:get(276,3),6,129,light)
      g.small:draw(tostring(Records.count(p.seen)),66,109,focus)
      g.small:draw(tostring(Records.count(caught)),66,129,focus)
    end
    a.keys:draw("Select "..g.text:get(5,34),0,168,70,true)
    Ready.box(g,Ready.dex,71,172)
    if canBrowse(current(g)) then a.keys:draw("< "..g.text:get(234,181).." >",88,168,72,true) end
    a.keys:draw(g.text:get(234,g.dualScreen and 180 or 178),160,168,40,false)
    a.keys:draw(g.text:get(9,66),200,168,56,false,true)
    return
  end
  for i,id in ipairs({4,5,6,0,1}) do
    if id==6 then Ready.box(g,Ready.dex,188,172)
    else a.buttons[id](136+(i-1)*24,168) end
  end
end

local function forms(g,a)
  local e,row,index=current(g)
  love.graphics.draw(a.lower)
  love.graphics.draw(a.header)
  g.font:draw(g.text:get(234,184),8,4,light)
  g.font:draw(index.." / "..#e.forms,198,4,light)
  g.font:draw(e.name,128,28,{color=dark.color,align="center",shadow=false})
  g.battle:sprite(row,128,96,1,g.time)
  if row.label~="" then g.font:draw(row.label,128,148,a.center) end
  a.actions:draw("<",0,168,80,true)
  a.actions:draw(">",80,168,88,true)
  a.actions:draw(g.text:get(9,66),168,168,88,false,true)
end

function Dex.draw(g,index)
  if g.dualScreen and g.dexDetail then g.dexDetail=nil end
  g.dexList = g.dexList or load(g.cart)
  local a=g.dexList
  if g.dex and not a.actions then
    local Buttons=require("src.core.game5.menu.Buttons")
    a.actions,a.keys=Buttons.new(g.cart,g.font),Buttons.new(g.cart,g.small)
    a.focus={color=focus.color,shadow={0,0,0},align="center"}
    a.center={color=light.color,shadow={0,0,0},align="center"}
  end
  local caught = Records.caught(g.player)
  love.graphics.setColor(1,1,1,1)
  if index==1 or not index and g.dexDetail then upper(g,a,caught)
  elseif g.dex and g.dex.page=="forms" then forms(g,a)
  elseif g.dex and g.dex.page then Search.draw(g,a)
  else lower(g,a,caught) end
end

return Dex
