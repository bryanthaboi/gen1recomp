-- The PC Box's two screens, overlay 170. a/1/1/6 holds its art and text
-- banks 9 and 10 its words.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Binary=require("src.import.gen5.Binary")
local DSArt=require("src.mods.DSArt")
local Gear=require("src.core.game5.battle.Gear")
local Graphics=require("src.import.gen5.Graphics")
local Inventory=require("src.core.game5.Inventory")
local Pokerus=require("src.core.game5.Pokerus")
local View={path="a/1/1/6"}
local common="a/0/8/3"
local floor=math.floor

local function rgb(r,g,b) return {r/255,g/255,b/255} end
local ink={color=rgb(90,82,82),shadow=rgb(165,165,173)}
local blue={color=rgb(0,0,214),shadow=rgb(115,148,255)}
local red={color=rgb(198,0,0),shadow=rgb(255,115,115)}
local plain={color=rgb(239,239,239),shadow=rgb(132,132,132)}
local title={color=rgb(41,41,41),shadow=rgb(132,132,132)}

local function put(g,text,x,y,look,align)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,align=align,spacing=16})
end

-- 0x021efcec, the palette color of each wallpaper in the box list.
local papers={27,23,28,29,30,31,32,33,34,35,36,37,38,39,16,40,24,41,42,43,44,45,46,47}

local shades={red="vec4(1.0,0.0,0.0,Texel(tex,uv).a)",faint="Texel(tex,uv)*vec4(1.0,1.0,1.0,0.375)"}
local shaders={}
local function blend(kind)
  shaders[kind]=shaders[kind] or love.graphics.newShader(
    "vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) { return "..shades[kind].."; }")
  return shaders[kind]
end

local function load(g)
  local cart,lg=g.cart,love.graphics
  local a={keys=Art.member(cart,common,19),cells={},screens={},items={},plates={},papers={},footer=Art.screen(cart,common,28,29,27)}
  g.boxArt=a
  function a.screen(tiles,map,x,y,pal,opts)
    if not a.screens[map] then a.screens[map]=Art.screen(cart,View.path,tiles,map,pal or 4,opts) end
    lg.draw(a.screens[map],x or 0,y or 0)
  end
  function a.cell(path,tiles,cells,index,pal,x,y,stride,bank)
    local key=path..":"..tiles..":"..index..":"..pal..":"..(bank or "")
    a.cells[key]=a.cells[key] or Art.cell(cart,path,tiles,cells,index,pal,bank,stride)
    a.cells[key](x,y)
  end
  function a.sprite(sequence,x,y)
    a.moves=a.moves or assert(Animation.nanr(Art.member(cart,View.path,69)))
    a.cell(View.path,67,68,Animation.frame(a.moves,sequence,g.time*60).index,70,x,y,4)
  end
  function a.item(id,x,y)
    if not a.items[id] then
      local tile,pal=Inventory.icon(cart,id)
      a.items[id]=Art.tiles(cart,"a/0/2/5",tile,pal,4,4)
    end
    lg.draw(a.items[id],x,y)
  end
  function a.paper(id)
    if not a.papers[id] then
      a.papers[id]=Art.screen(cart,View.path,14+id,13,38+id,{width=168,height=160})
    end
    lg.draw(a.papers[id],0,8)
  end
  function a.plate(label,x,y,width,cancel)
    for i=0,10 do
      a.plates[i]=a.plates[i] or i<9 and Art.tiles(cart,View.path,62,63,1,1,{first=i})
        or Art.tiles(cart,common,32,31,1,1,{first=i,palette=1,clear=5})
    end
    local cols=width/8
    lg.setColor(1,1,1)
    for row=0,2 do for col=0,cols-1 do
      local n=row*3+(col==0 and 0 or col==cols-1 and 2 or 1)
      lg.draw(a.plates[n],x+8*col,y+8*row)
    end end
    if cancel then
      lg.draw(a.plates[9],x+width-24,y+8)
      lg.draw(a.plates[10],x+width-16,y+8)
    end
    put(g,label,x+math.ceil((width-g.font:width(label))/2),y+4,plain)
  end
  local tiles=Graphics.ncgr(Art.member(cart,View.path,71))
  local colors=Graphics.nclr(Art.member(cart,View.path,72)).colors
  local data=g.battle.data
  -- 0x021edb94 fills the paper's color in and 0x021edc0c adds a dot for each Pokémon.
  function a.thumbnail(box,paper,mons)
    local mark={paper}
    for i=1,30 do
      local mon=mons and mons[i]
      mark[i+1]=not mon and 0 or not mon.egg and 16+data:personal(mon.id,mon.form).tint or mon.id==490 and 17 or 24
    end
    local key=table.concat(mark,",")
    a.boxes=a.boxes or {}
    local kept=a.boxes[box]
    if kept and kept.key==key then return kept.image end
    local image=love.image.newImageData(32,32)
    for y=0,31 do for x=0,31 do
      local c=tiles:getPixel(floor(y/8)*4+floor(x/8),x%8,y%8)
      if c==8 then c=papers[paper+1] end
      local col,row=floor((x-10)/2),floor((y-11)/2)
      if col>=0 and col<6 and row>=0 and row<5 and mark[row*6+col+2]~=0 then c=mark[row*6+col+2] end
      local color=colors[c+1]
      if c~=0 then image:setPixel(x,y,color.r/255,color.g/255,color.b/255,1) end
    end end
    if kept then kept.image:release() end
    kept={key=key,image=lg.newImage(image)}
    kept.image:setFilter("nearest","nearest")
    image:release()
    a.boxes[box]=kept
    return kept.image
  end
  return a
