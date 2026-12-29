-- Use live frame geometry without a worker, cartridge or graphics context.
local ok,ffi=pcall(require,"ffi")
if not ok then print("Black battle controls need LuaJIT") return end
local C=require("src.core.game5.native.Client").bind()
local Single=require("src.core.game5.native.Single")
local T=require("tests.harness").suite("Black single-screen battle")
local f=ffi.new("BlackFrame")
f.flags,f.overlay=C.BLACK_IN_GAME+C.BLACK_BATTLE,93
local bottom=ffi.new("uint8_t[?]",C.BLACK_SCREEN)
local game={native={frame=f,top=ffi.new("uint8_t[?]",C.BLACK_SCREEN),bottom=bottom}}
local function layout(screen,rule,busy)
  f.frame,f.battle_screen,f.battle_rule,f.battle_busy=f.frame+1,screen,rule or 0,busy or 0
  return Single.get(game).layout
end

-- Check the actual touch LCD destinations, independently of the visible keys.
local keys={Fight={0,24,256,120},Bag={0,144,80,48},Run={88,152,80,40},Party={176,144,80,48}}
local function key(row,x,y,name,stroke)
  local lcd,u,v,action,contact=Single.map(row,x,y,stroke)
  local a,b,w,h=unpack(keys[name])
  T.check(lcd==2 and not action and u>=a and u<a+w and v>=b and v<b+h,
    ("%d,%d reaches %s"):format(x,y,name))
  return contact
end
local solo=layout(1)
T.eq(select(4,Single.map(solo,128,127)),"none","field tap cannot confirm a command")
key(solo,0,128,"Fight")
key(solo,255,159,"Fight")
local drag=key(solo,84,160,"Bag")
key(solo,85,160,"Run")
key(solo,170,191,"Run")
key(solo,171,160,"Party")
key(solo,255,191,"Party")

-- A pink bracket on the native Pokémon button must leave both hitboxes intact.
local i=(144*256+180)*4
bottom[i],bottom[i+2]=251,146
local selected=layout(1)
local cursor
for _,layer in ipairs(selected) do
  if layer.draw then cursor=layer.cursor end
end
T.eq(cursor,3,"keyboard cursor highlights the Pokémon command")
key(selected,170,160,"Run")
key(selected,171,160,"Party")
bottom[i],bottom[i+2]=0,0

local moves=layout(2)
key(moves,255,191,"Bag",drag) -- A held stroke stays on the original button.
local function touch(x,y,sx,sy)
  local lcd,u,v,action=Single.map(moves,x,y)
  T.same({lcd,u,v,action},{2,sx,sy},("move screen at %d,%d"):format(x,y))
end
touch(128,127,215,178) -- Field and arrow both reach the native Back key.
touch(214,4,225,151)
touch(255,35,229,158)
touch(127,159,127,71)
touch(128,160,128,88)

local multi=layout(1,1)
key(multi,69,176,"Fight")
key(multi,70,176,"Bag")
key(multi,137,176,"Bag")
key(multi,138,176,"Run")
key(multi,181,176,"Run")
key(multi,182,176,"Party")
for _,screen in ipairs({197,198,3}) do
  T.same(layout(screen),{base=2},"full touch LCD for screen "..screen)
end
T.same(layout(1,0,0x2000),{base=2},"tutorial hand keeps the full touch LCD")
T.same(layout(0),{base=1},"effects keep the full upper LCD")
T.finish()
