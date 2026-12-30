-- The Unova and National Pokédex diplomas, overlays 221 and 222.
local Art=require("src.core.game4.UiArt")
local Diploma={}
local art="a/2/0/2"

-- Overlay 221 0x021ba178, 0x021ba140 and 0x021b9c44. Overlay 222 0x021ba224, 0x021ba1d8 and 0x021b9d28.
local pages={
  [0]={tiles=4,map=6,palette=1,sequence=1,x=15,y=13,color=0x256c,shadow=0x4a74,
    {0,8,24,240},{1,8,56,240},{3,8,128,240}},
  [1]={tiles=5,map=7,palette=2,sequence=0,x=18,y=17,color=0x1d29,shadow=0x3210,
    {4,56,32,160},{6,56,64,160},{5,48,136,160}},
}

local function rgb(c)
  return {c%32/31,math.floor(c/32)%32/31,math.floor(c/1024)%32/31}
end

local function ticks(g,from) return math.floor((g.time-from)*60+1e-6) end

function Diploma.show(g,kind,seen)
  assert(pages[kind],"unsupported picture")
  assert(g.cart:archive(art).count==10,"Missing or damaged diploma data. Please re-import Black.")
  g.mode,g.diploma="diploma",{kind=kind,fresh=seen==0,at=g.time}
  if seen==0 then g.audio:fanfare(0x524) end
  coroutine.yield()
  g.diploma.close=g.time
  require("src.core.game5.Scenes").timed(g,"diploma",9/60)
  g.diploma=nil
end

-- Overlay 221 0x021b97c4. A new diploma waits for its slide and jingle.
function Diploma.ready(g)
  local d=g.diploma
  if not d or d.close then return false end
  if d.fresh then return ticks(g,d.at)>=32 and not g.audio:fanfarePlaying() end
  return ticks(g,d.at)>=8
end

local function load(g,d,page)
  local cart=g.cart
  local gender=g.player.gender=="girl" and 6 or 13
  local a={page=Art.screen(cart,art,page.tiles,page.map,page.palette,{opaque=true}),
    panel=Art.screen(cart,"a/0/3/0",gender+1,3,gender,{opaque=true}),
    bank=assert(require("src.import.gen5.Animation").nanr(cart:member(art,9))),cells={},text={}}
  for i,window in ipairs(page) do
    local text=g.text:get(1,window[1],true):gsub("{0100:%d+}",function() return g.player.name end)
    local align=text:find("{bd02:",1,true) and "center" or text:find("{bd03:",1,true) and "right" or "left"
    a.text[i]={text=text:gsub("{[^}]*}",""),align=align,y=window[3],
      x=window[2]+(align=="center" and window[4]/2 or align=="right" and window[4]-1 or 0)}
  end
  a.color,a.shadow=rgb(page.color),rgb(page.shadow)
  d.art=a
  return a
end

function Diploma.draw(g,index)
  local d,lg=g.diploma,love.graphics
  if not d then return end
  local page=pages[d.kind]
  local a=d.art or load(g,d,page)
  local tick=ticks(g,d.at)
  lg.setColor(1,1,1,1)
  if index==2 then lg.draw(a.panel)
  else
    local top=d.fresh and math.min(0,2*tick-64) or 0
    lg.draw(a.page,0,top)
    for _,t in ipairs(a.text) do
      g.font:draw(t.text,t.x,t.y+top,{align=t.align,color=a.color,shadow=a.shadow,spacing=16})
    end
    local frame=require("src.import.gen5.Animation").frame(a.bank,page.sequence,tick)
    local id=frame.index
    a.cells[id]=a.cells[id] or Art.cell(g.cart,art,3,8,id,0)
    a.cells[id](page.x+frame.translate_x,page.y+top+frame.translate_y)
  end
  local level=d.close and 17-2*ticks(g,d.close) or tick==0 and 0 or 2*tick+1
  lg.setColor(0,0,0,1-math.max(0,math.min(16,level))/16)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1,1)
end

return Diploma