end

local function art(g) return g.boxArt or load(g) end

function View.name(g,box)
  local own=g.player.boxNames
  return own and own[tostring(box)] or g.text:get(9,5+box)
end

function View.paper(p,box)
  return p.boxWallpapers and p.boxWallpapers[tostring(box)] or (box-1)%16
end

function View.text(g,id,name)
  return (g.text:get(10,id):gsub("{0%x%x%x:0}",function() return name or "" end))
end

-- ARM9 0x020275ec
local typeBank={[0]=0,0,1,1,0,0,2,1,0,0,1,2,0,1,1,2,0}
local function typeIcon(a,kind,x,y) a.cell(common,34+kind,61,0,33,x,y,nil,typeBank[kind]) end

local function details(g,a,mon)
  local text=g.text
  if not mon.egg then
    local n=Species.national(mon.id)
    if g.player.nationalDex~=true then n=Species.unova(g.cart,mon.id) end
    put(g,text:get(9,108)..(n==999 and text:get(9,106) or ("%03d"):format(n)),8,32,ink)
    put(g,text:get(70,mon.id),8,48,ink)
    local species=g.battle.data:personal(mon.id,mon.form)
    love.graphics.setColor(1,1,1)
    typeIcon(a,species.kind,88,56)
    if species.secondary~=species.kind then typeIcon(a,species.secondary,122,56) end
  end
  put(g,g.battle:label(mon),8,80,ink)
  if not mon.egg then
    if mon.gender==0 then put(g,text:get(9,95),72,80,blue)
    elseif mon.gender==1 then put(g,text:get(9,96),72,80,red) end
    if DSArt.level(mon,"box") then put(g,text:get(9,107)..mon.level,88,80,ink) end
  end
  local unknown=text:get(9,106)
  put(g,text:get(9,100),8,96,ink)
  put(g,mon.egg and unknown or text:get(24,mon.nature or 0),16,112,ink)
  put(g,text:get(9,101),8,128,ink)
  put(g,mon.egg and unknown or text:get(182,Gear.ability(g.battle,mon)),16,144,ink)
  put(g,text:get(9,102),8,160,ink)
  local item=mon.item and mon.item>0 and mon.item
  put(g,item and text:get(54,item) or text:get(9,105),16,176,ink)
  put(g,text:get(9,109),152,112,ink)
  for i=1,4 do
    local move=mon.moves[i]
    put(g,mon.egg and unknown or move and g.battle:move(move.id).name or "-----",152,112+16*i,ink)
  end
  love.graphics.setColor(1,1,1)
  local marks=mon.markings or 0
  for i=0,5 do a.cell(common,144,147,i*2+floor(marks/2^i)%2,143,200+8*i,103) end
  if mon.shiny and not mon.egg then a.cell(common,144,147,12,143,180,107) end
  if not mon.egg and Pokerus.contagious(mon) then a.cell(common,154,157,0,153,116,104)
  elseif not mon.egg and Pokerus.over(mon) then a.cell(common,144,147,13,143,190,107) end
