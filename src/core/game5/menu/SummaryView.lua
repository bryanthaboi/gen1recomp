-- The Summary's two screens, overlay 131. a/0/7/8 holds its art and text
-- banks 158, 170 and 188 its words.
local Species = require("src.core.game5.Species")
local Art=require("src.core.game4.UiArt")
local Animation=require("src.import.gen5.Animation")
local Binary=require("src.import.gen5.Binary")
local DSArt=require("src.mods.DSArt")
local Gear=require("src.core.game5.battle.Gear")
local Graphics=require("src.import.gen5.Graphics")
local Identity=require("src.core.game5.Identity")
local Pokerus=require("src.core.game5.Pokerus")
local Ready=require("src.core.game5.menu.Ready")
local View={path="a/0/7/8"}
local floor,max,min=math.floor,math.max,math.min
local common="a/0/8/3"

local function rgb(r,g,b) return {r/255,g/255,b/255} end
-- a/0/2/3 member 5
local ink={color=rgb(90,82,82),shadow=rgb(165,165,173)}
local white={color=rgb(255,255,255),shadow=ink.shadow}
local blue={color=rgb(0,0,214),shadow=rgb(115,148,255)}
local red={color=rgb(198,0,0),shadow=rgb(255,115,115)}
-- Overlay 131 0x021d524c and 0x021d5254
local raised={color=white.color,shadow=rgb(206,148,156)}
local lowered={color=white.color,shadow=rgb(148,148,214)}

local panelInk={color=white.color,shadow=rgb(123,123,123)}

local function put(g,text,x,y,look,align)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,align=align,spacing=16})
end

local function colored(g,text,x,y)
  for line in (text.."\n"):gmatch("(.-)\n") do
    local at,look=x,ink
    for tag,part in ("{ff00:0}"..line):gmatch("{ff00:(%d)}([^{]*)") do
      look=tag=="2" and blue or ink
      put(g,part,at,y,look)
      at=at+g.font:width(part)
    end
    y=y+16
  end
  return y
end

local function fill(text,values)
  return (text:gsub("{01%x%x:(%d+)}",values):gsub("{02%x%x:(%d+)}",values))
end

local shade
local function shadow()
  shade=shade or love.graphics.newShader([[
    vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
      return vec4(0.0,0.0,0.0,Texel(tex,uv).a*0.115);
    }
  ]])
  return shade
end

-- Overlay 131 0x021d5d38. Colors glow over 64 frames, in 16 steps here.
local function glow(time) return floor(8*(math.sin(time*60*math.pi/32)+1)+0.5) end

