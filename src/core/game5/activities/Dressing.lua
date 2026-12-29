-- The dressing room. A Prop goes on any marker of the performer that its
-- mask allows, as in overlay 112 +0x18b4.
local Body=require("src.core.game5.activities.MusicalBody")
local Outfit=require("src.core.game5.activities.Outfit")
local Dressing={}
local left,feet,rows,reach=112,148,6,18
local floor=math.floor

local function chosen(s) return s.outfit.props[s.index].id end

local function where(s,id)
  for marker,worn in pairs(s.outfit.placed) do if worn==id then return marker end end
end

local function hang(s,marker)
  local id=chosen(s)
  if not marker or where(s,id)==marker then Outfit.remove(s.outfit,id)
  else Outfit.place(s.outfit,id,marker) end
end

-- Without a pointer, A walks the Prop over its free markers and then
-- puts it away.
local function cycle(s)
  local id=chosen(s)
  local at=where(s,id) or 0
  for _,marker in ipairs(Outfit.fits(s.outfit,id)) do
    if marker>at and not s.outfit.placed[marker] then return hang(s,marker) end
  end
  hang(s)
end

function Dressing.press(g,key)
  local s=g.service
  local n=#s.outfit.props
  if key=="b" or key=="start" then return g:resume() end
  if key=="a" then return cycle(s) end
  if key=="up" then s.index=(s.index-2)%n+1
  elseif key=="down" then s.index=s.index%n+1
  elseif key=="left" then s.index=math.max(1,s.index-rows)
  elseif key=="right" then s.index=math.min(n,s.index+rows) end
end

local function first(s) return floor((s.index-1)/rows)*rows+1 end

local function spots(g,s)
  local marks=s.body:markers(s.mon,g.time,false)
  local base,list=assert(marks[4]),{}
  for _,marker in ipairs(Outfit.fits(s.outfit,chosen(s))) do
    local mark=marks[marker]
    if mark then
      list[#list+1]={marker=marker,x=left/2+mark.x-base.x,y=feet+mark.y-base.y}
    end
  end
  return list
end

function Dressing.tap(g,x,y)
  local s=g.service
  if y>=168 then
    if x>=184 then return g:press("b") end
    return g:press(x<92 and "left" or "right")
  elseif y<24 then return
  elseif x>=left then
    local i=first(s)+floor(y/24)-1
    if s.outfit.props[i] then
      if s.index==i then return cycle(s) end
      s.index=i
    end
    return
  end
  local near,best
  for _,spot in ipairs(spots(g,s)) do
    local away=math.max(math.abs(spot.x-x),math.abs(spot.y-y))
    if away<=reach and (not best or away<best) then near,best=spot.marker,away end
  end
  if near then hang(s,near) end
end

local function drawPerformer(g,s)
  local lg=love.graphics
  local worn={}
  for marker,id in pairs(s.outfit.placed) do worn[marker-7]={id=id} end
  lg.setColor(0.16,0.14,0.28,1)
  lg.rectangle("fill",0,24,left,144)
  lg.setColor(1,1,1,1)
  lg.push()
  lg.translate(left/2,feet)
  s.body:draw(s.mon,g.time,false,0,false,worn)
  lg.pop()
  local id=chosen(s)
  for _,spot in ipairs(spots(g,s)) do
    local own=s.outfit.placed[spot.marker]
    if own==id then lg.setColor(0.98,0.86,0.34,1)
    elseif own then lg.setColor(0.72,0.76,0.84,1)
    else lg.setColor(0.42,0.92,0.62,1) end
    lg.circle("line",floor(spot.x)+0.5,floor(spot.y)+0.5,4)
  end
  lg.setColor(1,1,1,1)
end

function Dressing.draw(g)
  local ui,s,lg=g.options,g.service,love.graphics
  ui:drawHeader(g.battle:label(s.mon))
  g.small:draw(s.outfit.count.." worn   "..s.index.." / "..#s.outfit.props,152,6,ui.ink[8])
  local start=first(s)
  for i=start,math.min(#s.outfit.props,start+rows-1) do
    local y,active,id=(i-start+1)*24,s.index==i,s.outfit.props[i].id
    ui:drawBar(y,active,1,floor(g.time*60))
    local ink=ui.ink[active and 7 or 0]
    g.small:draw(g.text:get(79,id+3),left+18,y+6,ink)
    if s.outfit.used[id] then
      lg.setColor(0.98,0.86,0.34,1)
      lg.rectangle("fill",left+8,y+9,5,5)
      lg.setColor(1,1,1,1)
    elseif #Outfit.fits(s.outfit,id)==0 then g.small:draw("×",left+7,y+6,ink) end
  end
  drawPerformer(g,s)
  ui.buttons:draw("Prev",0,168,88,false)
  ui.buttons:draw("Next",96,168,88,false)
  ui.buttons:draw("Done",184,168,72,false,true)
end

function Dressing.release(s) s.body:release() end

function Dressing.open(g,outfit,mon)
  local screen=require("src.core.game5.menu.Services")
  screen.open(g,Dressing,{outfit=outfit,mon=mon,index=1,body=Body.new(g.cart)})
  return outfit
end

return Dressing
