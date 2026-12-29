-- Black's Unova list (ov209/zukan_list.c). The list extends to the last
-- sighting and preserves the numbered slots of unseen Pokémon in between.
local Art = require("src.core.game4.UiArt")
local Records = require("src.core.game5.menu.Records")
local Dex = {}
local path,common = "a/1/5/9","a/0/8/3"
local light = {color={0.88,0.88,0.88},shadow={0.33,0.33,0.33}}
local focus = {color={0.66,0.94,0.20},shadow=light.shadow}
local dark = {color={0.1,0.1,0.1},shadow={0.61,0.61,0.61},align="right"}

function Dex.last(g)
  for i=#g.regional,1,-1 do
    if g.player.seen[tostring(g.regional[i])] then return i end
  end
  return 1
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
  for _,i in ipairs({4,5,6,0,1}) do a.buttons[i]=Art.cell(cart,common,20,21,i,19) end
  return a
end

local function upper(g,a,caught)
  local lg=love.graphics
  lg.draw(a.upper)
  lg.draw(a.header)
  local seen,owned=0,0
  for _,known in pairs(g.player.seen) do if known then seen=seen+1 end end
  for _ in pairs(caught) do owned=owned+1 end
  g.font:draw(g.text:get(276,0),8,4,light)
  g.font:draw(g.text:get(276,2),88,28,dark)
  g.font:draw(tostring(seen),120,28,dark)
  g.font:draw(g.text:get(276,3),216,28,dark)
  g.font:draw(tostring(owned),248,28,dark)
end

local function icon(g,a,id,x,y,selected)
  if not a.icons[id] then
    local images = {}
    for frame=0,1 do
      images[frame] = Art.tiles(g.cart,"a/0/0/7",id*2+7,0,4,4,
        {palette=g.cart:member("menu_tables",0):byte(id+1)%16,first=frame*16})
    end
    a.icons[id]=images
  end
  local frame = selected and math.floor(g.time*3)%2 or 0
  love.graphics.draw(a.icons[id][frame],x,y-8)
end

local function lower(g,a,caught)
  local lg,p=love.graphics,g.player
  lg.draw(a.lower)
  local current = g.regional[g.cursor]
  if p.seen[tostring(current)] then
    g.battle:sprite(current,48,48,1,g.time)
    a.info(48,48)
  end
  local first = Dex.first(g)
  for i=first,math.min(Dex.last(g),first+6) do
    local id = g.regional[i]
    local known = p.seen[tostring(id)]
    local y = (i-first)*24
    lg.draw(a[caught[id] and 66 or known and 67 or 68],96,y)
    if known then icon(g,a,id,96,y,i==g.cursor) end
    -- Unseen slots have no animated icon to show the cursor.
    local style = (i==g.cursor and not known) and focus or light
    g.font:draw(("%03d"):format(g.national and id or id-494),152,y+4,style)
    g.font:draw(known and g.battle:name(id) or g.text:get(276,7),180,y+4,style)
  end
  lg.draw(a.footer)
  for i,id in ipairs({4,5,6,0,1}) do
    a.buttons[id](136+(i-1)*24+(id==6 and 4 or 0),id==6 and 172 or 168)
  end
end

function Dex.draw(g,index)
  g.dexList = g.dexList or load(g.cart)
  local caught = Records.caught(g.player)
  love.graphics.setColor(1,1,1,1)
  if index==1 then upper(g,g.dexList,caught) else lower(g,g.dexList,caught) end
end

return Dex
