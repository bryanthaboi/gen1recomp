-- Headless layout and hit testing. Keep runs text-only unless a single
-- named frame (e.g. BLACK_SINGLE_SHOT=nickname) is requested for review.
local Single=require("src.core.game5.native.Single")
local ffi=require("ffi")
local point=Single.map
local requested=os.getenv("BLACK_SINGLE_SHOT")

local function capture(label,screen)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  assert(f.battle_screen==screen,("expected %d, got %d at %s"):format(screen,f.battle_screen,label))
  local layout=Single.get(host).layout
  local review=requested==label
  if review then requested=nil end
  if #layout==0 then
    assert(layout.base==(screen==0 and 1 or 2))
    if review then snapshot(label) end
  else
    -- Check native-sized crops without creating a graphics context.
    local original
    if review then
      original=ffi.new("uint8_t[?]",c.BLACK_SCREEN)
      ffi.copy(original,core.top,c.BLACK_SCREEN)
      if layout.base==2 then ffi.copy(core.top,core.bottom,c.BLACK_SCREEN) end
    end
    for _,l in ipairs(layout) do
      if l.screen and not l.hidden then
        local x,y,w,h=l.x or 0,l.y or 0,l.w or 256,l.h or 192
        local dx,dy=l.dx or 0,l.dy or 0
        assert((l.dw or w)==w and (l.dh or h)==h)
        assert(x>=0 and y>=0 and x+w<=256 and y+h<=192)
        assert(dx>=0 and dy>=0 and dx+w<=256 and dy+h<=192)
        if review then
          local src=l.screen==1 and original or core.bottom
          for row=0,h-1 do
            ffi.copy(core.top+4*((dy+row)*256+dx),src+4*((y+row)*256+x),4*w)
          end
        end
      end
    end
    if review then
      snapshot(label.."-crops")
      ffi.copy(core.top,original,c.BLACK_SCREEN)
    end
  end
  print(label,screen,f.battle_cursor)
  return layout
end

local function touch(layout,x,y,wait)
  local lcd,sx,sy=point(layout,x,y)
  assert(lcd==2,"control mapped to wrong LCD")
  tap(sx,sy,5,wait or 52)
end

-- The original dual-screen scenarios take checkpoints while boarding
-- and connecting. Advance the same frames without writing those images.
local function scenario(name)
  local env=setmetatable({S=function(label)
    T(0,c.BLACK_DETAILS)
    print(label,f.frame,f.battle_screen)
  end},{__index=_G})
  return setfenv(assert(loadfile("tests/black/"..name..".lua")),env)()
end

return {point=point,touch=touch,capture=capture,scenario=scenario}
