-- Detached layout test. Optional arguments are the two original LCD
-- buffers from a staff-roll frame. No battle, gameplay inputs or saves.
local ffi=require("ffi")
local C=require("src.core.game5.native.Client").bind()
local Single=require("src.core.game5.native.Single")
local top,bottom=...
local frame={frame=0,root=-1,sub=0,flags=C.BLACK_IN_GAME}
local game={native={frame=frame,top=top or ffi.new("uint8_t[?]",C.BLACK_SCREEN),
  bottom=bottom or ffi.new("uint8_t[?]",C.BLACK_SCREEN)}}
local function display(overlay)
  frame.frame=frame.frame+1
  frame.overlay=overlay
  local view=Single.get(game)
  assert(select(4,Single.map(view.layout,128,48))=="a")
  assert(select(4,Single.map(view.layout,128,144))=="a")
  return view
end

for _,overlay in ipairs({180,181}) do
  local view=display(overlay)
  local layout=view.layout
  assert(layout.base==0 and #layout==3)
  local visible={0,0}
  local screens={game.native.top,game.native.bottom}
  -- The game scales logical coordinates by two. Sample the physical
  -- pixel centers on both sides of the seam, including the last row.
  for y=0,383 do
    local screen=y<192 and 1 or 2
    local layer=layout[screen]
    assert(layer.dx==64 and layer.dw==128 and layer.dh==96)
    assert((layer.dy or 0)==96*(screen-1))
    for x=0,255 do
      local lcd,u,v=Single.map(layout,64+(x+.5)/2,(y+.5)/2,layer)
      assert(lcd==screen and u==x and v==y%192)
      local r,g,b=view:pixel(lcd,u,v)
      local src,i=screens[screen],4*(256*(y%192)+x)
      assert(r==src[i] and g==src[i+1] and b==src[i+2])
      if math.max(r,g,b)>12 then visible[lcd]=visible[lcd]+1 end
    end
  end
  if overlay==181 and top then
    print("Staff roll visible pixels",visible[1],visible[2])
  end
end
local final=display(182).layout
assert(final.base==1 and #final==1 and final[1].hidden)
print("Hall of Fame and staff roll map 98,304 pixels each, The End displays at full width")
