-- ov088 scrolls a list taller than the upper LCD. The missing rows aren't
-- on the lower LCD. Use the same cartridge frames and messages as the
-- preview, keeping the live trainer, location and counters on Continue.
local Art=require("src.core.game4.UiArt")
local Title=require("src.core.game5.menu.Title")
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}
local messages={[0]=0,1,2,4,5,3,7,6}
local white={color={1,1,1},shadow={0,0,0}}

local function background(game)
  if not game.titleArt then
    local a=Title.art(game.cart)
    a.new=Art.cell(game.cart,"a/0/3/5",8,10,0,9,0)
    a.quad=love.graphics.newQuad(0,0,256,192,256,192)
    a.labels={}
    for kind,id in pairs(messages) do a.labels[kind]=game.text:get(179,id) end
    game.titleArt=a
  end
  love.graphics.draw(game.titleArt.bg)
end

-- Cut blank lines between sections, never scale the trainer or the text.
-- With six or seven commands move the play time alongside the heading.
local function card(game,f,view,p)
  local g=love.graphics
  local state=view.state.title
  local ready=bit.band(f.flags,C.BLACK_TITLE_MENU)~=0
  if ready and f.title_cursor~=0 and not state.card and p.source==16 then
    -- Retain the unselected card while the native cursor scrolls it away.
    state.card=g.newImage(game.screens[1])
    state.card:setFilter("nearest","nearest")
  end
  local image=(not ready or f.title_cursor~=0) and state.card or game.textures[1]
  local q=game.titleArt.quad
  local function strip(x,y,w,h,dx,dy)
    q:setViewport(x,16+y,w,h)
    g.draw(image,q,dx,p.dy+dy)
  end
  strip(24,0,204,23,24,0)
  if p.dh==112 then return strip(28,23,200,89,28,23) end
  strip(28,31,200,33,28,23)
  if p.dh==76 then
    strip(28,72,200,16,28,56)
    strip(38,88,72,14,144,4)
  else
    strip(28,72,200,32,28,56)
  end
  strip(28,108,200,4,28,p.dh-4)
end

local function command(game,f,view,p)
  local art=game.titleArt
  local kind=f.title_rows[p.titleIndex]
  local mid=p.dy+math.floor(p.dh/2)
  love.graphics.draw(p.titleIndex==f.title_cursor and art.selected or art.short,24,p.dy,0,1,p.dh/24)
  game.font:draw(art.labels[kind],40,p.dy+math.floor((p.dh-15)/2),white)
  -- The unlock flags aren't in the row list. Check the red NEW sprite
  -- when its row is on the LCD, including a partially visible last row.
  if kind==3 or kind==4 or kind==7 then
    if p.source>=0 and p.source+11<192 and bit.band(f.flags,C.BLACK_TITLE_MENU)~=0 then
      local r,g=view:pixel(1,188,p.source+11)
      view.state.title.new[kind]=r>g+80
    end
    if view.state.title.new[kind] then art.new(208,mid) end
  end
end

function M.layout(f,view)
  if f.root~=88 or f.sub~=2 or bit.band(f.flags,C.BLACK_FIELD_CHOICE)~=0
      or f.title_rows[0]~=0 or f.title_rows[1]~=1 then
    view.state.title=nil
    return
  end
  local last=1
  while last<7 and f.title_rows[last+1]<8 do last=last+1 end
  if last<3 then return end
  -- The select flag drops for four frames on each cursor move. Check
  -- both sides of the right border to exclude solid message windows.
  if bit.band(f.flags,C.BLACK_TITLE_MENU)==0 then
    local _,edge=view:pixel(1,222,155)
    local _,outside=view:pixel(1,224,155)
    if edge-outside<100 then return end
  end
  if not view.state.title or view.state.title.slot~=f.slot then
    view.state.title={slot=f.slot,new={}}
  end
  local first=f.title_cursor==0 and f.title_y+112 or f.title_y-24*(f.title_cursor-1)
  local y,height,row=Title.layout(last)
  -- When switching from dual mid-scroll, show Continue as a regular
  -- command until the full card has come into view.
  if first<112 and not view.state.title.card then y,height,row=(7-last)*12,0,24 end
  local layout={base=0,{draw=background}}
  if height>0 then
    layout.titleArrow=y+height/2-6
    layout[#layout+1]={draw=card,screen=1,titleIndex=0,dy=y,dh=height,
      source=first-112,y=16,h=112}
    y=y+height
  end
  for i=height>0 and 1 or 0,last do
    layout[#layout+1]={draw=command,screen=1,titleIndex=i,dy=y,dh=row,
      source=first+(i-1)*24,x=24,dx=24,w=204}
    y=y+row
  end
  return layout
end

return M
