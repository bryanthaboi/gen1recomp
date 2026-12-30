-- Layout-only regression. Feed the original IRBO cursor regions through
-- the single-screen router without selecting, replacing or erasing a move.
local Single=require("src.core.game5.native.Single")
local ffi=require("ffi")
local file=assert(io.open(core.paths.data.."/overlays_dec/y9_0173.bin","rb"))
local ov=file:read("*a")
file:close()
local state={overlay=173,root=-1,sub=1,flags=c.BLACK_IN_GAME,frame=1}
local game={native={frame=state,top=ffi.new("uint8_t[?]",c.BLACK_SCREEN),
  bottom=ffi.new("uint8_t[?]",c.BLACK_SCREEN)}}
local function display()
  return Single.get(game).layout
end
local function native(layout,x1,x2,y1,y2)
  for y=y1,y2 do
    for x=x1,x2 do
      local lcd,u,v,act=Single.map(layout,x,y)
      assert(lcd==2 and u==x and v==y and not act,
        ("hidden native control at %d,%d, state %d"):format(x,y,state.sub))
    end
  end
end

local list=display()
assert(list.base==2)
-- CursorEntry.tag follows the four neighbour IDs. The terminator has
-- y1=255. Check all four rows, both scroll keys and all footer buttons.
local cursor=0x021b83a8-0x021b6100+8+1
for n=0,8 do
  local y1,y2,x1,x2=ov:byte(cursor,cursor+3)
  assert(y1<=y2 and x1<=x2)
  native(list,x1,x2,y1,y2)
  cursor=cursor+12
end
assert(ov:byte(cursor)==255)
native(list,104,247,168,191)
assert(select(4,Single.map(list,92,180))=="other")
Single.toggle(game)
assert(display().base==1 and select(4,Single.map(display(),128,96))=="other")
for step=2,4 do
  state.sub=step
  state.frame=state.frame+1
  local layout=display()
  native(layout,0,255,144,191) -- Streamed question
  native(layout,168,247,64,111) -- Task menu
end
print("Move Reminder cursor regions, Info, prompt and choices mapped")