end

local titles={deposit=37,withdraw=38,move=39,items=40,battle=41}

function View.upper(g)
  local a,s=art(g),g.service
  local lg=love.graphics
  local mon=s.shown()
  lg.setColor(1,1,1)
  a.screens.top=a.screens.top or Art.screen(g.cart,View.path,6,5,7,{height=384})
  a.top=a.top or {lg.newQuad(0,0,256,192,256,384),lg.newQuad(0,192,256,192,256,384)}
  lg.draw(a.screens.top,a.top[mon and 1 or 2],0,0)
  put(g,g.text:get(10,titles[s.mode]),8,8,ink)
  if mon then
    details(g,a,mon)
    lg.setColor(1,1,1)
    g.battle:sprite(mon.egg and (mon.id==490 and 651 or 650) or mon,201,56,1,g.time,false,false)
  end
  lg.setColor(1,1,1)
end

local function icon(g,a,mon,x,y,faint)
  if not faint then
    love.graphics.setColor(1,1,1)
    return g.battle:icon(mon,x-16,y-16,0)
  end
  love.graphics.push("all")
  love.graphics.setShader(blend("faint"))
  g.battle:icon(mon,x-16,y-16,0)
  love.graphics.pop()
end

local function outlined(draw,x,y)
  local lg=love.graphics
  lg.push("all")
  lg.setShader(blend("red"))
  for dx=-1,1 do for dy=-1,1 do if dx~=0 or dy~=0 then draw(x+dx,y+dy) end end end
  lg.pop()
  draw(x,y)
end

local spots={{24,16},{64,24},{24,48},{64,56},{24,80},{64,88}}

-- Where the icon in a slot rests, on the box or on a tray.
function View.spot(s,id)
  if type(id)=="number" then return 24+24*((id-1)%6),48+24*floor((id-1)/6) end
  local v=spots[tonumber(id:sub(2))]
  return (s.trayOpen and 16 or 168)+v[1],48+v[2]
end

local function hidden(s,group,slot)
  local held=s.held
  return held and held.kind=="mon" and held.group==group and held.slot==slot
end

local function tray(g,a,s)
  local battle=s.trayGroup()=="battle"
  local x=s.trayOpen and 16 or 168
  a.screen(12,battle and 8 or 9,x,48)
  local mons=s.mons(s.trayGroup())
  for i=6,1,-1 do
    local mon=mons[i]
    if mon and not hidden(s,s.trayGroup(),i) and s.lifted~="t"..i then
      local left,top=View.spot(s,"t"..i)
      icon(g,a,mon,left,top,s.mode=="items" and not (mon.item and mon.item>0))
    end
  end
end

local function lists(g,a,s)
  local p=g.player
  a.screen(12,11,168,0)
  for i=0,5 do
    local box=(s.scroll+i-2)%s.boxes+1
    local y=34*i
    love.graphics.setColor(1,1,1)
    love.graphics.draw(a.thumbnail(box,View.paper(p,box),p.boxes[box]),196,y-16)
    local count=0
    for n=1,30 do if p.boxes[box] and p.boxes[box][n] then count=count+1 end end
    a.digits=a.digits or require("src.core.game5.Font").new(g.cart,3)
    a.digits:draw(tostring(count),228,y+2,{color=count==30 and red.color or title.color,shadow=title.shadow})
    if box==s.current then a.sprite(0,212,y) end
  end
end

