-- The Record System's teams, overlay 171. Archive a/2/1/3 and text bank 85.
local Art=require("src.core.game4.UiArt")
local Services=require("src.core.game5.menu.Services")
local Fame={}
local path,common,bank="a/2/1/3","a/0/8/3",85
local floor=math.floor
local white={color={232/255,232/255,232/255},shadow={128/255,128/255,128/255}}
local plain={color=white.color,shadow={136/255,96/255,96/255}}
local red={color={240/255,64/255,64/255},shadow={144/255,40/255,40/255}}
local blue={color={96/255,192/255,248/255},shadow={96/255,96/255,128/255}}

-- 0x021dec94: the angle of each place and how dark it is, by team size.
local places={
  {{90,0}},
  {{90,0},{270,12}},
  {{90,0},{210,10},{330,10}},
  {{90,0},{180,7},{270,12},{0,7}},
  {{90,0},{162,8},{234,10},{306,10},{18,8}},
  {{90,0},{150,8},{210,10},{270,12},{330,10},{30,8}},
}
-- 0x021deb50 and 0x021deb56
local speeds,spaces={5,5,5,5,4,4},{0,180,120,90,72,60}
-- 0x021ded24
local touch={{8,32,"left"},{88,112,"right"},{200,224,"x"},{232,256,"b"}}

local function art(g,s)
  if s.art then return s.art end
  local a={cells={},pictures=require("src.core.game5.battle.Art").new(g.cart)}
  s.art=a
  a.stage=Art.screen(g.cart,path,0,2,1)
  a.light=Art.screen(g.cart,path,0,3,1)
  a.bar=Art.screen(g.cart,path,0,4,1)
  a.upper=Art.screen(g.cart,path,5,7,6)
  function a.button(index,x)
    a.cells[index]=a.cells[index] or Art.cell(g.cart,common,20,21,index,19)
    a.cells[index](x,168)
  end
  return a
end

local function put(g,text,x,y,look)
  g.font:draw(text,x,y,{color=look.color,shadow=look.shadow,spacing=16})
  love.graphics.setColor(1,1,1)
end

local function team(s) return s.entries[s.page].party end

