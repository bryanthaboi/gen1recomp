-- The standalone season card (ov020) and the two BG1 captions from
-- ov203 demo 5. All coordinates come from the original screen maps.
local Art = require("src.core.game4.UiArt")
local Arrival = {}
local floor = math.floor
local white2D = 251/255

local function layer(image,alpha)
  local lg = love.graphics
  lg.setColor(white2D,white2D,white2D,alpha)
  lg.draw(image)
  lg.setColor(1,1,1)
end

function Arrival.season(g,elapsed)
  local lg = love.graphics
  lg.setColor(0,0,0)
  lg.rectangle("fill",0,0,256,192)
  lg.setColor(1,1,1)
  -- EL_SCOREBOARD_UpdateFadeStandalone uses 16 brightness levels,
  -- with a 30-tick fade in, 120-tick hold and 60-tick fade out.
  local tick = floor(elapsed*60)-15
  if tick<0 or tick>=210 then return end
  local base = (g.season-1)*3
  if g.seasonBase~=base then
    g.seasonCard = Art.screen(g.cart,"a/1/5/1",base+1,base+2,base,{opaque=true})
    g.seasonBase = base
  end
  local darkness = math.max(0,1-tick/30,(tick-150)/60)
  layer(g.seasonCard,1-floor(darkness*16)/16)
end

-- DEMO3D_DATA_TaskFade records at camera samples 40 and 190. The
-- doubled flag advances the 510-sample ICA stream at 30 samples/s.
function Arrival.caption(g,elapsed)
  local tick = floor(elapsed*60)
  local map = tick<380 and 1 or (g.cart.version=="white" and 3 or 2)
  local t = tick-(map==1 and 80 or 380)-2
  if t>=0 and t<212 then
    if g.captionMap~=map then
      g.captionArt = Art.screen(g.cart,"a/1/6/1",4,map,0)
      g.captionMap = map
    end
    layer(g.captionArt,math.min(16,t,212-t)/16)
  end
  -- The final two seconds fade from the house window into white.
  if tick>=900 then
    local lg = love.graphics
    lg.setColor(1,1,1,math.min(16,floor((tick-900)*16/120))/16)
    lg.rectangle("fill",0,0,256,192)
    lg.setColor(1,1,1)
  end
end

return Arrival