local function tint(file,change)
  local start=assert(file:find("TTLP",1,true),"Missing Summary colors")+0x18
  local bytes={}
  for at,color in pairs(change(function(i)
    local a,b=file:byte(start+2*i,start+2*i+1)
    return a+256*b
  end)) do bytes[#bytes+1]={start+2*at,color} end
  table.sort(bytes,function(a,b) return a[1]<b[1] end)
  local out,last={},1
  for _,v in ipairs(bytes) do
    out[#out+1]=file:sub(last,v[1]-1)..string.char(v[2]%256,floor(v[2]/256))
    last=v[1]+2
  end
  return table.concat(out)..file:sub(last)
end

local function mix(from,to,t)
  local out=0
  for shift=0,10,5 do
    local a,b=floor(from/2^shift)%32,floor(to/2^shift)%32
    out=out+floor(a+(b-a)*t+0.5)*2^shift
  end
  return out
end

local tabGlow={{0x5a94,0x7fff},{0x4a10,0x7fff},{0x398c,0x5e52},{0x39ad,0x5231}}
local glows={
  [3]=function(_,t)
    local out={}
    for i,v in ipairs(tabGlow) do out[3*16+5+i]=mix(v[1],v[2],t) end
    return out
  end,
  [5]=function(get,t)
    local out={}
    for i=0,15 do out[16+i]=mix(get(i),get(16+i),t) end
    return out
  end,
  [4]=function(get,t)
    local out={}
    for i=12,14 do out[i]=mix(get(i),0x7fff,t*10/31) end
    return out
  end,
}

local function load(g)
  local cart=g.cart
  local a={cells={},screens={},footer=Art.screen(cart,common,28,29,27)}
  g.summaryArt=a
  function a.screen(id,upper,title)
    a.screens[id]=a.screens[id] or Art.screen(cart,View.path,title and 9 or upper and 10 or 8,id,upper and 1 or 0)
    love.graphics.setColor(1,1,1)
    love.graphics.draw(a.screens[id],0,0)
  end
  -- The grid slides up and left a pixel every four frames.
  function a.grid(upper,time)
    local id=upper and 71 or 70
    if not a.screens[id] then
      a.screens[id]=Art.screen(cart,View.path,upper and 10 or 8,id,upper and 1 or 0)
    end
    local at=-floor(time*15)%16-16
    for x=0,1 do for y=0,1 do love.graphics.draw(a.screens[id],at+256*x,at+192*y) end end
  end
  -- Overlay 131 blends each page 13/16 over 15/16 of the grid.
  function a.page(id,upper)
    local lg=love.graphics
    a.screens[id]=a.screens[id] or Art.screen(cart,View.path,upper and 10 or 8,id,upper and 1 or 0)
    lg.setBlendMode("alpha","premultiplied")
    lg.setColor(13/16,13/16,13/16,1/16)
    lg.draw(a.screens[id],0,0)
    lg.setBlendMode("alpha")
    lg.setColor(1,1,1)
  end
  function a.cell(path,tiles,cells,index,pal,x,y,stride,bank)
    local key=path..":"..tiles..":"..index..":"..pal..":"..(bank or "")
    a.cells[key]=a.cells[key] or Art.cell(cart,path,tiles,cells,index,pal,bank,stride)
    a.cells[key](x,y)
  end
  function a.mark(sequence,x,y,since)
    a.marks=a.marks or assert(Animation.nanr(Art.member(cart,View.path,131)))
    a.cell(View.path,14,80,Animation.frame(a.marks,sequence,(g.time-(since or 0))*60).index,2,x,y,4)
  end
  local rows,colors={},{}
  local function lit(pal,step)
    colors[pal]=colors[pal] or {}
    if not colors[pal][step] then
      colors[pal][step]=tint(Art.member(cart,View.path,pal),function(get) return glows[pal](get,step/16) end)
    end
    return colors[pal][step]
  end
  function a.lit(tiles,cells,index,pal,x,y)
    local step=glow(g.time)
    local key=tiles..":"..index..":lit:"..step
    a.cells[key]=a.cells[key] or Art.cell(cart,View.path,tiles,cells,index,lit(pal,step),nil,4)
    a.cells[key](x,y)
  end
  function a.row(chosen,x,y)
    local step=chosen and glow(g.time) or -1
    rows[step]=rows[step] or Art.tiles(cart,View.path,12,chosen and lit(4,step) or 4,17,3,{first=chosen and 51 or 0})
    love.graphics.draw(rows[step],x,y)
  end
  return a
end

local function art(g) return g.summaryArt or load(g) end

-- ARM9 0x020275ec
local typeBank={[0]=0,0,1,1,0,0,2,1,0,0,1,2,0,1,1,2,0}
local function typeIcon(a,kind,x,y)
  a.cell(common,34+kind,61,0,33,x,y,nil,typeBank[kind])
end

-- The type and the category of a move, at their own places.
function View.kinds(g,move,x,y,x2,y2)
  local a=art(g)
  typeIcon(a,move.kind,x,y)
  a.cell(common,56+move.category,61,0,33,x2,y2,nil,move.category==2 and 1 or 0)
end

-- ARM9 0x020276c4
local ailment={1,3,2,5,4,4}
local function status(mon)
  local kind=ailment[mon.status]
  return kind and mon.hp==0 and 6 or kind
end

-- Overlay 131 0x021d785c. The shadow is the same picture leaning 60 degrees
-- back, seen by a camera at (-camera, 0, 101).
local lean
local function portrait(g,s)
  local lg,mon,rub=love.graphics,s.mon,s.rub
  local id=mon.egg and (mon.id==490 and 651 or 650) or mon
  local look=rub.look
  local turn=math.atan(look.camera/101)
  local c,z=math.cos(turn),math.sin(turn)
  local x,y=(216+rub.shift)*c+1,120
  lean=lean or love.math.newTransform()
  lean:setMatrix(look.wide*c,look.tall*z*0.866,0,x+(4.7-0.866*rub.lift)*c-28*z,0,look.tall/2,0,y-rub.lift/2,0,0,1,0,0,0,0,1)
  lg.push("all")
  lg.setShader(shadow())
  lg.applyTransform(lean)
  g.battle:sprite(id,0,0,1,rub.time,rub.back,true)
  lg.pop()
  g.battle:sprite(id,x,y-rub.lift,1,rub.time,rub.back,true)
end

local function header(g,a,mon)
  local text=g.text
  local ball=mon.ball or 4
  put(g,g.battle:label(mon),177,1,ink)
  if not mon.egg then
    if mon.gender==0 then put(g,text:get(158,1),241,1,blue)
    elseif mon.gender==1 then put(g,text:get(158,2),241,1,red) end
    if DSArt.level(mon,"summary") then put(g,fill(text:get(158,3),{["0"]=mon.level}),161,17,ink) end
    local state=status(mon)
    if state then a.cell(common,12,13,state,11,241,31)
    elseif Pokerus.contagious(mon) then a.cell(common,154,157,0,153,236,26) end
  end
  love.graphics.setColor(1,1,1)
  a.cell(common,111+ball,137,0,86+ball,168,8)
  put(g,text:get(158,4),162,137,ink)
  put(g,text:get(54,mon.item or 0),158,153,ink)
  love.graphics.setColor(1,1,1)
  local marks=mon.markings or 0
  for i=0,5 do a.cell(common,144,147,i*2+floor(marks/2^i)%2,143,208+8*i,128) end
  if mon.shiny and not mon.egg then a.cell(common,144,147,12,143,164,128) end
  if Pokerus.over(mon) and not mon.egg then a.cell(common,144,147,13,143,176,128) end
end

-- ARM9 0x0202f688 and 0x0202f6d8
function View.place(g,id)
  if id<0x7531 then return g.text:get(89,id<117 and id or 2) end
  if id<0x9c41 then
    local at=id-0x7531
    return g.text:get(at<14 and 92 or 89,at<14 and at or 2)
  end
  if id<0xea61 then
    local at=id-0x9c41
    return g.text:get(at<109 and 90 or 89,at<109 and at or 2)
  end
  local at=id-0xea61
  return g.text:get(91,at<3 and at or 0)
end

-- Overlay 131 +0x45a8
local origins={}
for _,v in ipairs({1,2,3}) do origins[v]={0x7536,true} end
for _,v in ipairs({4,5}) do origins[v]={0x7534,true} end
for _,v in ipairs({7,8}) do origins[v]={0x7535} end
for _,v in ipairs({10,11,12}) do origins[v]={0x7537} end
origins[15]={0x7538,true}
View.origins=origins

local function story(g,mon)
  local own=Identity.own(g.player,mon)
  local egg,met=mon.eggLocation or 0,mon.metLocation or 0
  local fateful=mon.fateful
  if mon.egg then return (fateful and 0x55 or 0x53)+(own and 0 or 1),met,egg end
  local id
  if met==0x7531 then
    local from=origins[mon.origin] or {0x7539}
    id=(fateful and 0x2d or 0x29)+(from[2] and 2 or 0)
    met=from[1]
  elseif met>=0x753a and met<=0x753d and fateful then return 0x31+met-0x753a,met,egg
  elseif fateful then id=egg~=0 and 0x23 or 0x21
  elseif egg==0 then id=met==0x7532 and 0x1b or 0x19
  else id=egg>0xea60 and 0x1f or 0x1d end
  return id+(own and 0 or 1),met,egg
end

function View.memo(g,mon)
  local text=g.text
  local id,met,egg=story(g,mon)
  local on,laid=mon.metOn,mon.eggOn
  local body=text:get(188,id)
  if not on then body=body:gsub("{0201:1}[^\n]*\n","") end
  if not laid then body=body:gsub("{0201:6}[^\n]*\n","") end
  on,laid=on or {0,0,0},laid or {0,0,0}
  body=fill(body,{["0"]=("%02d"):format(on[1]),["1"]=on[2],["2"]=on[3],["3"]=mon.metLevel or mon.level,
    ["4"]=View.place(g,met),["5"]=("%02d"):format(laid[1]),["6"]=laid[2],["7"]=laid[3],["8"]=View.place(g,egg)})
  if mon.egg then
    local left=mon.friendship or 0
    return body.."\n"..text:get(188,left<6 and 0x57 or left<11 and 0x58 or left<=40 and 0x59 or 0x5a)
  end
  local best,stat=-1,0
  local first=(mon.pid or 0)%6
  for i=0,5 do
    local k=(first+i)%6
    local iv=mon.ivs and mon.ivs[k+1] or mon.iv
    if iv>best then best,stat=iv,k end
  end
  return text:get(188,mon.nature or 0).."\n"..body.."\n"..text:get(188,0x35+stat*5+best%5)
end

local function dexNumber(g,mon)
  if g.player.nationalDex==true then return ("%03d"):format(Species.national(mon.id)) end
  local n=Species.unova(g.cart,mon.id)
  return n==999 and g.text:get(158,22) or ("%03d"):format(n)
end

local function info(g,mon)
  local text,a=g.text,art(g)
  for i,id in ipairs({8,10,12,13,15,17}) do put(g,text:get(158,id),17,16*i-7,white) end
  put(g,text:get(158,19),17,121,white)
  put(g,dexNumber(g,mon),81,9,mon.shiny and red or ink)
  put(g,text:get(70,mon.id),81,25,ink)
  local species=g.battle.data:personal(mon.id,mon.form)
  love.graphics.setColor(1,1,1)
  typeIcon(a,species.kind,96,48)
  if species.secondary~=species.kind then typeIcon(a,species.secondary,130,48) end
  local p=g.player
  local girl=mon.otGender==1
  if mon.otName==nil then girl=p.gender=="girl" end
  put(g,mon.otName or p.name,81,57,girl and red or blue)
  put(g,("%05d"):format(Identity.origin(p,mon)%65536),81,73,ink)
  put(g,tostring(mon.exp),81,105,ink)
  local from,to=species.exp[mon.level],species.exp[mon.level+1]
  put(g,tostring(to and to-mon.exp or 0),81,137,ink)
  if to then
    local n=floor(64*(mon.exp-from)/(to-from))
    love.graphics.setColor(blue.color)
    love.graphics.rectangle("fill",80,155,max(mon.exp>from and 1 or 0,n),3)
  end
end

-- Overlay 131 0x021da0b0: colors 5 to 10 of a/0/8/3 member 1.
local bar={{5,6},{9,10},{7,8}}
local order={2,3,5,6,4}
local function stats(g,a,mon)
  local text,data=g.text,g.battle.data
  put(g,text:get(158,110),89,33,white)
  put(g,tostring(mon.hp),153,33,ink,"right")
  put(g,text:get(158,117),157,33,ink)
  put(g,tostring(mon.maxHp),185,33,ink,"right")
  local nature=mon.nature or 0
  local up,down=floor(nature/5)+2,nature%5+2
  for i,k in ipairs(order) do
    local y=41+16*i
    put(g,text:get(158,110+i),65,y,up~=down and (k==up and raised or k==down and lowered) or white)
    put(g,tostring(data:stat(mon,k)),169,y,ink,"right")
  end
  local ability=Gear.ability(g.battle,mon)
  put(g,text:get(158,116),53,145,white)
  put(g,text:get(182,ability),113,145,ink)
  put(g,text:get(183,ability),53,161,ink)
  love.graphics.setColor(1,1,1)
  a.cell(common,2,5,0,1,159,52)
  if mon.hp>0 then
    local ratio=mon.hp/mon.maxHp
    local n=max(1,floor(48*ratio))
    local look=ratio>0.5 and 1 or ratio>0.2 and 2 or 3
    a.colors=a.colors or Graphics.nclr(Art.member(g.cart,common,1)).colors
    for row,at in ipairs(bar[look]) do
      local color=a.colors[at+1]
      love.graphics.setColor(rgb(color.r,color.g,color.b))
      love.graphics.rectangle("fill",136,50+row,n,1)
    end
  end
end

local function detail(g,a,s)
  local text,mon=g.text,s.mon
  local slot=mon.moves[s.select.index]
  local move=g.battle.data:move(s.asking and s.learn or slot and slot.id or s.learn)
  put(g,text:get(158,149),81,49,white)
  put(g,text:get(158,147),81,65,white)
  put(g,text:get(158,148),81,81,white)
  if move.power<2 then put(g,text:get(158,154),167,65,ink)
  else put(g,tostring(move.power),173-4*#tostring(move.power),65,ink) end
  if move.accuracy==0 or move.accuracy>100 then put(g,text:get(158,154),167,81,ink)
  else put(g,tostring(move.accuracy),173-4*#tostring(move.accuracy),81,ink) end
  put(g,text:get(202,move.id),9,105,ink)
  if s.warned then put(g,text:get(158,156),32,160,white) end
  love.graphics.setColor(1,1,1)
  a.cell(common,56+move.category,61,0,33,172,56,nil,move.category==2 and 1 or 0)
end

local function ribbon(g,a,s)
  local row=s.ribbons[s.ribbon]
  put(g,g.text:get(170,row.index),41,57,ink)
  put(g,g.text:get(170,80+row.index),9,129,ink)
  love.graphics.setColor(1,1,1)
  a.cell(View.path,row.picture,82,0,6,128,100,4,row.palette)
end

function View.upper(g)
  local a,s=art(g),g.service
  local mon=s.mon
  love.graphics.setColor(1,1,1)
  a.grid(true,g.time)
  if s.select then
    a.page(74,true) a.screen(76,true,true)
    return detail(g,a,s)
  end
  if s.page==2 then
    a.page(s.ribbon and 68 or 67,true) a.screen(69,true,true)
    if s.ribbon then ribbon(g,a,s) end
    return
  end
  if s.page==1 then
    a.page(73,true) a.screen(75,true,true)
    return stats(g,a,mon)
  end
  a.page(64,true) a.screen(65,true,true)
  colored(g,View.memo(g,mon),33,41)
end

local function moves(g,a,s)
  local text,data,mon=g.text,g.battle.data,s.mon
  local select=s.select or {}
  for i=1,(s.learn or 0)>0 and 5 or 4 do
    local slot=mon.moves[i]
    local y=i==5 and 160 or 32*i-16
    local state=i==select.picked and 10 or i==select.index and 5 or 0
    love.graphics.setColor(1,1,1)
    if i==5 and s.asking then
      a.cell(View.path,15,81,16,5,8,y,4)
      put(g,(text:get(158,193):gsub("{[^}]*}","")),76,y+9,panelInk,"center")
    else
      if state==5 then a.lit(15,81,i-1+state,5,8,y)
      else a.cell(View.path,15,81,i-1+state,5,8,y,4) end
      if i==5 then slot={id=s.learn,pp=data:move(s.learn).pp} end
      put(g,data:move(slot and slot.id or 0).name,51,y+2,panelInk)
      if slot then
        love.graphics.setColor(1,1,1)
        typeIcon(a,data:move(slot.id).kind,34,y+9)
        put(g,text:get(158,135),61,y+17,panelInk)
        put(g,tostring(slot.pp),105,y+17,panelInk,"right")
        put(g,text:get(158,117),105,y+17,panelInk)
        put(g,tostring(data:pp(slot)),113,y+17,panelInk)
      else put(g,text:get(158,153),97,y+17,panelInk) end
    end
  end
  love.graphics.setColor(1,1,1)
  if not s.select then return end
  a.mark(0,8,select.index==5 and 160 or 32*select.index-16)
  if select.picked then
    a.mark(5,8,32*select.picked-16,select.since)
    if s.held then a.mark(select.picked==1 and 3 or select.picked==#mon.moves and 4 or 2,8,32*select.picked-16) end
  end
  local species=data:personal(mon.id,mon.form)
  typeIcon(a,species.kind,208,120)
  if species.secondary~=species.kind then typeIcon(a,species.secondary,240,120) end
end

local function ribbons(g,a,s)
  local lg=love.graphics
  for i,row in ipairs(s.ribbons) do
    local y=24*i-16-s.scroll
    if y>-32 and y<192 then
      lg.setColor(1,1,1)
      a.row(i==s.ribbon,8,y)
      put(g,fill(g.text:get(170,160+row.kind),{["0"]=("%02d"):format(row.number)}),18,y+6,panelInk)
    end
  end
end

local function footer(g,a,s)
  local lg=love.graphics
  lg.setColor(1,1,1)
  lg.draw(a.footer)
  local tabs=s.mon.egg and 1 or #s.ribbons>0 and 3 or 2
  if s.select or s.ribbon then return a.cell(common,20,21,1,19,232,168) end
  for i=0,tabs-1 do
    if s.page==i then a.lit(11,78,i+3,3,40*i,168) else a.cell(View.path,11,78,i,3,40*i,168,4) end
  end
  if s.ready then Ready.box(g,7+s.page,124,172) end
  a.cell(common,20,21,s.more(-1) and 3 or 17,19,144,168)
  a.cell(common,20,21,s.more(1) and 2 or 16,19,168,168)
  if s.ready then a.cell(common,20,21,0,19,200,168) end
  a.cell(common,20,21,1,19,232,168)
end

function View.draw(g)
  local a,s=art(g),g.service
  if s.reading then return View.upper(g) end
  local mon=s.mon
  love.graphics.setColor(1,1,1)
  a.grid(false,g.time)
  a.page(s.page==2 and 66 or s.page==0 and not mon.egg and 63 or 72)
  portrait(g,s)
  header(g,a,mon)
  if s.page==0 and not mon.egg then info(g,mon)
  elseif s.page==1 and not s.learn then moves(g,a,s)
  elseif s.page==2 then ribbons(g,a,s) end
  footer(g,a,s)
  if s.learn then moves(g,a,s) end
end

return View