local function turnTo(s)
  local list=team(s)
  local set=places[#list]
  s.angles,s.dark={},{}
  for i in ipairs(list) do s.angles[i],s.dark[i]=set[i][1],0 end
end

-- Each Pokémon darkens with its distance from the light, 0x021de76c.
local function shades(s)
  local list,out=team(s),{}
  for i in ipairs(list) do
    out[(s.at-1+i-1)%#list+1]=s.close and places[#list][i][2] or 0
  end
  return out
end

local function spot(angle)
  local a=math.rad(angle)
  return 128+floor(100*math.cos(a)+0.5),88+floor(44*math.sin(a)+0.5)
end

function Fame.advance(g,s)
  local due=floor((g.time-s.started)*60+1e-6)
  while s.ticks<due do
    s.ticks=s.ticks+1
    local goal=shades(s)
    if s.left>0 then
      for i,angle in ipairs(s.angles) do s.angles[i]=(angle+s.speed)%360 end
      s.left=s.left-1
      if s.left==0 then s.shown=s.at end
    end
    for i,dark in ipairs(s.dark) do
      local step=s.shown==s.at and 2 or 1
      if dark<goal[i] then s.dark[i]=math.min(goal[i],dark+step)
      elseif dark>goal[i] then s.dark[i]=math.max(goal[i],dark-step) end
    end
  end
end

-- way is 1 for the next Pokémon, -1 for the one before.
local function spin(g,s,at,way)
  local count=#team(s)
  local slots=(way*(at-s.at))%count
  s.at,s.speed=at,-way*speeds[count]
  s.left=slots*spaces[count]/speeds[count]
  g.audio:effect(0x57b)
end

local function choose(g,s,at)
  if at==s.at then return end
  local x=spot(s.angles[at])
  spin(g,s,at,x<128 and 1 or -1)
end

local function number(text,values)
  return (text:gsub("{020%d:(%d)}",function(n) return values[tonumber(n)] end):gsub("{bd00:%d}",""))
end

function Fame.upper(g)
  local s=g.service
  local a=art(g,s)
  Fame.advance(g,s)
  local lg=love.graphics
  lg.setColor(1,1,1)
  lg.draw(a.upper,0,0)
  local mon=s.close and s.shown and team(s)[s.shown]
  if not mon then return end
  local text=g.text
  local function line(id,with,x,y,look) put(g,(text:get(bank,id):gsub("{.-}",function() return with end)),32+x,56+y,look or plain) end
  line(5,g.battle:name(mon.id),0,0)
  if mon.id~=29 and mon.id~=32 then
    if mon.gender==0 then line(6,"",64,0,blue) elseif mon.gender==1 then line(7,"",64,0,red) end
  end
  local level=text:get(bank,11)
  a.digits=a.digits or require("src.core.game5.Font").new(g.cart,3)
  a.digits:draw(level,112,60,{color=plain.color,shadow=plain.shadow})
  put(g,tostring(mon.level),112+a.digits:width(level),56,plain)
  line(9,mon.nickname or g.battle:name(mon.id),0,24)
  line(10,mon.otName or g.player.name,0,48)
  for i=1,4 do
    local id=mon.moves and mon.moves[i] or 0
    line(11+i,text:get(203,id),(i-1)%2*96,88+floor((i-1)/2)*16)
  end
end

-- What is behind shows through at half its brightness, 0x021dcc0c.
local function glow(a,image)
  local lg=love.graphics
  a.blend=a.blend or lg.newShader([[
    vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
      vec4 c = Texel(tex,uv);
      return vec4(c.rgb,c.a*0.5);
    }]])
  lg.setShader(a.blend)
  lg.setBlendMode("alpha","premultiplied")
  lg.draw(image,0,0)
  lg.setShader()
  lg.setBlendMode("alpha")
end

function Fame.draw(g)
  local s=g.service
  local a=art(g,s)
  Fame.advance(g,s)
  local lg=love.graphics
  lg.setColor(1,1,1)
  lg.draw(a.stage,0,0)
  if s.close then
    glow(a,a.light)
    -- The bar only lets the Pokémon through now.
    lg.setColor(0,0,0)
    lg.draw(a.bar,0,0)
    lg.setColor(1,1,1)
  end
  local order={}
  for i in ipairs(s.angles) do order[i]=i end
  table.sort(order,function(l,r)
    local _,ly=spot(s.angles[l])
    local _,ry=spot(s.angles[r])
    return ly<ry or ly==ry and l>r
  end)
  for _,i in ipairs(order) do
    local shade=1-s.dark[i]/16
    lg.setColor(shade,shade,shade)
    a.pictures:still(team(s)[i],spot(s.angles[i]))
  end
  lg.setColor(1,1,1)
  glow(a,a.bar)
  local entry=s.entries[s.page]
  if s.first then put(g,g.text:get(bank,0),8,0,white)
  else
    local before,after=g.text:get(bank,1):match("^(.-){bd00:5}(.*)$")
    put(g,before,8,0,white)
    put(g,number(after,{[0]=entry.entry}),8+g.font:width(before),0,red)
  end
  local date=number(g.text:get(bank,2),{[0]=("%02d"):format(entry.year%100),("%02d"):format(entry.month),("%02d"):format(entry.day)})
  put(g,date,248-g.font:width(date),0,red)
  if #s.entries>1 then
    a.button(s.close and 18 or 4,8)
    a.button(s.close and 19 or 5,88)
    if not s.close then
      local slash=g.text:get(bank,3)
      local x=40+floor((40-g.font:width(slash))/2)
      local page=tostring(s.page)
      put(g,page,x-g.font:width(page),172,white)
      put(g,slash,x,172,white)
      put(g,tostring(#s.entries),x+g.font:width(slash),172,white)
    end
  end
  a.button(s.close and 14 or 0,200)
  a.button(1,232)
end

function Fame.release(s)
  local a=s.art
  if not a then return end
  for _,name in ipairs({"stage","light","bar","upper"}) do a[name]:release() end
  s.art=nil
end

local function page(g,s,step)
  if #s.entries<2 then return end
  s.page=(s.page-1+step)%#s.entries+1
  s.at,s.shown=1,1
  turnTo(s)
  g.audio:effect(0x54b)
end

local function enter(g,s,at)
  g.audio:effect(0x54c)
  s.close=true
  if at~=s.at then choose(g,s,at) end
end

function Fame.press(g,key)
  local s=g.service
  Fame.advance(g,s)
  if s.left>0 then return end
  local count=#team(s)
  if not s.close then
    if key=="left" then page(g,s,-1)
    elseif key=="right" then page(g,s,1)
    elseif key=="a" then enter(g,s,s.at)
    elseif key=="x" then
      g.audio:effect(0x556)
      g:resume("leave")
    elseif key=="b" then
      g.audio:effect(0x551)
      g:resume()
    end
  elseif key=="b" then
    g.audio:effect(0x551)
    s.close=false
  elseif count>1 and key=="left" then spin(g,s,s.at%count+1,1)
  elseif count>1 and key=="right" then spin(g,s,(s.at-2)%count+1,-1) end
end

function Fame.tap(g,x,y)
  local s=g.service
  Fame.advance(g,s)
  if s.left>0 then return end
  if y>=168 then
    for _,b in ipairs(touch) do
      if x>=b[1] and x<b[2] and (not s.close or b[3]=="b") then return Fame.press(g,b[3]) end
    end
    return
  end
  local best,front
  for i,angle in ipairs(s.angles) do
    local px,py=spot(angle)
    if math.abs(x-px)<48 and math.abs(y-py)<48 and (not front or py>front) then best,front=i,py end
  end
  if not best then return end
  if s.close then choose(g,s,best) else enter(g,s,best) end
end

-- Returns "leave" to log out of the PC as well, and the screen for the fade.
function Fame.open(g,entries,first)
  local list={}
  for i=#entries,1,-1 do list[#list+1]=entries[i] end
  local s={entries=list,first=first,page=1,at=1,shown=1,left=0,ticks=0,started=g.time}
  turnTo(s)
  return Services.open(g,Fame,s),s
end

return Fame