local function wallpaper(g,a,s)
  a.paper(View.paper(g.player,s.current))
  a.screen(3,2)
  put(g,View.name(g,s.current),84,20,title,"center")
  if s.arrows() then
    a.sprite(s.pressing("left") and 2 or 1,12,28)
    a.sprite(s.pressing("right") and 4 or 3,156,28)
  end
end

local function panels(g,a,s)
  if s.marks then
    a.screen(12,10,168,40)
    for i=0,5 do
      a.cell(common,144,147,i*2+floor(s.marks/2^i)%2,143,191+32*(i%2),48+24*floor(i/2))
    end
    put(g,g.text:get(9,84),212,116,plain,"center")
    put(g,g.text:get(9,85),212,140,plain,"center")
  end
  if s.menu and s.menu.rows then
    local first=7-#s.menu.rows
    for i,row in ipairs(s.menu.rows) do
      a.plate(g.text:get(9,row[1]),168,24*(first+i-1)-8,88,i==#s.menu.rows)
    end
  end
  if s.message then
    local lines=select(2,s.message:gsub("\n","\n"))+1
    require("src.core.game5.View").frame(g,0,176-16*lines,s.narrow and 168 or 256,16*lines+16)
    put(g,s.message,8,184-16*lines,ink)
  end
  if s.asking then
    g.options.buttons:draw(g.text:get(9,110),192,96,64,s.asking.at==1)
    g.options.buttons:draw(g.text:get(9,111),192,120,64,s.asking.at==2)
  end
end

local function footer(g,a,s)
  if s.message and not s.narrow then return end
  local lg=love.graphics
  lg.setColor(1,1,1)
  local look=s.footer()
  if look.label then a.plate(g.text:get(9,look.label),0,168,96) end
  if look.close then a.cell(common,20,21,0,19,200,168) end
  if look.back then a.cell(common,20,21,look.back=="dim" and 15 or 1,19,232,168) end
  if look.summary then a.cell(View.path,64,65,look.summary=="dim" and 2 or 0,a.keys,112,168,4) end
end

function View.draw(g)
  local a,s=art(g),g.service
  if s.reading then return View.upper(g) end
  local lg=love.graphics
  lg.setColor(1,1,1)
  wallpaper(g,a,s)
  local mons=g.player.boxes[s.current] or {}
  local faint=s.dimmed()
  for i=1,30 do
    local mon=mons[i]
    if mon and not hidden(s,s.current,i) and s.lifted~=i then
      local x,y=View.spot(s,i)
      icon(g,a,mon,x,y,faint or s.mode=="items" and not (mon.item and mon.item>0))
    end
  end
  if s.side=="list" then lists(g,a,s) end
  if s.trayOpen or s.side=="tray" then tray(g,a,s) end
  if s.canQuick then a.sprite(s.quick and 13 or 14,128,6) end
  lg.draw(a.footer)
  footer(g,a,s)
  panels(g,a,s)
  local held=s.held
  if s.lifted then
    local x,y=View.spot(s,s.lifted)
    local mon=s.at(s.lifted)
    if mon and s.mode=="items" then outlined(function(l,t) a.item(mon.item,l,t) end,x-8,y-4)
    elseif mon then outlined(function(l,t) g.battle:icon(mon,l-16,t-16,0) end,x,y) end
  end
  if s.busy then return end
  local place=s.places()[s.cursor]
  local x,y=place.x,place.y
  local row=s.side=="list" and type(s.cursor)=="string" and s.cursor:match("^l(%d)")
  if row then
    row=34*tonumber(row)
    a.sprite(5,206,row+18)
    put(g,View.name(g,(s.scroll+row/34-2)%s.boxes+1),206,row+10,title,"center")
    lg.setColor(1,1,1)
  end
  if s.dragging then x,y=s.dragging[1],s.dragging[2]-4 end
  if held and held.kind=="item" then outlined(function(l,t) a.item(held.item,l,t) end,x-16,y-4)
  elseif held then outlined(function(l,t) g.battle:icon(held.mon,l-16,t-16,0) end,x,y+4) end
  if not s.touch then a.sprite(s.quick and 10 or 6,x,y) end
end

return View
