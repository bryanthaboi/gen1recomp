-- English Black's 16-pixel status strip (arm9/infowin.c). Only the RTC
-- and the power gauge are active during this offline section of the game.
local Art = require("src.core.game4.UiArt")
local Clock = {}
local strips = setmetatable({},{__mode="k"})
local path = "a/0/5/0"

local function loadStrip(cart)
  -- INFOWIN_LoadCharacters replaces the IR, Online and Wireless color
  -- pairs with the two inactive shades 0x18C6 and 0x2529.
  local pal = Art.member(cart,path,0)
  local p = #pal-512+2*6
  pal = pal:sub(1,p)..string.rep(string.char(198,24,41,37),3)..pal:sub(p+13)
  local tiles = Art.tiles(cart,path,1,pal,16,8)
  local quads = {}
  for i=0,79 do
    quads[i] = love.graphics.newQuad(i%16*8,math.floor(i/16)*8,8,16,128,64)
  end
  local function draw(tile,column,flip)
    love.graphics.draw(tiles,quads[tile],column*8,0,0,flip and -1 or 1,1)
  end
  strips[cart]=draw
  return draw
end

local powerSecond,level
local function battery(second)
  if second~=powerSecond then
    local state,percent = love.system.getPowerInfo()
    level = state=="battery" and percent and math.min(3,math.floor(percent/25)) or 3
    powerSecond = second
  end
  return 64+level
end

function Clock.date(p)
  local offset = p and p.clock and p.clock.offset or 0
  return os.date("*t",os.time()+offset)
end

function Clock.season(g)
  return g.season or g.player.season or (Clock.date(g.player).month-1)%4+1
end

-- ARM9 0x020113f0 selects a 24-byte row by season. Zero is morning.
Clock.limits={{5,10,17,20},{4,9,19,21},{6,10,17,20},{7,11,17,19}}
function Clock.period(g)
  local d=Clock.date(g.player)
  local limits=Clock.limits[Clock.season(g)]
  local period=0
  for _,hour in ipairs(limits) do if d.hour>=hour then period=period+1 end end
  return (period+4)%5
end

function Clock.draw(cart,p)
  local g = love.graphics
  local draw = strips[cart] or loadStrip(cart)
  local t = Clock.date(p)
  g.setColor(1,1,1)
  for col=0,31 do draw(15,col) end
  draw(t.hour<10 and 15 or math.floor(t.hour/10)+1,1)
  draw(t.hour%10+1,2)
  draw(t.sec%2==1 and 11 or 15,3)
  draw(math.floor(t.min/10)+1,4)
  draw(t.min%10+1,5)
  for i=0,2 do draw(72+i,9+i) end
  for i=0,5 do draw(40+i,13+i) end
  for i=0,6 do draw(32+i,19+i) end
  -- Mirror the half-cell around the center of the gauge.
  local tile = battery(t.sec)
  draw(tile,28)
  draw(tile,30,true)
end

return Clock
