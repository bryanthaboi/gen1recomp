-- Field and application LCD layouts. Keep lists and active prompts at
-- their original coordinates, including when a submenu changes overlays.
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}

local function drawDetails(game,_,_,layer)
  game.options.buttons:draw(layer.label,layer.dx,layer.dy,layer.dw,false)
end

local function details(x,y,compact)
  return {draw=drawDetails,dx=x,dy=y,dw=compact and 48 or 72,dh=24,
          label=compact and "Info" or "Details",action="other"}
end

-- Use the item's own icon and stock counter. Keep the pocket selectors,
-- shortcut checkboxes, commands and the complete message window exposed.
local bagHover={base=2,
  {screen=1,x=100,y=59,w=96,h=35,dx=10,dy=2,action="other"},
  details(22,144)}
local bagChoice={base=2,
  {screen=1,x=72,y=42,w=112,h=52,dx=2,dy=56,action="other"},
  details(22,112)}

local function bag(view)
  -- The empty panel has no pale blue icon well until a choice is made.
  local r,g,b=view:pixel(1,112,67)
  if r<173 or g<211 or b<224 then return 2 end
  local white=view:pixel(2,4,30)
  return white>222 and bagChoice or bagHover
end

-- All five move slots stay tappable. On the learn/forget screen the
-- fifth button uses the space where the usual summary tabs would be.
local summary={base=2,details(76,168,true)}
local moveInfo={base=2,
  {screen=1,x=67,y=45,w=118,h=56,dx=138,dy=41,action="other"},
  details(168,168)}

local function partyInfo(view)
  -- Battle Moves has a dark panel around the white text box, unlike
  -- Status (white background) or Stats (the ability box at the foot).
  if view:pixel(1,6,116)>190 and view:pixel(1,42,155)<155 and
      view:pixel(1,144,53)>190 then return moveInfo end
  return summary
end

local townMap={base=2,details(91,168)}
-- The mission list, confirmation, Pass Powers and Status share ov071.
-- Its footer changes function, so keep Details beside the top heading.
local entree={base=2,details(168,0)}
local options={base=2,details(181,144)}
local badgeInfo={base=2,details(53,168)}
local pc={base=2,details(174,2)}
local palPad={base=2,details(101,168)}
-- Survey Radar reserves x216..239 for Close and the results graph uses
-- x0..159 for its footer. The survey list has a different confirmation
-- button starting at x160, so put Details on its left.
local survey={base=2,details(164,168,true)}
local surveyList={base=2,details(80,168)}
local dexList={base=2,details(11,124)}
local dexForms={base=2,details(3,27)}
local dexCry={base=2,details(1,142)}
local dexArea={base=2,
  {screen=1,y=167,h=25,dy=0,action="other"}}

local function dex(view)
  -- Each tab has its own frame colour. Info and Search already put
  -- their complete text and controls on the lower LCD.
  local r,g,b=view:pixel(1,0,0)
  if r>155 and g>70 and b<32 then return dexArea end
  if r>103 and g<73 and b>173 then return dexCry end
  if r<30 and g>89 and b>173 then return dexForms end
  if view:pixel(1,1,8)>119 and view:pixel(1,16,8)>96 then return dexList end
  return 2
end

-- Native Dowsing Machine. Walk and interact on the rest of the map,
-- and map the small indicator back to the original touch screen.
local dowsing={base=1,{screen=2,dw=72,dh=54}}
-- The Entralink uses the lower LCD for both navigation and directions.
-- Preserve the whole destination grid at one scale, leaving the objective
-- and timer at native resolution. Field conversations take precedence.
local entralink={base=1,
  {screen=2,y=16,h=128,dx=160,dw=96,dh=48},
  {screen=2,y=144,h=48,dy=144}}
-- Talk, Battle, Trade, Draw and Spin are the original lower-screen keys.
local unionRoom={base=1,{screen=2,y=168,h=24,dy=168}}
local upper=bit.bor(C.BLACK_FIELD_TEXT,C.BLACK_FIELD_CHOICE,C.BLACK_FIELD_SHORTCUT)
local function field(f,view)
  local flags=f.flags
  if bit.band(flags,bit.bor(C.BLACK_X_MENU,C.BLACK_GEAR_BOOT))~=0 then return 2 end
  if bit.band(flags,upper)~=0 then return 1 end
  local mode=bit.rshift(bit.band(flags,C.BLACK_FIELD_MODE_MASK),20)
  if mode==7 or mode==9 then return 2 end -- save report and C-Gear power
  if mode==4 then return 2 end -- Tag Log
  if mode==6 then return bit.band(flags,C.BLACK_EVENT)~=0 and 1 or dowsing end
  if mode==2 then return bit.band(flags,C.BLACK_FREE)~=0 and unionRoom or 1 end
  if mode==3 then return entralink end
  if bit.band(flags,C.BLACK_FIELD)==0 then
    -- IR and its prompts run under ov021 with no world. Exclude fades,
    -- map changes and story movies which can share this overlay number.
    local r,g,b=view:pixel(2,26,10)
    if g>r+34 and b>r+29 and view:pixel(1,128,96)<12 then return 2 end
  end
  return 1
end

local lower={
  [91]=true,  -- party, medicine, HM and TM prompts
  [122]=true, [123]=true, [124]=true, -- Wireless, Online, Help
  [172]=true, -- Xtransceiver connection
}

function M.layout(game,f,view)
  local id=f.overlay
  -- The PC keeps its parent process active during the nested Summary.
  if id==131 or (id==170 and f.sub==10) or bit.band(f.flags,C.BLACK_SUMMARY)~=0 then
    return partyInfo(view)
  end
  if id==21 then return field(f,view) end
  if id==68 then return options end
  if id==70 then return bag(view) end
  if id==71 then return entree end
  if id==72 then return townMap end
  if id==111 then return f.sub==6 and badgeInfo or 2 end
  if id==128 then return palPad end
  if id==170 then return pc end
  if id==212 then return dex(view) end
  if id==215 and bit.band(f.flags,C.BLACK_FIELD_CHOICE)~=0 then return 1 end
  if id==217 then return f.sub==2 and surveyList or survey end
  if lower[id] then return 2 end
end

return M
