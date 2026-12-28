-- Single-display views of the cartridge's live battle screens. Every
-- visible command is a crop of its own touch region, including disabled
-- actions, localized labels, PP, move types and party-specific colours.
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}

-- The two prompts are on separate LCDs. ov094 prints the answers at
-- y=48 and y=96. ov067's evolution answers occupy y=40 through y=135.
local question={base=2,
  {screen=1,y=144,h=48,dy=144,action="none"},
}

-- After a catch, overlay 92 keeps running while the Pokédex entry gives
-- way to the nickname prompt. Only the latter has both white button
-- outlines. Preserve the Pokémon, message and native cursor brackets by
-- removing the empty span on either side of each short Yes / No label.
local nickname={base=1}
for i=0,1 do
  local x,y=i*128,32+i*48
  nickname[#nickname+1]={screen=2,x=0,  y=y,w=24,h=48,dx=x,    dy=96}
  nickname[#nickname+1]={screen=2,x=88, y=y,w=80,h=48,dx=x+24, dy=96}
  nickname[#nickname+1]={screen=2,x=232,y=y,w=24,h=48,dx=x+104,dy=96}
  nickname[#nickname+1]={hidden=true,screen=2,x=64,y=y,w=128,h=48,dx=x,dy=96}
end
local function nicknameVisible(view)
  return view:pixel(2,90,34)>200 and view:pixel(2,90,77)>200
     and view:pixel(2,90,82)>200 and view:pixel(2,90,125)>200
     and view:pixel(2,90,78)<100
end

-- Keep the question, both HP gauges and all four command names. Remove
-- eight lines of sky and the empty second line of "What will ... do?".
local commands={base=1,
  {screen=1,y=8,h=160},
  {screen=2,x=93, y=72, w=70,h=32,dx=0,  dy=160}, -- Fight
  {screen=2,x=8,  y=152,w=64,h=32,dx=70, dy=160}, -- Bag
  {screen=2,x=104,y=160,w=48,h=32,dx=134,dy=160}, -- Run
  {screen=2,x=182,y=152,w=74,h=32,dx=182,dy=160}, -- Pokémon
}
-- In battles with the Wonder Launcher, the left button also has a
-- second line with the available points. Preserve the digits underneath.
local launcher={base=1,unpack(commands)}
launcher[3]={screen=2,x=8,y=160,w=64,h=32,dx=70,dy=160}
local function hasPoints(view)
  for x=26,45 do
    local r,g,b=view:pixel(2,x,183)
    if r>155 and g>155 and b>155 then return true end
  end
  return false
end

-- The DS cursor brackets lie outside the cropped command labels. Sample
-- the pink edge of each bracket, which also preserves touch-only mode
-- (no cursor) and the user's actual keyboard selection during a flash.
local corners={{0,24},{0,144},{88,152},{176,144}}
local function cursor(view)
  for index,p in ipairs(corners) do
    for y=0,4,2 do
      for x=4,14,2 do
        local r,g,b=view:pixel(2,p[1]+x,p[2]+y)
        if r>225 and g<45 and b>110 and b<187 then return index end
      end
    end
  end
end

local function brackets(_,_,_,layer)
  local g=love.graphics
  local x,y,w,h=layer.dx,layer.dy,layer.dw,layer.dh
  for n=1,2 do
    if n==1 then g.setColor(1,1,1,1) else g.setColor(251/255,0,146/255,1) end
    local inset=n-1
    local size,thick=9-inset*2,4-inset*2
    for _,left in ipairs({true,false}) do
      for _,top in ipairs({true,false}) do
        local xx=left and x+inset or x+w-inset
        local yy=top and y+inset or y+h-inset
        g.rectangle("fill",left and xx or xx-size,top and yy or yy-thick,size,thick)
        g.rectangle("fill",left and xx or xx-thick,top and yy or yy-size,thick,size)
      end
    end
  end
  g.setColor(1,1,1,1)
end

local function choices(row)
  local selected={[0]=row}
  for i=1,4 do
    local label=row[i+1]
    local layout={base=1,unpack(row)}
    layout[#layout+1]={draw=brackets,dx=label.dx,dy=label.dy,dw=label.w,dh=label.h}
    -- The bracket is decorative. Pass touches through to its original key.
    layout[#layout+1]={screen=2,x=label.x,y=label.y,w=label.w,h=label.h,
                       dx=label.dx,dy=label.dy,hidden=true}
    selected[i]=layout
  end
  return selected
end
local standard,points=choices(commands),choices(launcher)

-- Two 48-pixel move rows. Trim only the padding above and below each
-- name/type/PP pair. Relocate the native back arrow into the upper corner.
local moves={base=1,
  {screen=1,y=16,h=128},
  {screen=2,y=40,h=32,dy=128},
  {screen=2,y=88,h=32,dy=160},
  {screen=2,x=200,y=151,w=30,h=28,dx=226,dy=0},
}

function M.layout(game,f,view)
  local flags=f.flags
  local battle=bit.band(flags,C.BLACK_BATTLE)~=0
  local evolving=bit.band(flags,C.BLACK_EVOLUTION)~=0 or f.overlay==195
  if f.overlay==92 and not battle and not evolving then
    if bit.band(flags,C.BLACK_SUMMARY)~=0 then return nil end
    return nicknameVisible(view) and nickname or 1
  end
  if not battle and not evolving then return nil end
  if f.overlay==131 or bit.band(flags,C.BLACK_SUMMARY)~=0 then
    -- The same summary app provides the move-forget picker in battle,
    -- after evolution and in the field. Its detail view exposes the stats.
    return require("src.core.game5.native.SingleField").layout(game,f,view) or 2
  end
  if bit.band(flags,C.BLACK_EVOLUTION_LIST)~=0 then return 2 end
  if evolving then
    if bit.band(flags,C.BLACK_EVOLUTION_MENU)~=0 then return question end
    return 1
  end
  local screen=f.battle_screen
  if screen==197 or screen==198 then return 2 end -- Bag, party and their details
  if screen==4 then return question end
  -- Juniper demonstrates Fight and Pound with a moving hand over the
  -- touch LCD while manual input is locked. Its path crosses the gutters.
  if (screen==1 or screen==2) and f.battle_busy==0x2000 then return 2 end
  if screen<=0 or f.battle_busy~=0 then return 1 end -- effects, text, capture, stats
  if screen==1 then
    local row=hasPoints(view) and points or standard
    return row[cursor(view) or 0]
  end
  if screen==2 and f.battle_rule<2 then return moves end
  -- Target selection, rotation and triple battles have additional
  -- touch regions around the grid. Keep the entire native touch screen.
  return 2
end

return M
