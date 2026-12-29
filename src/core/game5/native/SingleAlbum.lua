-- Mystery Gift and Mic Test own the root process. The manual runs as a field app.
-- Keep the cartridge's menus, card art and illustrations at native size.
local M={}

local function drawButton(game,_,_,p)
  game.options.buttons:draw(p.label,p.dx,p.dy,p.dw,false)
end
local function button(label,x,y,w,action)
  return {draw=drawButton,dx=x,dy=y,dw=w,dh=24,label=label,action=action}
end
local function hit(action,x,y,w,h)
  return {hidden=true,action=action,dx=x,dy=y,dw=w,dh=h}
end

-- ov168 keeps its meter and animation above y135 on the upper LCD.
-- Reflow the four lines in IRBO's message bank 65 into three at 1:1
-- beside the original Back target. Only the plain window fill stretches.
local mic={base=1,{screen=2,x=176,y=160,w=80,h=32,dx=176,dy=160}}
local function strip(x,y,w,h,dx,dy,dw)
  mic[#mic+1]={screen=2,x=x,y=y,w=w,h=h,dx=dx,dy=dy,dw=dw,action="none"}
end
strip(26,36,86,5,2,135)
strip(144,36,86,5,88,135)
strip(26,41,4,43,2,140)
strip(200,41,24,43,6,140,164)
strip(226,41,4,43,170,140)
strip(26,119,86,8,2,183)
strip(144,119,86,8,88,183)
strip(40,50,98,13,11,140) -- Say something into
strip(40,66,18,13,113,140) -- the
strip(62,66,61,13,11,155) -- microphone.
strip(40,82,84,13,76,155) -- The Pokémon will
strip(129,82,70,13,11,170) -- start singing
strip(40,98,79,13,85,170) -- if it's working.

-- ov225's manual has Previous / Next at x16 and x80 and the original
-- exit controls on the right. Only the reader has a dark title band.
local reader={base=2,button("Image",118,168,72,"other")}
local function manual(view)
  local r,g,b=view:pixel(2,0,0)
  if r==g and b>r+12 and r>30 then return reader end
  return 2
end

local function cursor(view,x,y)
  local r,g,b=view:pixel(1,x,y)
  return r>224 and g<218 and b>65
end

-- MYSTERY_UTIL_SetVoice moves one row per key and wraps at the ends.
-- A tap on another option moves toward it. Only a selected row gets A.
local rows={13,41,69,101}
local function menu(view)
  for index,y in ipairs(rows) do
    if cursor(view,42,y) then
      local layout={base=1}
      for i,top in ipairs(rows) do
        local dir=(i-index)%4
        local key=dir==0 and "a" or (dir==3 or dir==2 and i<index) and "up" or "down"
        layout[i]=hit(key,32,top-2,i==4 and 88 or 192,26)
      end
      return layout
    end
  end
end

-- MYSTERY_ALBUM_SelectHandler uses L/R for pages. The original tap on
-- the lower card animates the gift and does not change the selection.
-- Keep both buttons in the gaps beside the headers. The footers contain
-- the original Sort hint, page count and card receipt date.
local fullCard={base=2,button("Back",130,11,56,"other")}
local function grid(view)
  local col,row
  for j=0,1 do
    for i=0,1 do
      if cursor(view,52+102*i,29+64*j) then col,row=i,j end
    end
  end
  local onBack=cursor(view,210,159)
  if not col and not onBack then return end
  -- Empty slots show a flat grey panel instead of the card heading.
  local r,g,b=view:pixel(2,42,13)
  local filled=col and (r~=g or g~=b)
  local t={base=1,alternate=fullCard,
    hit("l",0,0,42,27),hit("r",214,0,42,27),
    hit("b",175,155,73,30)}
  for j=0,1 do
    for i=0,1 do
      local action
      if onBack then action=j==0 and "down" or "up"
      elseif row~=j then action=j==0 and "up" or "down"
      elseif col~=i then action=i==0 and "left" or "right"
      else action=filled and "other" or "none" end
      t[#t+1]=hit(action,4+120*i,28+64*j,118,63)
    end
  end
  if filled then t[#t+1]=button("View",161,3,48,"other") end
  return t
end

-- The text box at the foot of the Mystery Gift info pages advances
-- with A. Do not bind a blanket confirm over any of the card actions.
local message={base=1,hit("a",2,146,252,44)}
function M.layout(_,f,view)
  if view.state.albumCard and f.root~=121 then view.state.albumCard=nil end
  if f.root==168 then return mic end
  if f.overlay==225 then return manual(view) end
  if f.root~=121 then return end
  local r,g,b=view:pixel(1,0,0)
  local album=r==g and g==b and r>24 and r<65 and grid(view)
  -- A physical B can exit the album while its lower LCD is on display.
  -- The root stays ov121, so clear the temporary view on that transition.
  if view.state.albumCard and not album then view.manual=nil end
  view.state.albumCard=album and view.manual==2
  if album then return album end
  if g>214 and b>227 then
    return menu(view) or (view:pixel(1,88,151)>230 and message or nil)
  end
end
return M
